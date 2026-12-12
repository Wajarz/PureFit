// Port dari lib/features/ai_coach/engine/meal_plan_generator.dart.
// Greedy dengan skor, acak dari 3 teratas, maks 2× per minggu per item
// utama, penyesuaian porsi agar dalam ±10% target, lalu validasi akhir.

import {
  addNutrition,
  type CoachFood,
  defaultCoachCatalog,
  type MealTime,
  type Nutrition,
  ZERO_NUTRITION,
} from "./catalog.ts";
import { allergenSafe, type DietFilter, softPenalty } from "./diet_filter.ts";
import {
  componentNutrition,
  MealBuilder,
  type MealComponent,
  type MealOption,
  optionCalories,
  optionKey,
  optionMain,
  optionNutrition,
  optionPrice,
  optionProtein,
  portionsFor,
} from "./meal_builder.ts";
import { clamp, compareNumbers, compareStrings, dartRound } from "./numbers.ts";
import type { RandomSource } from "./random.ts";

export const SHARES: [MealTime, number][] = [
  ["sarapan", 0.25],
  ["makan_siang", 0.35],
  ["makan_malam", 0.30],
  ["camilan", 0.10],
];

export const TOLERANCE = 0.10;
export const MAX_REPEATS_PER_WEEK = 2;
const ATTEMPTS_PER_DAY = 25;
const TOP_N = 3;
const MINIMUM_MARGIN = 40;
const MAX_RELAXED_REPEATS = 4;

export interface MealPlanDay {
  dayIndex: number;
  targetCalories: number;
  meals: MealOption[];
}

export interface MealPlan {
  days: MealPlanDay[];
  issues: string[];
  notes: string[];
}

export function dayTotals(day: MealPlanDay): Nutrition {
  return day.meals.reduce((sum, m) => addNutrition(sum, optionNutrition(m)), ZERO_NUTRITION);
}

export function dayCalories(day: MealPlanDay): number {
  return dartRound(dayTotals(day).calories);
}

export function dayPrice(day: MealPlanDay): number {
  return day.meals.reduce((sum, m) => sum + optionPrice(m), 0);
}

export function dayDeviation(day: MealPlanDay): number {
  return Math.abs(dayCalories(day) - day.targetCalories) / day.targetCalories;
}

export interface GenerateInput {
  targetCalories: number;
  targetProteinG: number;
  filter: DietFilter;
  minimumCalories: number;
  days?: number;
}

export class MealPlanGenerator {
  readonly catalog: CoachFood[];

  constructor(private readonly random: RandomSource, catalog?: CoachFood[]) {
    this.catalog = catalog ?? defaultCoachCatalog();
  }

  generate(input: GenerateInput): MealPlan {
    const days = input.days ?? 1;
    if (days < 1 || days > 7) throw new RangeError("days harus 1-7");
    const { targetCalories, targetProteinG, filter, minimumCalories } = input;
    const builder = new MealBuilder(this.catalog, filter);
    const usage = new Map<string, number>();
    const plan: MealPlanDay[] = [];

    const aim = Math.max(targetCalories, minimumCalories + MINIMUM_MARGIN);
    const error = (day: MealPlanDay) =>
      dayDeviation(day) + (dayCalories(day) < minimumCalories ? 1 : 0);

    const bestDay = (d: number, repeatLimit: number): MealPlanDay | null => {
      let best: MealPlanDay | null = null;
      for (let attempt = 0; attempt < ATTEMPTS_PER_DAY; attempt++) {
        const built = this.buildDay(builder, filter, usage, aim, targetProteinG, repeatLimit);
        if (!built) continue;
        const day: MealPlanDay = { dayIndex: d, targetCalories, meals: fitPortions(built, aim) };
        if (!best || error(day) < error(best)) best = day;
        if (error(day) <= TOLERANCE / 2) break;
      }
      return best;
    };

    let repeatLimit = MAX_REPEATS_PER_WEEK;
    for (let d = 0; d < days; d++) {
      let best = bestDay(d, repeatLimit);
      while (!best && repeatLimit < MAX_RELAXED_REPEATS) {
        repeatLimit++;
        best = bestDay(d, repeatLimit);
      }
      if (!best) break;
      for (const meal of best.meals) {
        const id = optionMain(meal).item.id;
        usage.set(id, (usage.get(id) ?? 0) + 1);
      }
      plan.push(best);
    }

    return {
      days: plan,
      issues: validateMealPlan(plan, { filter, targetCalories, minimumCalories, expectedDays: days }),
      notes: repeatLimit > MAX_REPEATS_PER_WEEK
        ? [
          "Pilihan makanan untuk preferensimu masih terbatas, jadi beberapa lauk muncul " +
          `sampai ${repeatLimit} kali seminggu.`,
        ]
        : [],
    };
  }

  private buildDay(
    builder: MealBuilder,
    filter: DietFilter,
    weekUsage: Map<string, number>,
    targetCalories: number,
    targetProtein: number,
    repeatLimit: number,
  ): MealOption[] | null {
    const meals: MealOption[] = [];
    const usedToday = new Set<string>();
    let remainingKcal = targetCalories;
    let remainingProtein = targetProtein;
    let remainingShare = 1.0;
    const budget = filter.dailyBudgetRp;

    for (const [time, share] of SHARES) {
      const slotKcal = remainingKcal * share / remainingShare;
      const slotProtein = Math.max(0, remainingProtein * share / remainingShare);
      remainingShare -= share;

      const scored: [MealOption, number][] = [];
      for (const option of builder.candidates(time, slotKcal)) {
        const main = optionMain(option).item.id;
        if (usedToday.has(main)) continue;
        if ((weekUsage.get(main) ?? 0) >= repeatLimit) continue;
        if (optionCalories(option) <= 0) continue;
        scored.push([option, score(option, slotKcal, slotProtein, filter, budget, share)]);
      }
      if (scored.length === 0) {
        if (time === "camilan") continue;
        return null;
      }
      scored.sort((a, b) => compareNumbers(a[1], b[1]) || compareStrings(optionKey(a[0]), optionKey(b[0])));

      const top: MealOption[] = [];
      const seenMains = new Set<string>();
      for (const [option] of scored) {
        const main = optionMain(option).item.id;
        if (!seenMains.has(main)) {
          seenMains.add(main);
          top.push(option);
        }
        if (top.length === TOP_N) break;
      }
      const chosen = top[this.random.nextInt(top.length)];
      meals.push(chosen);
      usedToday.add(optionMain(chosen).item.id);
      remainingKcal -= optionCalories(chosen);
      remainingProtein -= optionProtein(chosen);
    }
    return meals;
  }
}

function score(
  option: MealOption,
  slotKcal: number,
  slotProtein: number,
  filter: DietFilter,
  dailyBudget: number | null,
  share: number,
): number {
  const calories = optionCalories(option);
  const calorieError = Math.abs(calories - slotKcal) / Math.max(slotKcal, 50);
  const protein = optionProtein(option);
  const proteinShort = slotProtein <= 0 ? 0 : Math.max(0, slotProtein - protein) / slotProtein;
  const proteinWeight = filter.highProtein ? 0.8 : 0.4;
  let result = calorieError + proteinWeight * proteinShort;
  for (const component of option.components) {
    result += softPenalty(filter, component.food) * clamp(component.portion, 0.5, 1.0);
  }
  const price = optionPrice(option);
  if (dailyBudget != null) {
    const slotBudget = dailyBudget * share;
    result += Math.max(0, price - slotBudget) / Math.max(slotBudget, 1000) * 0.5;
  } else if (filter.budgetConscious) {
    result += price / 100000;
  }
  return result;
}

/** Ubah porsi (bukan jenis makanan) satu per satu agar total mendekati target. */
function fitPortions(meals: MealOption[], aim: number): MealOption[] {
  const result = [...meals];
  const total = () => result.reduce((sum, m) => sum + optionCalories(m), 0);
  for (let step = 0; step < 6; step++) {
    const current = total();
    if (Math.abs(current - aim) <= aim * TOLERANCE / 4) break;
    let bestGap = Math.abs(current - aim);
    let bestMeal: MealOption | null = null;
    let bestIndex = -1;
    for (let i = 0; i < result.length; i++) {
      const meal = result[i];
      const mealNutrition = optionNutrition(meal);
      for (let j = 0; j < meal.components.length; j++) {
        const component = meal.components[j];
        for (const portion of portionsFor(component.food)) {
          if (portion === component.portion) continue;
          const changed: MealComponent = { food: component.food, portion };
          const newTotal = current - optionCalories(meal) +
            dartRound(
              mealNutrition.calories - componentNutrition(component).calories +
                componentNutrition(changed).calories,
            );
          const gap = Math.abs(newTotal - aim);
          if (gap < bestGap) {
            bestGap = gap;
            bestIndex = i;
            bestMeal = {
              mealTime: meal.mealTime,
              components: meal.components.map((c, k) => (k === j ? changed : c)),
            };
          }
        }
      }
    }
    if (!bestMeal) break;
    result[bestIndex] = bestMeal;
  }
  return result;
}

/** Guardrail di kode: alergen, batas minimum, dan selisih >10% dari target. */
export function validateMealPlan(
  days: MealPlanDay[],
  options: { filter: DietFilter; targetCalories: number; minimumCalories: number; expectedDays?: number },
): string[] {
  const issues: string[] = [];
  const { filter, targetCalories, minimumCalories, expectedDays } = options;
  if (expectedDays != null && days.length < expectedDays) {
    issues.push(`Hanya ${days.length} dari ${expectedDays} hari yang bisa disusun dengan filter ini.`);
  }
  for (const day of days) {
    const label = `Hari ${day.dayIndex + 1}`;
    for (const meal of day.meals) {
      for (const component of meal.components) {
        if (!allergenSafe(filter, component.food)) {
          issues.push(`${label} memuat alergen: ${component.food.item.name}.`);
        }
      }
    }
    const calories = dayCalories(day);
    if (calories < minimumCalories) {
      issues.push(`${label} di bawah batas minimum ${minimumCalories} kkal (${calories} kkal).`);
    }
    if (dayDeviation(day) > TOLERANCE) {
      issues.push(`${label} meleset lebih dari 10% dari target (${calories}/${targetCalories} kkal).`);
    }
  }
  return issues;
}
