// Database makanan + metadata untuk mesin hitung di server. Datanya dibuat
// otomatis dari Dart (tool/export_coach_catalog.dart) sehingga sama persis
// dengan yang dipakai aplikasi.

import catalogJson from "./food_catalog.json" with { type: "json" };

export type FoodRole = "pokok" | "lauk" | "sayur" | "lengkap" | "camilan";
export type MealTime = "sarapan" | "makan_siang" | "makan_malam" | "camilan";

export const MEAL_TIMES: MealTime[] = ["sarapan", "makan_siang", "makan_malam", "camilan"];

export const MEAL_LABELS: Record<MealTime, string> = {
  sarapan: "Sarapan",
  makan_siang: "Makan siang",
  makan_malam: "Makan malam",
  camilan: "Camilan",
};

export const ALLERGENS = ["kacang", "seafood", "susu", "telur", "gluten", "kedelai"] as const;

export const TAG = {
  halal: "halal",
  vegetarian: "vegetarian",
  vegan: "vegan",
  pedas: "pedas",
  manis: "manis",
  asin: "asin",
  gorengan: "gorengan",
} as const;

export interface FoodItem {
  id: string;
  name: string;
  category: string;
  aliases: string[];
  servingLabel: string;
  servingSize: number;
  unit: string;
  caloriesPer100: number;
  proteinPer100: number;
  carbsPer100: number;
  fatPer100: number;
}

export interface FoodMeta {
  role: FoodRole;
  mealTimes: Set<MealTime>;
  tags: Set<string>;
  allergens: Set<string>;
  priceRp: number;
}

export interface CoachFood {
  item: FoodItem;
  meta: FoodMeta;
}

export interface Nutrition {
  calories: number;
  protein: number;
  carbs: number;
  fat: number;
}

export const ZERO_NUTRITION: Nutrition = { calories: 0, protein: 0, carbs: 0, fat: 0 };

interface RawFood {
  id: string;
  name: string;
  category: string;
  aliases: string[];
  serving_label: string;
  serving_size: number;
  unit: string;
  calories_per_100: number;
  protein_per_100: number;
  carbs_per_100: number;
  fat_per_100: number;
  meta: {
    role: FoodRole;
    meal_times: MealTime[];
    tags: string[];
    allergens: string[];
    price_rp: number;
  } | null;
}

const rawFoods = (catalogJson as { foods: RawFood[] }).foods;

export const FOODS: FoodItem[] = rawFoods.map((raw) => ({
  id: raw.id,
  name: raw.name,
  category: raw.category,
  aliases: raw.aliases,
  servingLabel: raw.serving_label,
  servingSize: raw.serving_size,
  unit: raw.unit,
  caloriesPer100: raw.calories_per_100,
  proteinPer100: raw.protein_per_100,
  carbsPer100: raw.carbs_per_100,
  fatPer100: raw.fat_per_100,
}));

export const FOOD_META = new Map<string, FoodMeta>(
  rawFoods.filter((raw) => raw.meta).map((raw) => [raw.id, {
    role: raw.meta!.role,
    mealTimes: new Set(raw.meta!.meal_times),
    tags: new Set(raw.meta!.tags),
    allergens: new Set(raw.meta!.allergens),
    priceRp: raw.meta!.price_rp,
  }]),
);

/** Gizi untuk sejumlah gram/ml (identik dengan FoodItem.nutritionFor). */
export function nutritionFor(item: FoodItem, amount: number): Nutrition {
  const factor = amount <= 0 ? 0 : amount / 100;
  return {
    calories: item.caloriesPer100 * factor,
    protein: item.proteinPer100 * factor,
    carbs: item.carbsPer100 * factor,
    fat: item.fatPer100 * factor,
  };
}

export function perServing(item: FoodItem): Nutrition {
  return nutritionFor(item, item.servingSize);
}

export function addNutrition(a: Nutrition, b: Nutrition): Nutrition {
  return {
    calories: a.calories + b.calories,
    protein: a.protein + b.protein,
    carbs: a.carbs + b.carbs,
    fat: a.fat + b.fat,
  };
}

/** "1 porsi (150 g)". */
export function servingDescription(item: FoodItem): string {
  const size = Number.isInteger(item.servingSize)
    ? item.servingSize.toFixed(0)
    : item.servingSize.toFixed(1);
  return `${item.servingLabel} (${size} ${item.unit})`;
}

export function fits(food: CoachFood, time: MealTime): boolean {
  return food.meta.mealTimes.has(time);
}

/** Makanan yang boleh disarankan mesin (punya waktu makan). */
export function defaultCoachCatalog(): CoachFood[] {
  const result: CoachFood[] = [];
  for (const item of FOODS) {
    const meta = FOOD_META.get(item.id);
    if (meta && meta.mealTimes.size > 0) result.push({ item, meta });
  }
  return result;
}
