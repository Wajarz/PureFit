// Port DietFilter dari lib/features/ai_coach/engine/coach_food.dart.
// Alergen bersifat MUTLAK (makanan disaring), preferensi lain juga disaring,
// kondisi kesehatan memberi penalti agar jarang dipilih.

import { type CoachFood, TAG } from "./catalog.ts";

export interface DietFilter {
  allergens: Set<string>;
  /** Kata yang tidak boleh muncul di nama/alias (alergi bebas, mis. "udang"). */
  blockedWords: Set<string>;
  vegetarian: boolean;
  vegan: boolean;
  halal: boolean;
  lowSugar: boolean;
  lowSalt: boolean;
  avoidSpicy: boolean;
  highProtein: boolean;
  budgetConscious: boolean;
  friedPenalty: number;
  dailyBudgetRp: number | null;
}

export function dietFilter(partial: Partial<DietFilter> = {}): DietFilter {
  return {
    allergens: new Set(),
    blockedWords: new Set(),
    vegetarian: false,
    vegan: false,
    halal: true,
    lowSugar: false,
    lowSalt: false,
    avoidSpicy: false,
    highProtein: false,
    budgetConscious: false,
    friedPenalty: 0.05,
    dailyBudgetRp: null,
    ...partial,
  };
}

const ALLERGY_LABELS: Record<string, string> = {
  "kacang": "kacang",
  "seafood": "seafood",
  "makanan laut": "seafood",
  "susu/laktosa": "susu",
  "susu": "susu",
  "laktosa": "susu",
  "telur": "telur",
  "gluten": "gluten",
  "gandum": "gluten",
  "kedelai": "kedelai",
};

const SEAFOOD_WORDS = ["udang", "ikan", "cumi", "kerang", "kepiting", "lobster"];

/** Terjemahkan satu kata alergi/larangan ke filter (dipakai juga untuk "tanpa ..."). */
export function addAllergy(raw: string, allergens: Set<string>, blocked: Set<string>): void {
  const value = raw.trim().toLowerCase();
  if (!value) return;
  const key = ALLERGY_LABELS[value];
  if (key) {
    allergens.add(key);
    return;
  }
  blocked.add(value);
  if (SEAFOOD_WORDS.some((word) => value.includes(word))) allergens.add("seafood");
  if (value.includes("kacang")) allergens.add("kacang");
}

export interface ProfileDiet {
  allergies: string[];
  dietPreferences: string[];
  healthConditions: string[];
}

export function dietFilterFromProfile(profile: ProfileDiet, dailyBudgetRp: number | null = null): DietFilter {
  const allergens = new Set<string>();
  const blocked = new Set<string>();
  for (const raw of profile.allergies) addAllergy(raw, allergens, blocked);
  const pref = (label: string) =>
    profile.dietPreferences.some((p) => p.toLowerCase() === label.toLowerCase());
  const condition = (label: string) =>
    profile.healthConditions.some((c) => c.toLowerCase() === label.toLowerCase());
  return dietFilter({
    allergens,
    blockedWords: blocked,
    vegan: pref("Vegan"),
    vegetarian: pref("Vegetarian") || pref("Vegan"),
    lowSugar: pref("Rendah gula") || condition("Diabetes"),
    lowSalt: pref("Rendah garam") || condition("Hipertensi"),
    avoidSpicy: condition("Maag/GERD"),
    highProtein: pref("Tinggi protein"),
    budgetConscious: pref("Hemat budget") || dailyBudgetRp != null,
    friedPenalty: condition("Kolesterol tinggi") ? 0.25 : 0.05,
    dailyBudgetRp,
  });
}

export function allergenSafe(filter: DietFilter, food: CoachFood): boolean {
  for (const allergen of food.meta.allergens) {
    if (filter.allergens.has(allergen)) return false;
  }
  if (filter.blockedWords.size === 0) return true;
  const haystack = [food.item.name, ...food.item.aliases].join(" ").toLowerCase();
  for (const word of filter.blockedWords) {
    if (haystack.includes(word)) return false;
  }
  return true;
}

export function allows(filter: DietFilter, food: CoachFood): boolean {
  if (!allergenSafe(filter, food)) return false;
  const tags = food.meta.tags;
  if (filter.vegan && !tags.has(TAG.vegan)) return false;
  if (filter.vegetarian && !tags.has(TAG.vegetarian)) return false;
  if (filter.halal && !tags.has(TAG.halal)) return false;
  if (filter.lowSugar && tags.has(TAG.manis)) return false;
  if (filter.lowSalt && tags.has(TAG.asin)) return false;
  if (filter.avoidSpicy && tags.has(TAG.pedas)) return false;
  return true;
}

export function softPenalty(filter: DietFilter, food: CoachFood): number {
  let penalty = 0;
  if (food.meta.tags.has(TAG.gorengan)) penalty += filter.friedPenalty;
  if (food.meta.tags.has(TAG.manis)) penalty += 0.05;
  return penalty;
}
