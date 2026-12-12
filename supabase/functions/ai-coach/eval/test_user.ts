// Pengguna uji fiktif "Rina" untuk eval dan tes (bukan data pengguna asli).
// Dibangun dengan assembleCoachData yang sama seperti produksi, sehingga teks
// <data_pengguna> dan data untuk tool selalu konsisten.

import { assembleCoachData, type CoachData } from "../context.ts";

/** Waktu tetap: 4 Desember 2026 pukul 18.30 WIB. */
export const TEST_NOW = new Date("2026-12-04T11:30:00Z");

const WIB = 420;

function at(daysAgo: number, hourWib: number): string {
  const day = new Date(TEST_NOW.getTime() - daysAgo * 86_400_000);
  const date = new Date(Date.UTC(day.getUTCFullYear(), day.getUTCMonth(), day.getUTCDate(), hourWib - 7));
  return date.toISOString();
}

export function rinaData(now = TEST_NOW): CoachData {
  const logs = [
    { name: "Nasi uduk", meal_type: "sarapan", calories: 420, protein_g: 10, carbs_g: 52, fat_g: 18, logged_at: at(0, 7) },
    { name: "Gado-gado", meal_type: "makan_siang", calories: 300, protein_g: 27, carbs_g: 25, fat_g: 9, logged_at: at(0, 12) },
    { name: "Pisang", meal_type: "camilan", calories: 100, protein_g: 1, carbs_g: 25, fat_g: 0, logged_at: at(0, 16) },
  ];
  // 6 hari sebelumnya, masing-masing 1410 kkal.
  for (let d = 1; d <= 6; d++) {
    logs.push(
      { name: "Nasi putih + ayam bakar", meal_type: "makan_siang", calories: 810, protein_g: 45, carbs_g: 90, fat_g: 25, logged_at: at(d, 12) },
      { name: "Nasi + tempe + sayur", meal_type: "makan_malam", calories: 600, protein_g: 25, carbs_g: 80, fat_g: 18, logged_at: at(d, 19) },
    );
  }
  return assembleCoachData({
    profile: {
      name: "Rina",
      gender: "female",
      age: 28,
      heightCm: 158,
      weightKg: 62,
      targetWeightKg: 55,
      targetWeeks: 20,
      activityLevel: "lightly_active",
      goalType: "weight_loss",
      dietPreferences: ["halal", "suka pedas"],
      allergies: ["udang"],
      healthConditions: [],
    },
    logs,
    weights: [
      { weight_kg: 62, logged_at: at(0, 6) },
      { weight_kg: 62.4, logged_at: at(5, 6) },
      { weight_kg: 62.6, logged_at: at(10, 6) },
      { weight_kg: 62.9, logged_at: at(15, 6) },
      { weight_kg: 63.2, logged_at: at(21, 6) },
    ],
    plan: null,
    snapshot: {
      timezoneOffsetMinutes: WIB,
      waterMl: 1200,
      burnedCalories: 150,
      workouts: [
        { type: "walking", minutes: 30, calories: 150, date: new Date(at(0, 6)) },
        { type: "running", minutes: 25, calories: 210, date: new Date(at(2, 6)) },
        { type: "walking", minutes: 40, calories: 190, date: new Date(at(4, 17)) },
      ],
    },
    now,
  });
}
