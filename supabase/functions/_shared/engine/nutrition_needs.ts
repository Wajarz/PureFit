// Port dari lib/features/ai_coach/engine/nutrition_needs.dart.

import { dartRound } from "./numbers.ts";

export const KCAL_PER_KG = 7700;
export const MIN_ADJUSTMENT = 300;
export const MAX_ADJUSTMENT = 500;

const ACTIVITY_FACTORS: Record<string, number> = {
  sedentary: 1.2,
  lightly_active: 1.375,
  moderately_active: 1.55,
  very_active: 1.725,
  extra_active: 1.9,
};

export interface NeedsInput {
  weightKg: number;
  heightCm: number;
  age: number;
  gender: string;
  activityLevel: string;
  goalType: string;
  targetWeightKg?: number | null;
  targetWeeks?: number | null;
}

export interface NutritionNeeds {
  bmr: number;
  tdee: number;
  adjustment: number;
  rawTarget: number;
  targetCalories: number;
  minimumCalories: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
  clampedToMinimum: boolean;
}

export function minimumFor(gender: string): number {
  return gender.toLowerCase() === "male" ? 1500 : 1200;
}

export function macrosFor(calories: number): { protein: number; carbs: number; fat: number } {
  return {
    protein: dartRound((calories * 0.30) / 4),
    carbs: dartRound((calories * 0.40) / 4),
    fat: dartRound((calories * 0.30) / 9),
  };
}

export function calculateBmr(weight: number, height: number, age: number, gender: string): number {
  return gender.toLowerCase() === "male"
    ? 10 * weight + 6.25 * height - 5 * age + 5
    : 10 * weight + 6.25 * height - 5 * age - 161;
}

export function calculateTdee(bmr: number, activityLevel: string): number {
  return bmr * (ACTIVITY_FACTORS[activityLevel] ?? 1.2);
}

export function adjustmentFor(
  goalType: string,
  currentWeightKg: number,
  targetWeightKg: number,
  targetWeeks: number,
): number {
  if (goalType !== "weight_loss" && goalType !== "weight_gain") return 0;
  const diff = Math.abs(currentWeightKg - targetWeightKg);
  if (targetWeeks <= 0 || diff <= 0) return MAX_ADJUSTMENT;
  const perDay = (diff / targetWeeks) * KCAL_PER_KG / 7;
  return Math.min(MAX_ADJUSTMENT, Math.max(MIN_ADJUSTMENT, dartRound(perDay)));
}

export function calculateNeeds(input: NeedsInput): NutritionNeeds {
  const bmr = calculateBmr(input.weightKg, input.heightCm, input.age, input.gender);
  const tdee = calculateTdee(bmr, input.activityLevel);
  const adjustment = adjustmentFor(
    input.goalType,
    input.weightKg,
    input.targetWeightKg ?? input.weightKg,
    input.targetWeeks ?? 0,
  );
  const raw = dartRound(
    input.goalType === "weight_loss"
      ? tdee - adjustment
      : input.goalType === "weight_gain"
      ? tdee + adjustment
      : tdee,
  );
  const minimum = minimumFor(input.gender);
  const target = raw < minimum ? minimum : raw;
  const macros = macrosFor(target);
  return {
    bmr,
    tdee,
    adjustment,
    rawTarget: raw,
    targetCalories: target,
    minimumCalories: minimum,
    proteinG: macros.protein,
    carbsG: macros.carbs,
    fatG: macros.fat,
    clampedToMinimum: raw < minimum,
  };
}
