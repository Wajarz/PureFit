import { test } from "node:test";
import assert from "node:assert/strict";
import { dailyTarget, macroTargets } from "./context.ts";

const woman = {
  gender: "female",
  age: 30,
  height_cm: 160,
  weight_kg: 60,
  activity_level: "lightly_active",
  goal_type: "weight_loss",
  health_conditions: [] as string[],
};
// BMR = 600 + 1000 - 150 - 161 = 1289
const tdee = Math.round(1289 * 1.375);

test("dailyTarget: defisit 500, tanpa defisit saat hamil/menyusui", () => {
  // deno-lint-ignore no-explicit-any
  assert.equal(dailyTarget(woman as any), tdee - 500);
  // deno-lint-ignore no-explicit-any
  assert.equal(dailyTarget({ ...woman, health_conditions: ["Hamil/menyusui"] } as any), tdee);
});

test("macroTargets sama dengan CalorieCalculator.calculateMacros", () => {
  assert.deepEqual(macroTargets(3312, 60), { protein: 120, fat: 110, carbs: 461 });
  assert.deepEqual(macroTargets(1344, 62), { protein: 101, fat: 45, carbs: 134 });
  assert.deepEqual(macroTargets(3312, null), { protein: 248, fat: 110, carbs: 333 });
});
