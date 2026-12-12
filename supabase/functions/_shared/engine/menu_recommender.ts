// Port dari lib/features/ai_coach/engine/menu_recommender.dart.

import { type CoachFood, defaultCoachCatalog, type MealTime } from "./catalog.ts";
import { type DietFilter, softPenalty } from "./diet_filter.ts";
import {
  MealBuilder,
  type MealOption,
  optionCalories,
  optionKey,
  optionMain,
  optionProtein,
} from "./meal_builder.ts";
import { compareNumbers, compareStrings } from "./numbers.ts";

export const MAX_OPTIONS = 5;
const MIN_USEFUL_KCAL = 60;

/** Waktu makan untuk jam lokal pengguna (0-23). */
export function mealTimeFor(hour: number): MealTime {
  if (hour >= 4 && hour < 10) return "sarapan";
  if (hour >= 10 && hour < 15) return "makan_siang";
  if (hour >= 15 && hour < 18) return "camilan";
  if (hour >= 18 && hour < 22) return "makan_malam";
  return "camilan";
}

export interface MenuRecommendation {
  mealTime: MealTime;
  remainingCalories: number;
  remainingProtein: number;
  options: MealOption[];
  note: string | null;
}

export interface RecommendInput {
  remainingCalories: number;
  remainingProtein: number;
  hour: number;
  filter: DietFilter;
  eatenToday?: string[];
  mealTime?: MealTime;
}

function normalize(value: string): string {
  return value.toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
}

export function recommendMenu(input: RecommendInput, catalog?: CoachFood[]): MenuRecommendation {
  const { remainingCalories, remainingProtein, filter } = input;
  const time = input.mealTime ?? mealTimeFor(input.hour);
  if (remainingCalories < MIN_USEFUL_KCAL) {
    return {
      mealTime: time,
      remainingCalories,
      remainingProtein,
      options: [],
      note: remainingCalories <= 0
        ? "Target kalori hari ini sudah tercapai. Kalau masih lapar, pilih air putih, teh tawar, atau sayur rebus."
        : "Sisa kalori tinggal sedikit. Air putih, teh tawar, atau sayur rebus bisa jadi pilihan.",
    };
  }

  const eaten = new Set((input.eatenToday ?? []).map(normalize).filter((e) => e.length > 0));
  const wasEaten = (food: CoachFood) =>
    eaten.has(normalize(food.item.id)) ||
    eaten.has(normalize(food.item.name)) ||
    food.item.aliases.some((a) => eaten.has(normalize(a)));

  const builder = new MealBuilder(catalog ?? defaultCoachCatalog(), filter);
  const aim = remainingCalories * 0.85;
  let options = builder
    .candidates(time, aim)
    .filter((o) => optionCalories(o) > 0 && optionCalories(o) <= remainingCalories)
    .filter((o) => !o.components.some((c) => wasEaten(c.food)));

  if (options.length === 0 && time !== "camilan") {
    options = builder
      .candidates("camilan", aim)
      .filter((o) => optionCalories(o) <= remainingCalories)
      .filter((o) => !o.components.some((c) => wasEaten(c.food)));
  }

  const proteinBucket = (o: MealOption) =>
    Math.floor(Math.min(optionProtein(o), Math.max(remainingProtein, 0)) / 2);
  const penalty = (o: MealOption) =>
    o.components.reduce((sum, c) => sum + softPenalty(filter, c.food), 0);
  options.sort((a, b) =>
    compareNumbers(proteinBucket(b), proteinBucket(a)) ||
    compareNumbers(penalty(a), penalty(b)) ||
    compareNumbers(Math.abs(aim - optionCalories(a)), Math.abs(aim - optionCalories(b))) ||
    compareStrings(optionKey(a), optionKey(b))
  );

  const picked: MealOption[] = [];
  const mains = new Set<string>();
  for (const option of options) {
    const main = optionMain(option).item.id;
    if (!mains.has(main)) {
      mains.add(main);
      picked.push(option);
    }
    if (picked.length === MAX_OPTIONS) break;
  }

  return {
    mealTime: picked.length ? picked[0].mealTime : time,
    remainingCalories,
    remainingProtein,
    options: picked,
    note: picked.length ? null : "Belum ada menu yang cocok dengan filter dan sisa kalorimu.",
  };
}
