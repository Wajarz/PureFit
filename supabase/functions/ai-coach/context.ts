import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

// Membangun ringkasan data pengguna untuk AI Coach dari database
// (profil, catatan makan 7 hari, tren berat). Semua query memakai token
// user sehingga RLS tetap berlaku.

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

export interface ClientSnapshot {
  /** Menit offset zona waktu perangkat terhadap UTC (WIB = 420). */
  timezoneOffsetMinutes: number;
  waterMl: number;
  burnedCalories: number;
}

const ACTIVITY: Record<string, { label: string; factor: number }> = {
  sedentary: { label: "jarang bergerak", factor: 1.2 },
  lightly_active: { label: "aktif ringan", factor: 1.375 },
  moderately_active: { label: "aktif sedang", factor: 1.55 },
  very_active: { label: "sangat aktif", factor: 1.725 },
  extra_active: { label: "ekstra aktif", factor: 1.9 },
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

/** Hilangkan karakter yang bisa dipakai untuk memalsukan tag/instruksi. */
function clean(value: string | null | undefined, max = 60): string {
  if (!value) return "";
  return value.replace(/[<>{}\[\]`]/g, "").replace(/\s+/g, " ").trim().slice(0, max);
}

function cleanList(values: string[] | null | undefined): string {
  const list = (values ?? []).map((v) => clean(v, 40)).filter(Boolean).slice(0, 10);
  return list.length ? list.join(", ") : "-";
}

/**
 * Defisit/surplus harian sesuai laju yang diminta (kg/minggu × 7700 / 7),
 * dibatasi 300–500 kkal; 500 jika target waktu tidak jelas. Identik dengan
 * NutritionNeeds.adjustmentFor di aplikasi (nutrition_needs.dart).
 */
function adjustmentFor(profile: ProfileRow): number {
  if (profile.goal_type !== "weight_loss" && profile.goal_type !== "weight_gain") return 0;
  const diff = Math.abs((profile.weight_kg ?? 0) - (profile.target_weight_kg ?? profile.weight_kg ?? 0));
  const weeks = profile.target_weeks ?? 0;
  if (weeks <= 0 || diff <= 0) return 500;
  return Math.min(500, Math.max(300, Math.round((diff / weeks) * 7700 / 7)));
}

/** Target kalori dengan rumus yang sama seperti di aplikasi (NutritionNeeds). */
export function dailyTarget(profile: ProfileRow): number | null {
  const { weight_kg: w, height_cm: h, age, gender } = profile;
  if (!w || !h || !age || !gender) return null;
  const bmr = 10 * w + 6.25 * h - 5 * age + (gender === "male" ? 5 : -161);
  const tdee = bmr * (ACTIVITY[profile.activity_level ?? ""]?.factor ?? 1.2);
  let target = tdee;
  if (profile.goal_type === "weight_loss") target -= adjustmentFor(profile);
  if (profile.goal_type === "weight_gain") target += adjustmentFor(profile);
  const minimum = gender === "male" ? 1500 : 1200;
  return Math.max(Math.round(target), minimum);
}

function localDayKey(date: Date, offsetMinutes: number): string {
  return new Date(date.getTime() + offsetMinutes * 60_000).toISOString().slice(0, 10);
}

export async function buildUserContext(
  supabase: SupabaseClient,
  userId: string,
  snapshot: ClientSnapshot,
): Promise<string> {
  const now = new Date();
  const since = new Date(now.getTime() - 8 * 24 * 60 * 60 * 1000).toISOString();

  const [profileRes, logsRes, weightRes] = await Promise.all([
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
  ]);

  const lines: string[] = [];
  const profile = profileRes.data as ProfileRow | null;
  const offset = snapshot.timezoneOffsetMinutes;
  const todayKey = localDayKey(now, offset);

  let target: number | null = null;
  if (profile) {
    target = dailyTarget(profile);
    const name = clean(profile.full_name, 40);
    if (name) lines.push(`Nama panggilan: ${name}`);
    const parts: string[] = [];
    if (profile.gender) parts.push(profile.gender === "male" ? "laki-laki" : "perempuan");
    if (profile.age) parts.push(`${profile.age} tahun`);
    if (profile.height_cm) parts.push(`tinggi ${profile.height_cm} cm`);
    if (profile.weight_kg) parts.push(`berat ${profile.weight_kg} kg`);
    if (profile.height_cm && profile.weight_kg) {
      const bmi = profile.weight_kg / Math.pow(profile.height_cm / 100, 2);
      parts.push(`BMI ${bmi.toFixed(1)}`);
    }
    if (parts.length) lines.push(`Profil: ${parts.join(", ")}`);
    if (profile.goal_type) {
      let goal = `Tujuan: ${GOAL[profile.goal_type] ?? profile.goal_type}`;
      if (profile.goal_type !== "maintain" && profile.target_weight_kg) {
        goal += ` ke ${profile.target_weight_kg} kg`;
        if (profile.target_weeks) goal += ` dalam ${profile.target_weeks} minggu`;
      }
      lines.push(goal);
    }
    if (profile.activity_level) {
      lines.push(`Aktivitas: ${ACTIVITY[profile.activity_level]?.label ?? "-"}`);
    }
    if (target) {
      lines.push(
        `Target harian: ${target} kkal (protein ${Math.round((target * 0.3) / 4)} g, karbohidrat ${Math.round((target * 0.4) / 4)} g, lemak ${Math.round((target * 0.3) / 9)} g)`,
      );
    }
    lines.push(`Preferensi makanan: ${cleanList(profile.diet_preferences)}`);
    lines.push(`Alergi: ${cleanList(profile.allergies)}`);
    lines.push(`Kondisi kesehatan: ${cleanList(profile.health_conditions)}`);
  } else {
    lines.push("Profil: belum diisi");
  }

  // Ringkasan makan per hari.
  const logs = (logsRes.data ?? []) as FoodLogRow[];
  const byDay = new Map<string, FoodLogRow[]>();
  for (const log of logs) {
    const key = localDayKey(new Date(log.logged_at), offset);
    byDay.set(key, [...(byDay.get(key) ?? []), log]);
  }

  const todayLogs = byDay.get(todayKey) ?? [];
  const sum = (rows: FoodLogRow[], field: keyof FoodLogRow) =>
    rows.reduce((total, row) => total + Number(row[field] ?? 0), 0);
  const todayCalories = Math.round(sum(todayLogs, "calories"));
  const water = Math.round(snapshot.waterMl);
  const burned = Math.round(snapshot.burnedCalories);

  let today = `Hari ini: masuk ${todayCalories} kkal dari ${todayLogs.length} catatan`;
  today += ` (protein ${Math.round(sum(todayLogs, "protein_g"))} g, karbo ${Math.round(sum(todayLogs, "carbs_g"))} g, lemak ${Math.round(sum(todayLogs, "fat_g"))} g)`;
  if (burned > 0) today += `, terbakar olahraga ${burned} kkal`;
  today += `, air minum ${water} ml`;
  if (target) {
    const remaining = target + burned - todayCalories;
    today += remaining >= 0
      ? `, sisa sekitar ${remaining} kkal`
      : `, melewati target sekitar ${Math.abs(remaining)} kkal`;
  }
  lines.push(today);

  if (todayLogs.length) {
    const items = todayLogs
      .slice(-12)
      .map((log) => `${MEAL[log.meal_type] ?? log.meal_type}: ${clean(log.name, 40)} (${log.calories} kkal)`);
    lines.push(`Catatan makan hari ini: ${items.join("; ")}`);
  }

  const pastDays = [...byDay.entries()].filter(([key]) => key !== todayKey);
  if (pastDays.length) {
    const totals = pastDays.map(([, rows]) => sum(rows, "calories"));
    const avg = Math.round(totals.reduce((a, b) => a + b, 0) / totals.length);
    lines.push(`Rata-rata 7 hari terakhir: ${avg} kkal/hari (${pastDays.length} hari tercatat)`);
  } else {
    lines.push("Rata-rata 7 hari terakhir: belum ada data");
  }

  const weights = ((weightRes.data ?? []) as WeightRow[]).slice().reverse();
  if (weights.length >= 2) {
    const first = weights[0];
    const last = weights[weights.length - 1];
    const days = Math.max(
      1,
      Math.round((new Date(last.logged_at).getTime() - new Date(first.logged_at).getTime()) / 86_400_000),
    );
    lines.push(
      `Tren berat: ${first.weight_kg} kg → ${last.weight_kg} kg dalam ${days} hari (${weights.length} catatan)`,
    );
  } else if (weights.length === 1) {
    lines.push(`Berat terakhir dicatat: ${weights[0].weight_kg} kg`);
  }

  return `<data_pengguna>\n${lines.join("\n")}\n</data_pengguna>`;
}
