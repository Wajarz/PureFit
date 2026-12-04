// Port dari lib/features/ai_coach/engine/meal_builder.dart.

import {
  addNutrition,
  type CoachFood,
  fits,
  type MealTime,
  type Nutrition,
  nutritionFor,
  perServing,
  TAG,
  ZERO_NUTRITION,
} from "./catalog.ts";
import { allows, type DietFilter } from "./diet_filter.ts";
import { dartDoubleString, dartRound } from "./numbers.ts";

export const POKOK_PORTIONS = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
export const LAUK_PORTIONS = [1.0, 1.5, 2.0];
export const LENGKAP_PORTIONS = [0.75, 1.0, 1.25, 1.5];
export const CAMILAN_PORTIONS = [1.0, 1.5, 2.0];

export interface MealComponent {
  food: CoachFood;
  portion: number;
}

export interface MealOption {
  mealTime: MealTime;
  components: MealComponent[];
}

export function componentGrams(c: MealComponent): number {
  return c.food.item.servingSize * c.portion;
}

export function componentNutrition(c: MealComponent): Nutrition {
  return nutritionFor(c.food.item, componentGrams(c));
}

export function componentPrice(c: MealComponent): number {
  return dartRound(c.food.meta.priceRp * c.portion);
}

/** 1.5 -> "1,5"; 0.75 -> "0,75"; 2 -> "2". */
export function formatPortion(value: number): string {
  return value.toFixed(2).replace(/\.?0+$/, "").replace(".", ",");
}

/** "Nasi putih 1,5 porsi (225 g)". */
export function componentLabel(c: MealComponent): string {
  return `${c.food.item.name} ${formatPortion(c.portion)} porsi (${
    dartRound(componentGrams(c))
  } ${c.food.item.unit})`;
}

export function optionNutrition(o: MealOption): Nutrition {
  return o.components.reduce((sum, c) => addNutrition(sum, componentNutrition(c)), ZERO_NUTRITION);
}

export function optionCalories(o: MealOption): number {
  return dartRound(optionNutrition(o).calories);
}

export function optionProtein(o: MealOption): number {
  return optionNutrition(o).protein;
}

export function optionPrice(o: MealOption): number {
  return o.components.reduce((sum, c) => sum + componentPrice(c), 0);
}

/** Item utama untuk aturan variasi: lauk, hidangan lengkap, atau camilan. */
export function optionMain(o: MealOption): CoachFood {
  const main = o.components.find((c) => c.food.meta.role !== "pokok" && c.food.meta.role !== "sayur");
  return (main ?? o.components[0]).food;
}

export function optionTitle(o: MealOption): string {
  return o.components.map((c) => c.food.item.name).join(" + ");
}

/** Kunci unik (id + porsi) sebagai pemutus urutan, sama dengan MealOption.key. */
export function optionKey(o: MealOption): string {
  return o.components.map((c) => `${c.food.item.id}*${dartDoubleString(c.portion)}`).join("+");
}

function isWholeFood(food: CoachFood): boolean {
  return !food.meta.tags.has(TAG.manis) && !food.meta.tags.has(TAG.gorengan);
}

export function portionsFor(food: CoachFood): number[] {
  switch (food.meta.role) {
    case "pokok":
      return POKOK_PORTIONS;
    case "lauk":
      return LAUK_PORTIONS;
    case "lengkap":
      return LENGKAP_PORTIONS;
    case "camilan":
      return isWholeFood(food) ? CAMILAN_PORTIONS : [1.0];
    case "sayur":
      return [1.0, 1.5];
  }
}

function closestPortion(kcalPerPortion: number, portions: number[], target: number): number {
  let best = portions[0];
  let bestDiff = Infinity;
  for (const portion of portions) {
    const diff = Math.abs(kcalPerPortion * portion - target);
    if (diff < bestDiff) {
      bestDiff = diff;
      best = portion;
    }
  }
  return best;
}

export class MealBuilder {
  readonly foods: CoachFood[];

  constructor(catalog: CoachFood[], filter: DietFilter) {
    this.foods = catalog.filter((food) => allows(filter, food));
  }

  private role(time: MealTime, role: CoachFood["meta"]["role"]): CoachFood[] {
    return this.foods.filter((f) => f.meta.role === role && fits(f, time));
  }

  candidates(time: MealTime, targetCalories: number): MealOption[] {
    const result: MealOption[] = [];

    if (time === "camilan") {
      for (const food of this.foods.filter((f) => fits(f, time))) {
        const portions = isWholeFood(food) ? CAMILAN_PORTIONS : [1.0];
        result.push({
          mealTime: time,
          components: [{
            food,
            portion: closestPortion(perServing(food.item).calories, portions, targetCalories),
          }],
        });
      }
      return result;
    }

    for (const food of this.role(time, "lengkap")) {
      result.push({
        mealTime: time,
        components: [{
          food,
          portion: closestPortion(perServing(food.item).calories, LENGKAP_PORTIONS, targetCalories),
        }],
      });
    }

    const pokok = this.role(time, "pokok");
    const lauk = this.role(time, "lauk");
    const sayur: (CoachFood | null)[] = time === "sarapan" ? [null] : this.role(time, "sayur");
    if (sayur.length === 0) return result;

    for (const l of lauk) {
      for (const lp of LAUK_PORTIONS) {
        const laukKcal = perServing(l.item).calories * lp;
        for (const s of sayur) {
          const sayurKcal = s ? perServing(s.item).calories : 0;
          const remaining = targetCalories - laukKcal - sayurKcal;
          for (const p of pokok) {
            const pp = closestPortion(perServing(p.item).calories, POKOK_PORTIONS, remaining);
            const components: MealComponent[] = [{ food: p, portion: pp }, { food: l, portion: lp }];
            if (s) components.push({ food: s, portion: 1.0 });
            result.push({ mealTime: time, components });
          }
        }
      }
    }
    return result;
  }
}
