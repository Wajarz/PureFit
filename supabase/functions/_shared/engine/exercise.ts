// Port dari lib/features/ai_coach/engine/exercise_advisor.dart.

import { dartRound } from "./numbers.ts";

export type Intensity = "ringan" | "sedang" | "berat";
export type ActivityKind = "kardio" | "kekuatan" | "kelenturan";

export interface ExerciseActivity {
  id: string;
  name: string;
  met: number;
  intensity: Intensity;
  kind: ActivityKind;
  equipment: string | null;
  aliases: string[];
}

export const EQUIPMENT = ["sepeda", "dumbbell", "tali", "kolam"] as const;

const a = (
  id: string,
  name: string,
  met: number,
  intensity: Intensity,
  kind: ActivityKind,
  equipment: string | null,
  aliases: string[],
): ExerciseActivity => ({ id, name, met, intensity, kind, equipment, aliases });

/** Tabel MET (Compendium of Physical Activities, dibulatkan). */
export const EXERCISE_ACTIVITIES: ExerciseActivity[] = [
  a("jalan_santai", "Jalan santai", 3.0, "ringan", "kardio", null, ["jalan kaki", "jalan"]),
  a("jalan_cepat", "Jalan cepat", 4.3, "sedang", "kardio", null, ["brisk walking", "jalan cepat"]),
  a("jogging", "Jogging", 7.0, "berat", "kardio", null, ["lari pelan", "lari", "running"]),
  a("bersepeda_santai", "Bersepeda santai", 4.0, "sedang", "kardio", "sepeda", ["sepeda santai", "gowes santai"]),
  a("bersepeda", "Bersepeda sedang (16–19 km/jam)", 6.8, "berat", "kardio", "sepeda", ["sepeda", "gowes", "cycling"]),
  a("senam_aerobik", "Senam aerobik", 6.5, "sedang", "kardio", null, ["senam", "aerobik", "zumba"]),
  a("lompat_tali", "Lompat tali", 11.0, "berat", "kardio", "tali", ["skipping", "jump rope"]),
  a("renang", "Renang santai", 6.0, "sedang", "kardio", "kolam", ["berenang", "swimming"]),
  a(
    "latihan_beban_tubuh",
    "Latihan beban tubuh (push up, squat, plank)",
    3.8,
    "sedang",
    "kekuatan",
    null,
    ["bodyweight", "push up", "squat", "calisthenics"],
  ),
  a("angkat_beban", "Angkat beban", 5.0, "sedang", "kekuatan", "dumbbell", ["gym", "beban", "dumbbell", "weight training"]),
  a("yoga", "Yoga / peregangan", 2.5, "ringan", "kelenturan", null, ["peregangan", "stretching", "pilates"]),
];

/** Kecocokan terpanjang menang ("jalan cepat" bukan "jalan santai"). */
export function findActivity(query: string): ExerciseActivity | null {
  const q = query.toLowerCase().trim();
  let best: ExerciseActivity | null = null;
  let bestLength = 0;
  for (const activity of EXERCISE_ACTIVITIES) {
    if (activity.id === q) return activity;
    for (const key of [activity.name.toLowerCase(), ...activity.aliases]) {
      if (q.includes(key) && key.length > bestLength) {
        best = activity;
        bestLength = key.length;
      }
    }
  }
  return best;
}

/** Kalori terbakar = MET × berat (kg) × durasi (jam). */
export function burnedCalories(activity: ExerciseActivity, weightKg: number, minutes: number): number {
  if (weightKg <= 0 || minutes <= 0) return 0;
  return dartRound(activity.met * weightKg * minutes / 60);
}

export interface ExerciseSession {
  activity: ExerciseActivity;
  minutes: number;
  calories: number;
}

export function moderateEquivalent(session: ExerciseSession): number {
  switch (session.activity.intensity) {
    case "berat":
      return session.minutes * 2;
    case "sedang":
      return session.minutes;
    case "ringan":
      return 0;
  }
}

export interface ExerciseDay {
  dayName: string;
  sessions: ExerciseSession[];
}

export interface WeeklyExercisePlan {
  days: ExerciseDay[];
  targetModerateMinutes: number;
  notes: string[];
  moderateMinutes: number;
  strengthDays: number;
  totalCalories: number;
  meetsWho: boolean;
}

export const WHO_MINIMUM_MINUTES = 150;
export const WHO_EXTRA_MINUTES = 300;
export const WEEKLY_PROGRESSION = 0.10;
export const DAY_NAMES = ["Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu", "Minggu"];

const BASE_MINUTES: Record<string, number> = {
  sedentary: 150,
  lightly_active: 150,
  moderately_active: 200,
  very_active: 250,
  extra_active: 300,
};

export function targetMinutes(activityLevel: string, goalType: string, consistentWeeks = 0): number {
  let base = BASE_MINUTES[activityLevel] ?? 150;
  if (goalType === "weight_loss") base += 30;
  const progressed = base * Math.pow(1 + WEEKLY_PROGRESSION, Math.max(0, consistentWeeks));
  return Math.min(WHO_EXTRA_MINUTES, dartRound(progressed / 5) * 5);
}

export interface WeeklyPlanInput {
  weightKg: number;
  activityLevel: string;
  goalType: string;
  minutesPerDay?: number | null;
  equipment?: Set<string>;
  consistentWeeks?: number;
  healthConditions?: string[];
}

export function weeklyPlan(input: WeeklyPlanInput): WeeklyExercisePlan {
  const { weightKg, activityLevel, goalType } = input;
  const equipment = input.equipment ?? new Set<string>();
  const consistentWeeks = input.consistentWeeks ?? 0;
  const healthConditions = input.healthConditions ?? [];
  const notes: string[] = [];
  const target = targetMinutes(activityLevel, goalType, consistentWeeks);
  const available = input.minutesPerDay ?? 60;
  const strengthCount = goalType === "weight_gain" ? 3 : 2;

  const has = (act: ExerciseActivity) => act.equipment == null || equipment.has(act.equipment);
  const moderate = EXERCISE_ACTIVITIES.filter((x) => x.kind === "kardio" && x.intensity === "sedang" && has(x));
  const vigorous = EXERCISE_ACTIVITIES.filter((x) => x.kind === "kardio" && x.intensity === "berat" && has(x));
  const byId = (id: string) => EXERCISE_ACTIVITIES.find((x) => x.id === id)!;
  const strength = equipment.has("dumbbell") ? byId("angkat_beban") : byId("latihan_beban_tubuh");
  const stretch = byId("yoga");

  const strengthDays = strengthCount === 3 ? [0, 2, 4] : [0, 3];
  const cardioDays = [0, 1, 2, 3, 4, 5];
  const strengthMinutes = Math.min(available, 20);

  const roomOn = (day: number) => Math.max(0, available - (strengthDays.includes(day) ? strengthMinutes : 0));
  const openDays = cardioDays.filter((d) => roomOn(d) >= 10);
  let remaining = target;
  const sessionsByDay: ExerciseSession[][] = Array.from({ length: 7 }, () => []);
  let index = 0;
  const session = (activity: ExerciseActivity, minutes: number): ExerciseSession => ({
    activity,
    minutes,
    calories: burnedCalories(activity, weightKg, minutes),
  });
  for (let i = 0; i < openDays.length && remaining > 0; i++) {
    const day = openDays[i];
    const room = roomOn(day);
    const need = Math.ceil(remaining / (openDays.length - i) / 5) * 5;
    let s: ExerciseSession;
    if (need <= room) {
      s = session(moderate[index++ % moderate.length], need);
    } else if (vigorous.length) {
      const activity = vigorous[index++ % vigorous.length];
      s = session(activity, Math.min(room, Math.ceil(need / 2 / 5) * 5));
    } else {
      s = session(moderate[index++ % moderate.length], room);
    }
    sessionsByDay[day].push(s);
    remaining -= moderateEquivalent(s);
  }
  for (const day of strengthDays) sessionsByDay[day].push(session(strength, strengthMinutes));
  sessionsByDay[6].push(session(stretch, Math.min(available, 15)));

  const days = DAY_NAMES.map((dayName, i) => ({ dayName, sessions: sessionsByDay[i] }));
  const all = days.flatMap((d) => d.sessions);
  const moderateMinutes = all
    .filter((s) => s.activity.kind === "kardio")
    .reduce((sum, s) => sum + moderateEquivalent(s), 0);
  const strengthDayCount = days.filter((d) => d.sessions.some((s) => s.activity.kind === "kekuatan")).length;
  const meetsWho = moderateMinutes >= WHO_MINIMUM_MINUTES && strengthDayCount >= 2;

  if (!meetsWho) {
    notes.push(
      "Waktu yang tersedia belum cukup untuk 150 menit aktivitas sedang per minggu. " +
        "Tambah sedikit demi sedikit, misalnya 5 menit per hari.",
    );
  }
  if (consistentWeeks > 0 && target < WHO_EXTRA_MINUTES) {
    notes.push(`Kamu konsisten ${consistentWeeks} minggu, durasi dinaikkan sekitar 10% per minggu.`);
  }
  if (healthConditions.length) {
    notes.push("Karena ada kondisi kesehatan, konsultasikan jenis dan intensitas olahraga ke dokter.");
  }
  return {
    days,
    targetModerateMinutes: target,
    notes,
    moderateMinutes,
    strengthDays: strengthDayCount,
    totalCalories: all.reduce((sum, s) => sum + s.calories, 0),
    meetsWho,
  };
}
