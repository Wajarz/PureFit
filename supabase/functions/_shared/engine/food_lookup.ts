// Port dari lib/features/ai_coach/engine/food_lookup.dart.

import { FOODS, type FoodItem, type Nutrition, nutritionFor, servingDescription } from "./catalog.ts";
import { dartRound } from "./numbers.ts";

export function normalizeFoodName(value: string): string {
  return value.toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
}

function containsWord(text: string, word: string): boolean {
  return ` ${text} `.includes(` ${word} `);
}

export function findFood(query: string, foods: FoodItem[] = FOODS): FoodItem | null {
  const q = normalizeFoodName(query);
  if (!q) return null;
  let best: FoodItem | null = null;
  let bestScore = 0;
  for (const food of foods) {
    const name = normalizeFoodName(food.name);
    const aliases = food.aliases.map(normalizeFoodName).filter((x) => x.length > 0);
    let score = 0;
    if (name === q) {
      score = 1000;
    } else if (aliases.includes(q)) {
      score = 900;
    } else {
      for (const key of [name, ...aliases]) {
        if (containsWord(q, key)) score = Math.max(score, 100 + key.length);
      }
      if (score === 0 && name.startsWith(q)) score = 60;
      if (score === 0 && containsWord(name, q)) score = 50;
    }
    if (score > bestScore) {
      best = food;
      bestScore = score;
    }
  }
  return best;
}

export interface FoodLookup {
  food: FoodItem;
  amount: number;
  nutrition: Nutrition;
}

export function lookupNutrition(query: string, amount?: number | null, foods?: FoodItem[]): FoodLookup | null {
  const food = findFood(query, foods);
  if (!food) return null;
  const grams = amount == null || amount <= 0 ? food.servingSize : amount;
  return { food, amount: grams, nutrition: nutritionFor(food, grams) };
}

const oneDecimal = (value: number) => dartRound(value * 10) / 10;

/** Sama dengan FoodLookup.toJson() di Dart. */
export function foodLookupJson(lookup: FoodLookup): Record<string, unknown> {
  return {
    id: lookup.food.id,
    nama: lookup.food.name,
    jumlah: `${dartRound(lookup.amount)} ${lookup.food.unit}`,
    porsi_standar: servingDescription(lookup.food),
    kalori_kkal: dartRound(lookup.nutrition.calories),
    protein_g: oneDecimal(lookup.nutrition.protein),
    karbohidrat_g: oneDecimal(lookup.nutrition.carbs),
    lemak_g: oneDecimal(lookup.nutrition.fat),
    sumber: "Database PureFit (TKPI)",
  };
}
