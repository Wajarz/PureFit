// Membandingkan mesin hitung TypeScript dengan keluaran Dart di fixture
// bersama. Jalankan dari root project:
//   deno test --allow-read supabase/functions/_shared/engine/
import { assertEquals } from "jsr:@std/assert@1";
import {
  burnedCalories,
  calculateNeeds,
  dietFilter,
  type DietFilter,
  findActivity,
  foodLookupJson,
  lookupNutrition,
  MealPlanGenerator,
  optionCalories,
  optionKey,
  recommendMenu,
  SeededRandom,
  weeklyPlan,
  dayCalories,
  dayPrice,
} from "./mod.ts";

interface FixtureCase {
  name: string;
  module: string;
  // deno-lint-ignore no-explicit-any
  input: Record<string, any>;
  expected: unknown;
}

const fixtureUrl = new URL("../../../../test/fixtures/coach_engine/cases.json", import.meta.url);
const fixture = JSON.parse(await Deno.readTextFile(fixtureUrl)) as { cases: FixtureCase[] };

// deno-lint-ignore no-explicit-any
function filterFrom(f: Record<string, any> | undefined): DietFilter {
  const json = f ?? {};
  return dietFilter({
    allergens: new Set(json.allergens ?? []),
    blockedWords: new Set(json.blocked ?? []),
    vegetarian: json.vegetarian === true,
    vegan: json.vegan === true,
    lowSugar: json.low_sugar === true,
    lowSalt: json.low_salt === true,
    avoidSpicy: json.avoid_spicy === true,
    highProtein: json.high_protein === true,
    budgetConscious: json.budget_conscious === true || json.daily_budget_rp != null,
    friedPenalty: json.fried_penalty ?? 0.05,
    dailyBudgetRp: json.daily_budget_rp ?? null,
  });
}

// deno-lint-ignore no-explicit-any
function run(module: string, input: Record<string, any>): unknown {
  switch (module) {
    case "random": {
      const random = new SeededRandom(input.seed);
      return Array.from({ length: 10 }, () => random.nextInt(1000));
    }
    case "needs": {
      const n = calculateNeeds({
        weightKg: input.weight_kg,
        heightCm: input.height_cm,
        age: input.age,
        gender: input.gender,
        activityLevel: input.activity_level,
        goalType: input.goal_type,
        targetWeightKg: input.target_weight_kg ?? null,
        targetWeeks: input.target_weeks ?? 0,
      });
      return {
        bmr: n.bmr,
        tdee: n.tdee,
        adjustment: n.adjustment,
        raw_target: n.rawTarget,
        target: n.targetCalories,
        minimum: n.minimumCalories,
        protein: n.proteinG,
        carbs: n.carbsG,
        fat: n.fatG,
        clamped: n.clampedToMinimum,
      };
    }
    case "meal_plan": {
      const plan = new MealPlanGenerator(new SeededRandom(input.seed)).generate({
        targetCalories: input.target,
        targetProteinG: input.protein,
        filter: filterFrom(input.filter),
        minimumCalories: input.minimum,
        days: input.days,
      });
      return {
        days: plan.days.map((day) => ({
          calories: dayCalories(day),
          price: dayPrice(day),
          meals: day.meals.map(optionKey),
        })),
        issues: plan.issues,
        notes: plan.notes,
      };
    }
    case "menu": {
      const result = recommendMenu({
        remainingCalories: input.remaining_calories,
        remainingProtein: input.remaining_protein,
        hour: input.hour,
        filter: filterFrom(input.filter),
        eatenToday: input.eaten ?? [],
      });
      return {
        meal_time: result.mealTime,
        options: result.options.map((o) => ({ key: optionKey(o), calories: optionCalories(o) })),
        note: result.note,
      };
    }
    case "exercise_plan": {
      const plan = weeklyPlan({
        weightKg: input.weight_kg,
        activityLevel: input.activity_level,
        goalType: input.goal_type,
        minutesPerDay: input.minutes_per_day ?? null,
        equipment: new Set(input.equipment ?? []),
        consistentWeeks: input.consistent_weeks ?? 0,
        healthConditions: input.health_conditions ?? [],
      });
      return {
        target: plan.targetModerateMinutes,
        moderate: plan.moderateMinutes,
        strength_days: plan.strengthDays,
        total_calories: plan.totalCalories,
        meets_who: plan.meetsWho,
        days: plan.days.map((d) => d.sessions.map((s) => `${s.activity.id}:${s.minutes}:${s.calories}`)),
        notes: plan.notes,
      };
    }
    case "burned": {
      const activity = findActivity(input.activity);
      return activity
        ? { id: activity.id, kcal: burnedCalories(activity, input.weight_kg, input.minutes) }
        : null;
    }
    case "lookup": {
      const lookup = lookupNutrition(input.query, input.amount ?? null);
      return lookup ? foodLookupJson(lookup) : null;
    }
  }
  throw new Error(`Modul tidak dikenal: ${module}`);
}

for (const c of fixture.cases) {
  Deno.test(`fixture: ${c.name}`, () => {
    assertEquals(run(c.module, c.input), c.expected);
  });
}
