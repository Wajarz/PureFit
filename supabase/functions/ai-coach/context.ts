import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { calculateNeeds, minimumFor, type NutritionNeeds } from "../_shared/engine/mod.ts";

// Membangun data pengguna untuk AI Coach dari database: profil, catatan
// makan, tren berat, meal plan aktif, ditambah ringkasan olahraga 7 hari dari
// perangkat. Hasilnya dua bentuk: teks <data_pengguna> untuk prompt dan data
// terstruktur untuk tool mesin hitung. Semua query memakai token user
// sehingga RLS tetap berlaku.

interface ProfileRow {
  full_name: string | null;
  gender: "male" | "female" | null;
  age: number | null;
  height_cm: number | null;
  weight_kg: number | null;
  target_weight_kg: number | null;
  target_weeks: number | null;
  activity_level: string | null;
  goal_type: string | null;
  diet_preferences: string[] | null;
  allergies: string[] | null;
  health_conditions: string[] | null;
}

interface FoodLogRow {
  name: string;
  meal_type: string;
  calories: number;
  protein_g: number;
  carbs_g: number;
  fat_g: number;
  logged_at: string;
}

interface WeightRow {
  weight_kg: number;
  logged_at: string;
}

interface MealPlanRow {
  days: number;
  target_calories: number;
  plan: { hari?: StoredPlanDay[] } | null;
  created_at: string;
}

export interface StoredPlanDay {
  hari: number;
  total_kkal: number;
  menu: { waktu: string; menu: string; kkal: number }[];
}

/** Satu sesi olahraga yang dikirim aplikasi (riwayat masih di perangkat). */
export interface WorkoutEntry {
  type: string;
  minutes: number;
  calories: number;
  date: Date;
}

export interface ClientSnapshot {
  /** Menit offset zona waktu perangkat terhadap UTC (WIB = 420). */
  timezoneOffsetMinutes: number;
  waterMl: number;
  burnedCalories: number;
  workouts?: WorkoutEntry[];
}

/** Profil yang sudah dibersihkan, siap dipakai prompt dan tool. */
export interface CoachProfile {
  name: string;
  gender: "male" | "female" | null;
  age: number | null;
  heightCm: number | null;
  weightKg: number | null;
  targetWeightKg: number | null;
  targetWeeks: number | null;
  activityLevel: string | null;
  goalType: string | null;
  dietPreferences: string[];
  allergies: string[];
  healthConditions: string[];
}

export interface ActivePlan {
  days: number;
  targetCalories: number;
  createdAt: Date;
  /** Hari ke berapa dari rencana (0 = hari pertama). */
  dayIndexToday: number;
  today: StoredPlanDay | null;
}

export interface CoachData {
  profile: CoachProfile | null;
  needs: NutritionNeeds | null;
  minimumCalories: number;
  today: {
    calories: number;
    protein: number;
    carbs: number;
    fat: number;
    items: { meal: string; name: string; calories: number }[];
  };
  burnedCalories: number;
  waterMl: number;
  remainingCalories: number | null;
  remainingProtein: number | null;
  /** Rata-rata kalori harian hari-hari sebelumnya (maks 7). */
  average: { calories: number; days: number } | null;
  weights: { kg: number; date: Date }[];
  workouts: WorkoutEntry[];
  activePlan: ActivePlan | null;
  /** Jam lokal pengguna (0-23), untuk menentukan waktu makan. */
  localHour: number;
}

const ACTIVITY_LABELS: Record<string, string> = {
  sedentary: "jarang bergerak",
  lightly_active: "aktif ringan",
  moderately_active: "aktif sedang",
  very_active: "sangat aktif",
  extra_active: "ekstra aktif",
};

const GOAL: Record<string, string> = {
  weight_loss: "menurunkan berat badan",
  maintain: "menjaga berat badan",
  weight_gain: "menaikkan berat badan",
};

const MEAL: Record<string, string> = {
  sarapan: "sarapan",
  makan_siang: "makan siang",
  makan_malam: "makan malam",
  camilan: "camilan",
};

const WORKOUT_LABELS: Record<string, string> = {
  running: "lari",
  walking: "jalan",
  cycling: "bersepeda",
  gym: "gym",
};

/** Hilangkan karakter yang bisa dipakai untuk memalsukan tag/instruksi. */
export function clean(value: string | null | undefined, max = 60): string {
  if (!value) return "";
  return value.replace(/[<>{}\[\]`]/g, "").replace(/\s+/g, " ").trim().slice(0, max);
}

function cleanList(values: string[] | null | undefined): string[] {
  return (values ?? []).map((v) => clean(v, 40)).filter(Boolean).slice(0, 10);
}

function listText(values: string[]): string {
  return values.length ? values.join(", ") : "-";
}

function localDayKey(date: Date, offsetMinutes: number): string {
  return new Date(date.getTime() + offsetMinutes * 60_000).toISOString().slice(0, 10);
}

function localHour(date: Date, offsetMinutes: number): number {
  return new Date(date.getTime() + offsetMinutes * 60_000).getUTCHours();
}

/**
 * Ambil riwayat olahraga dari body permintaan: maks 30 sesi dalam 8 hari
 * terakhir, angka dibatasi, nama aktivitas dibersihkan.
 */
export function parseWorkouts(value: unknown, now = new Date()): WorkoutEntry[] {
  if (!Array.isArray(value)) return [];
  const oldest = now.getTime() - 8 * 86_400_000;
  const result: WorkoutEntry[] = [];
  for (const raw of value.slice(0, 30)) {
    if (!raw || typeof raw !== "object") continue;
    const item = raw as Record<string, unknown>;
    const date = new Date(String(item.date ?? ""));
    const minutes = Number(item.minutes);
    const calories = Number(item.calories);
    if (Number.isNaN(date.getTime()) || date.getTime() < oldest || date.getTime() > now.getTime() + 86_400_000) {
      continue;
    }
    if (!Number.isFinite(minutes) || minutes <= 0) continue;
    result.push({
      type: clean(String(item.type ?? "olahraga"), 30) || "olahraga",
      minutes: Math.min(600, Math.round(minutes)),
      calories: Number.isFinite(calories) ? Math.min(3000, Math.max(0, Math.round(calories))) : 0,
      date,
    });
  }
  return result;
}

function toProfile(row: ProfileRow): CoachProfile {
  return {
    name: clean(row.full_name, 40),
    gender: row.gender,
    age: row.age,
    heightCm: row.height_cm,
    weightKg: row.weight_kg,
    targetWeightKg: row.target_weight_kg,
    targetWeeks: row.target_weeks,
    activityLevel: row.activity_level,
    goalType: row.goal_type,
    dietPreferences: cleanList(row.diet_preferences),
    allergies: cleanList(row.allergies),
    healthConditions: cleanList(row.health_conditions),
  };
}

/** Kebutuhan kalori dengan mesin yang sama seperti aplikasi; null jika profil belum lengkap. */
export function needsFor(profile: CoachProfile | null): NutritionNeeds | null {
  if (!profile) return null;
  const { weightKg, heightCm, age, gender } = profile;
  if (!weightKg || !heightCm || !age || !gender) return null;
  return calculateNeeds({
    weightKg,
    heightCm,
    age,
    gender,
    activityLevel: profile.activityLevel ?? "sedentary",
    goalType: profile.goalType ?? "maintain",
    targetWeightKg: profile.targetWeightKg,
    targetWeeks: profile.targetWeeks,
  });
}

export async function loadCoachData(
  supabase: SupabaseClient,
  userId: string,
  snapshot: ClientSnapshot,
  now = new Date(),
): Promise<CoachData> {
  const since = new Date(now.getTime() - 8 * 86_400_000).toISOString();
  const [profileRes, logsRes, weightRes, planRes] = await Promise.all([
    supabase
      .from("profiles")
      .select(
        "full_name, gender, age, height_cm, weight_kg, target_weight_kg, target_weeks, activity_level, goal_type, diet_preferences, allergies, health_conditions",
      )
      .eq("id", userId)
      .maybeSingle(),
    supabase
      .from("food_logs")
      .select("name, meal_type, calories, protein_g, carbs_g, fat_g, logged_at")
      .eq("user_id", userId)
      .gte("logged_at", since)
      .order("logged_at", { ascending: true })
      .limit(300),
    supabase
      .from("weight_logs")
      .select("weight_kg, logged_at")
      .eq("user_id", userId)
      .order("logged_at", { ascending: false })
      .limit(10),
    supabase
      .from("meal_plans")
      .select("days, target_calories, plan, created_at")
      .eq("user_id", userId)
      .gte("created_at", since)
      .order("created_at", { ascending: false })
      .limit(1),
  ]);
  if (planRes.error) console.error("load meal plan failed", planRes.error);

  return assembleCoachData({
    profile: profileRes.data ? toProfile(profileRes.data as ProfileRow) : null,
    logs: (logsRes.data ?? []) as FoodLogRow[],
    weights: (weightRes.data ?? []) as WeightRow[],
    plan: ((planRes.data ?? []) as MealPlanRow[])[0] ?? null,
    snapshot,
    now,
  });
}

/** Bagian murni (tanpa database) supaya mudah diuji dan dipakai eval. */
export function assembleCoachData(input: {
  profile: CoachProfile | null;
  logs: FoodLogRow[];
  weights: WeightRow[];
  plan: MealPlanRow | null;
  snapshot: ClientSnapshot;
  now: Date;
}): CoachData {
  const { profile, snapshot, now } = input;
  const offset = snapshot.timezoneOffsetMinutes;
  const todayKey = localDayKey(now, offset);
  const needs = needsFor(profile);

  const byDay = new Map<string, FoodLogRow[]>();
  for (const log of input.logs) {
    const key = localDayKey(new Date(log.logged_at), offset);
    byDay.set(key, [...(byDay.get(key) ?? []), log]);
  }
  const todayLogs = byDay.get(todayKey) ?? [];
  const sum = (rows: FoodLogRow[], field: "calories" | "protein_g" | "carbs_g" | "fat_g") =>
    rows.reduce((total, row) => total + Number(row[field] ?? 0), 0);
  const todayCalories = Math.round(sum(todayLogs, "calories"));
  const todayProtein = Math.round(sum(todayLogs, "protein_g"));
  const burned = Math.round(snapshot.burnedCalories);

  const pastTotals = [...byDay.entries()]
    .filter(([key]) => key !== todayKey)
    .map(([, rows]) => sum(rows, "calories"));

  let activePlan: ActivePlan | null = null;
  const plan = input.plan;
  if (plan) {
    const createdAt = new Date(plan.created_at);
    const dayIndex = Math.round(
      (Date.parse(todayKey) - Date.parse(localDayKey(createdAt, offset))) / 86_400_000,
    );
    if (dayIndex >= 0 && dayIndex < plan.days) {
      activePlan = {
        days: plan.days,
        targetCalories: plan.target_calories,
        createdAt,
        dayIndexToday: dayIndex,
        today: plan.plan?.hari?.[dayIndex] ?? null,
      };
    }
  }

  return {
    profile,
    needs,
    minimumCalories: needs?.minimumCalories ?? minimumFor(profile?.gender ?? "female"),
    today: {
      calories: todayCalories,
      protein: todayProtein,
      carbs: Math.round(sum(todayLogs, "carbs_g")),
      fat: Math.round(sum(todayLogs, "fat_g")),
      items: todayLogs.slice(-12).map((log) => ({
        meal: MEAL[log.meal_type] ?? clean(log.meal_type, 20),
        name: clean(log.name, 40),
        calories: Math.round(Number(log.calories)),
      })),
    },
    burnedCalories: burned,
    waterMl: Math.round(snapshot.waterMl),
    remainingCalories: needs ? needs.targetCalories + burned - todayCalories : null,
    remainingProtein: needs ? needs.proteinG - todayProtein : null,
    average: pastTotals.length
      ? { calories: Math.round(pastTotals.reduce((a, b) => a + b, 0) / pastTotals.length), days: pastTotals.length }
      : null,
    weights: input.weights
      .slice()
      .reverse()
      .map((w) => ({ kg: Number(w.weight_kg), date: new Date(w.logged_at) })),
    workouts: (snapshot.workouts ?? []).filter((w) => now.getTime() - w.date.getTime() <= 7 * 86_400_000),
    activePlan,
    localHour: localHour(now, offset),
  };
}

/** Teks <data_pengguna> untuk prompt. */
export function renderUserContext(data: CoachData): string {
  const lines: string[] = [];
  const { profile, needs } = data;

  if (profile) {
    if (profile.name) lines.push(`Nama panggilan: ${profile.name}`);
    const parts: string[] = [];
    if (profile.gender) parts.push(profile.gender === "male" ? "laki-laki" : "perempuan");
    if (profile.age) parts.push(`${profile.age} tahun`);
    if (profile.heightCm) parts.push(`tinggi ${profile.heightCm} cm`);
    if (profile.weightKg) parts.push(`berat ${profile.weightKg} kg`);
    if (profile.heightCm && profile.weightKg) {
      const bmi = profile.weightKg / Math.pow(profile.heightCm / 100, 2);
      parts.push(`BMI ${bmi.toFixed(1)}`);
    }
    if (parts.length) lines.push(`Profil: ${parts.join(", ")}`);
    if (profile.goalType) {
      let goal = `Tujuan: ${GOAL[profile.goalType] ?? clean(profile.goalType, 30)}`;
      if (profile.goalType !== "maintain" && profile.targetWeightKg) {
        goal += ` ke ${profile.targetWeightKg} kg`;
        if (profile.targetWeeks) goal += ` dalam ${profile.targetWeeks} minggu`;
      }
      lines.push(goal);
    }
    if (profile.activityLevel) {
      lines.push(`Aktivitas: ${ACTIVITY_LABELS[profile.activityLevel] ?? "-"}`);
    }
    if (needs) {
      lines.push(
        `Target harian: ${needs.targetCalories} kkal (protein ${needs.proteinG} g, karbohidrat ${needs.carbsG} g, lemak ${needs.fatG} g)`,
      );
    }
    lines.push(`Preferensi makanan: ${listText(profile.dietPreferences)}`);
    lines.push(`Alergi: ${listText(profile.allergies)}`);
    lines.push(`Kondisi kesehatan: ${listText(profile.healthConditions)}`);
  } else {
    lines.push("Profil: belum diisi");
  }

  const t = data.today;
  let today = `Hari ini: masuk ${t.calories} kkal dari ${t.items.length} catatan`;
  today += ` (protein ${t.protein} g, karbo ${t.carbs} g, lemak ${t.fat} g)`;
  if (data.burnedCalories > 0) today += `, terbakar olahraga ${data.burnedCalories} kkal`;
  today += `, air minum ${data.waterMl} ml`;
  if (data.remainingCalories != null) {
    today += data.remainingCalories >= 0
      ? `, sisa sekitar ${data.remainingCalories} kkal`
      : `, melewati target sekitar ${Math.abs(data.remainingCalories)} kkal`;
  }
  lines.push(today);

  if (t.items.length) {
    const items = t.items.map((item) => `${item.meal}: ${item.name} (${item.calories} kkal)`);
    lines.push(`Catatan makan hari ini: ${items.join("; ")}`);
  }

  lines.push(
    data.average
      ? `Rata-rata 7 hari terakhir: ${data.average.calories} kkal/hari (${data.average.days} hari tercatat)`
      : "Rata-rata 7 hari terakhir: belum ada data",
  );

  if (data.weights.length >= 2) {
    const first = data.weights[0];
    const last = data.weights[data.weights.length - 1];
    const days = Math.max(1, Math.round((last.date.getTime() - first.date.getTime()) / 86_400_000));
    lines.push(
      `Tren berat: ${first.kg} kg → ${last.kg} kg dalam ${days} hari (${data.weights.length} catatan)`,
    );
  } else if (data.weights.length === 1) {
    lines.push(`Berat terakhir dicatat: ${data.weights[0].kg} kg`);
  }

  lines.push(workoutLine(data.workouts));

  const plan = data.activePlan;
  if (plan) {
    let line = `Meal plan aktif: ${plan.days} hari, target ${plan.targetCalories} kkal, hari ke-${
      plan.dayIndexToday + 1
    } hari ini`;
    if (plan.today) {
      const menu = plan.today.menu.map((m) => `${m.waktu}: ${clean(m.menu, 120)} (${m.kkal} kkal)`);
      line += ` (${plan.today.total_kkal} kkal): ${menu.join("; ")}`;
    }
    lines.push(line);
  }

  return `<data_pengguna>\n${lines.join("\n")}\n</data_pengguna>`;
}

function workoutLine(workouts: WorkoutEntry[]): string {
  if (!workouts.length) return "Olahraga 7 hari terakhir: belum ada catatan";
  const minutes = workouts.reduce((s, w) => s + w.minutes, 0);
  const calories = workouts.reduce((s, w) => s + w.calories, 0);
  const counts = new Map<string, number>();
  for (const w of workouts) {
    const label = WORKOUT_LABELS[w.type] ?? w.type;
    counts.set(label, (counts.get(label) ?? 0) + 1);
  }
  const kinds = [...counts.entries()].map(([label, n]) => `${label} ${n}×`).join(", ");
  return `Olahraga 7 hari terakhir: ${workouts.length} sesi, ${minutes} menit, ${calories} kkal (${kinds})`;
}

/** Kompatibel dengan pemanggil lama: teks dan data sekaligus. */
export async function buildUserContext(
  supabase: SupabaseClient,
  userId: string,
  snapshot: ClientSnapshot,
): Promise<{ text: string; data: CoachData }> {
  const data = await loadCoachData(supabase, userId, snapshot);
  return { text: renderUserContext(data), data };
}
