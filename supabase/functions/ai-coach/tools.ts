// Tool mesin hitung untuk AI Coach (Tahap 3 panduan hemat biaya).
//
// LLM tidak lagi mengarang angka: ia memanggil tool ini, server menjalankan
// mesin hitung (port dari aplikasi), lalu LLM menjelaskan hasilnya. Semua
// masukan dari LLM divalidasi dan dibatasi di sini.

import {
  addAllergy,
  burnedCalories,
  calculateNeeds,
  componentLabel,
  dayCalories,
  dayPrice,
  dayTotals,
  dietFilterFromProfile,
  EQUIPMENT,
  EXERCISE_ACTIVITIES,
  findActivity,
  type FoodItem,
  foodLookupJson,
  lookupNutrition,
  normalizeFoodName,
  macrosFor,
  MEAL_LABELS,
  MEAL_TIMES,
  type MealOption,
  MealPlanGenerator,
  type MealTime,
  nutritionFor,
  optionCalories,
  optionPrice,
  optionProtein,
  type RandomSource,
  recommendMenu,
  weeklyPlan,
} from "../_shared/engine/mod.ts";
import type { LlmTool, LlmToolCall, LlmToolResult } from "../_shared/llm/index.ts";
import { clean, type CoachData, type StoredPlanDay } from "./context.ts";

const ACTIVITY_LEVELS = ["sedentary", "lightly_active", "moderately_active", "very_active", "extra_active"];
const GOALS = ["weight_loss", "maintain", "weight_gain"];

/** Definisi tool netral (diterjemahkan adapter ke format tiap provider). */
export const COACH_TOOLS: LlmTool[] = [
  {
    name: "hitung_kebutuhan",
    description:
      "Hitung BMR, TDEE, target kalori harian, dan target makro pengguna dengan rumus Mifflin-St Jeor. " +
      "Tanpa masukan memakai profil pengguna; isi masukan hanya untuk skenario 'bagaimana jika' " +
      "(misalnya berat atau target berbeda).",
    inputSchema: {
      type: "object",
      properties: {
        berat_kg: { type: "number", description: "Berat badan (kg), jika berbeda dari profil." },
        target_berat_kg: { type: "number", description: "Target berat (kg)." },
        target_minggu: { type: "integer", description: "Target waktu (minggu)." },
        level_aktivitas: { type: "string", enum: ACTIVITY_LEVELS },
        tujuan: { type: "string", enum: GOALS },
      },
    },
  },
  {
    name: "buat_meal_plan",
    description:
      "Susun meal plan 1-7 hari dari database makanan Indonesia PureFit, sesuai target kalori, alergi, " +
      "preferensi, dan kondisi kesehatan di profil pengguna. Hasilnya sudah dicek: dalam ±10% target dan " +
      "bebas alergen. Tampilkan menu persis seperti hasil tool.",
    inputSchema: {
      type: "object",
      properties: {
        hari: { type: "integer", description: "Jumlah hari, 1-7. Bawaan 1." },
        target_kalori: {
          type: "integer",
          description: "Target kkal per hari jika pengguna menyebutkannya. Bawaan: target harian pengguna.",
        },
        tanpa: {
          type: "array",
          items: { type: "string" },
          description: "Makanan atau alergen tambahan yang dihindari, misalnya [\"seafood\", \"udang\", \"kacang\"].",
        },
        vegetarian: { type: "boolean" },
        vegan: { type: "boolean" },
        tinggi_protein: { type: "boolean" },
        budget_harian_rp: { type: "integer", description: "Budget makan per hari (Rp)." },
      },
    },
  },
  {
    name: "cari_gizi",
    description:
      "Cari kalori dan makro satu makanan dari database PureFit (TKPI). Panggil sekali per makanan. " +
      "Tanpa gram dipakai porsi standar.",
    inputSchema: {
      type: "object",
      properties: {
        nama: { type: "string", description: "Nama makanan, misalnya \"nasi putih\" atau \"tempe goreng\"." },
        gram: { type: "number", description: "Jumlah dalam gram atau ml." },
      },
      required: ["nama"],
    },
  },
  {
    name: "rekomendasi_menu",
    description:
      "Beri 3-5 pilihan menu yang muat di sisa kalori pengguna hari ini, diurutkan dari yang paling " +
      "membantu target protein, tanpa mengulang makanan yang sudah dimakan hari ini.",
    inputSchema: {
      type: "object",
      properties: {
        waktu_makan: {
          type: "string",
          enum: MEAL_TIMES,
          description: "Bawaan: sesuai jam pengguna sekarang.",
        },
      },
    },
  },
  {
    name: "saran_olahraga",
    description:
      "Susun jadwal olahraga mingguan sesuai panduan WHO (150 menit aktivitas sedang + latihan kekuatan " +
      "2×), lengkap dengan kalori terbakar berdasarkan berat pengguna.",
    inputSchema: {
      type: "object",
      properties: {
        menit_per_hari: { type: "integer", description: "Waktu yang tersedia per hari (menit). Bawaan 60." },
        alat: { type: "array", items: { type: "string", enum: [...EQUIPMENT] }, description: "Alat yang dimiliki." },
        minggu_konsisten: {
          type: "integer",
          description: "Sudah berapa minggu rutin berolahraga (untuk progresi ±10% per minggu).",
        },
      },
    },
  },
  {
    name: "hitung_kalori_terbakar",
    description: "Hitung kalori terbakar suatu aktivitas: MET × berat badan (kg) × durasi (jam).",
    inputSchema: {
      type: "object",
      properties: {
        aktivitas: { type: "string", description: "Misalnya \"jalan cepat\", \"lari\", \"bersepeda\", \"yoga\"." },
        menit: { type: "integer", description: "Durasi (menit)." },
        berat_kg: { type: "number", description: "Bawaan: berat pengguna." },
      },
      required: ["aktivitas", "menit"],
    },
  },
];

export interface ToolContext {
  data: CoachData;
  random: RandomSource;
  /** Simpan meal plan sebagai rencana aktif (opsional). */
  savePlan?: (plan: { days: number; targetCalories: number; plan: { hari: StoredPlanDay[] } }) => Promise<void>;
  /** Cari makanan di tabel food_items (termasuk makanan custom pengguna). */
  searchFoods?: (name: string) => Promise<FoodItem[]>;
}

class ToolInputError extends Error {}

type Input = Record<string, unknown>;

function num(input: Input, key: string, min: number, max: number): number | null {
  const value = input[key];
  if (value == null || value === "") return null;
  const n = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(n)) throw new ToolInputError(`${key} harus berupa angka.`);
  return Math.min(max, Math.max(min, n));
}

function int(input: Input, key: string, min: number, max: number): number | null {
  const n = num(input, key, min, max);
  return n == null ? null : Math.round(n);
}

function str(input: Input, key: string, max = 80): string {
  const value = input[key];
  return typeof value === "string" ? clean(value, max) : "";
}

function bool(input: Input, key: string): boolean {
  return input[key] === true || input[key] === "true";
}

function strList(input: Input, key: string, maxItems = 10): string[] {
  const value = input[key];
  if (!Array.isArray(value)) return [];
  return value.filter((v): v is string => typeof v === "string").map((v) => clean(v, 40)).filter(Boolean)
    .slice(0, maxItems);
}

function oneDecimal(value: number): number {
  return Math.round(value * 10) / 10;
}

function optionJson(option: MealOption) {
  return {
    waktu: MEAL_LABELS[option.mealTime],
    menu: option.components.map(componentLabel).join(" + "),
    kkal: optionCalories(option),
    protein_g: oneDecimal(optionProtein(option)),
    perkiraan_harga_rp: optionPrice(option),
  };
}

function hitungKebutuhan(input: Input, ctx: ToolContext) {
  const profile = ctx.data.profile;
  const weightKg = num(input, "berat_kg", 30, 300) ?? profile?.weightKg ?? null;
  if (!profile?.heightCm || !profile.age || !profile.gender || !weightKg) {
    throw new ToolInputError(
      "Profil belum lengkap (jenis kelamin, usia, tinggi, berat). Minta pengguna melengkapi profil di aplikasi.",
    );
  }
  const level = str(input, "level_aktivitas");
  const goal = str(input, "tujuan");
  const needs = calculateNeeds({
    weightKg,
    heightCm: profile.heightCm,
    age: profile.age,
    gender: profile.gender,
    activityLevel: ACTIVITY_LEVELS.includes(level) ? level : profile.activityLevel ?? "sedentary",
    goalType: GOALS.includes(goal) ? goal : profile.goalType ?? "maintain",
    targetWeightKg: num(input, "target_berat_kg", 30, 300) ?? profile.targetWeightKg,
    targetWeeks: int(input, "target_minggu", 1, 104) ?? profile.targetWeeks,
  });
  return {
    bmr_kkal: Math.round(needs.bmr),
    tdee_kkal: Math.round(needs.tdee),
    penyesuaian_harian_kkal: needs.adjustment,
    target_kalori_kkal: needs.targetCalories,
    batas_minimum_kkal: needs.minimumCalories,
    dinaikkan_ke_batas_minimum: needs.clampedToMinimum,
    makro_g: { protein: needs.proteinG, karbohidrat: needs.carbsG, lemak: needs.fatG },
    rumus: "BMR Mifflin-St Jeor × faktor aktivitas = TDEE; defisit/surplus 300-500 kkal; makro 30/40/30",
  };
}

async function buatMealPlan(input: Input, ctx: ToolContext) {
  const { data } = ctx;
  const days = int(input, "hari", 1, 7) ?? 1;
  const minimum = data.minimumCalories;
  const requested = int(input, "target_kalori", 500, 5000);
  const notes: string[] = [];
  let target = requested ?? data.needs?.targetCalories ?? null;
  if (target == null) {
    throw new ToolInputError(
      "Target kalori belum diketahui karena profil belum lengkap. Tanyakan target kalori ke pengguna.",
    );
  }
  if (target < minimum) {
    notes.push(
      `Target ${target} kkal di bawah batas aman ${minimum} kkal tanpa pengawasan medis, jadi dinaikkan ke ${minimum} kkal.`,
    );
    target = minimum;
  }

  const profile = data.profile;
  const filter = dietFilterFromProfile(
    {
      allergies: profile?.allergies ?? [],
      dietPreferences: profile?.dietPreferences ?? [],
      healthConditions: profile?.healthConditions ?? [],
    },
    int(input, "budget_harian_rp", 10_000, 1_000_000),
  );
  for (const word of strList(input, "tanpa")) addAllergy(word, filter.allergens, filter.blockedWords);
  if (bool(input, "vegan")) filter.vegan = filter.vegetarian = true;
  if (bool(input, "vegetarian")) filter.vegetarian = true;
  if (bool(input, "tinggi_protein")) filter.highProtein = true;

  const plan = new MealPlanGenerator(ctx.random).generate({
    targetCalories: target,
    targetProteinG: macrosFor(target).protein,
    filter,
    minimumCalories: minimum,
    days,
  });

  const hari: (StoredPlanDay & Record<string, unknown>)[] = plan.days.map((day) => {
    const totals = dayTotals(day);
    return {
      hari: day.dayIndex + 1,
      total_kkal: dayCalories(day),
      protein_g: Math.round(totals.protein),
      karbohidrat_g: Math.round(totals.carbs),
      lemak_g: Math.round(totals.fat),
      perkiraan_harga_rp: dayPrice(day),
      menu: day.meals.map(optionJson),
    };
  });

  if (plan.issues.length === 0 && hari.length && ctx.savePlan) {
    try {
      await ctx.savePlan({ days: hari.length, targetCalories: target, plan: { hari } });
    } catch (error) {
      console.error("save meal plan failed", error);
    }
  }

  const avoided = [...filter.allergens, ...filter.blockedWords];
  return {
    target_kalori_kkal: target,
    toleransi: "±10%",
    dihindari: avoided.length ? avoided : "-",
    hari,
    catatan: [...notes, ...plan.notes],
    masalah: plan.issues,
    ...(plan.issues.length
      ? { petunjuk: "Ada masalah pada rencana ini; sampaikan apa adanya dan jangan mengarang menu pengganti." }
      : {}),
  };
}

async function cariGizi(input: Input, ctx: ToolContext) {
  const name = str(input, "nama");
  if (!name) throw new ToolInputError("nama makanan wajib diisi.");
  const grams = num(input, "gram", 1, 3000);
  const query = normalizeFoodName(name);
  const isExact = (food: FoodItem) =>
    normalizeFoodName(food.name) === query || food.aliases.some((a) => normalizeFoodName(a) === query);

  // Urutan: nama persis di katalog, nama persis di server (termasuk makanan
  // custom pengguna), lalu kecocokan terdekat di katalog.
  const lookup = lookupNutrition(name, grams);
  if (lookup && isExact(lookup.food)) return { ditemukan: true, ...foodLookupJson(lookup) };

  const rows = ctx.searchFoods ? await ctx.searchFoods(name) : [];
  const food = rows.find(isExact) ?? (lookup ? undefined : rows[0]);
  if (!food && lookup) {
    return {
      ditemukan: true,
      ...foodLookupJson(lookup),
      catatan: `Kecocokan terdekat di database: ${lookup.food.name}. Sebutkan nama ini ke pengguna.`,
    };
  }
  if (food) {
    const amount = grams ?? food.servingSize;
    const n = nutritionFor(food, amount);
    return {
      ditemukan: true,
      nama: food.name,
      jumlah: `${Math.round(amount)} ${food.unit}`,
      kalori_kkal: Math.round(n.calories),
      protein_g: oneDecimal(n.protein),
      karbohidrat_g: oneDecimal(n.carbs),
      lemak_g: oneDecimal(n.fat),
      sumber: "Database makanan PureFit di server",
    };
  }
  return {
    ditemukan: false,
    nama: name,
    petunjuk: "Makanan ini belum ada di database. Jangan menebak angkanya; sampaikan bahwa datanya belum tersedia " +
      "dan sarankan mencatatnya sebagai makanan custom atau memakai label gizi kemasan.",
  };
}

function rekomendasiMenu(input: Input, ctx: ToolContext) {
  const { data } = ctx;
  if (data.remainingCalories == null || data.remainingProtein == null) {
    throw new ToolInputError("Sisa kalori belum bisa dihitung karena profil belum lengkap.");
  }
  const profile = data.profile;
  const filter = dietFilterFromProfile({
    allergies: profile?.allergies ?? [],
    dietPreferences: profile?.dietPreferences ?? [],
    healthConditions: profile?.healthConditions ?? [],
  });
  const time = str(input, "waktu_makan") as MealTime;
  const result = recommendMenu({
    remainingCalories: data.remainingCalories,
    remainingProtein: data.remainingProtein,
    hour: data.localHour,
    filter,
    eatenToday: data.today.items.map((item) => item.name),
    mealTime: MEAL_TIMES.includes(time) ? time : undefined,
  });
  return {
    waktu_makan: MEAL_LABELS[result.mealTime],
    sisa_kalori_kkal: result.remainingCalories,
    sisa_protein_g: Math.max(0, Math.round(result.remainingProtein)),
    pilihan: result.options.map(optionJson),
    catatan: result.note ?? "-",
  };
}

function saranOlahraga(input: Input, ctx: ToolContext) {
  const profile = ctx.data.profile;
  const notes: string[] = [];
  let weightKg = profile?.weightKg ?? null;
  if (!weightKg) {
    weightKg = 60;
    notes.push("Berat badan belum diisi; kalori terbakar dihitung dengan berat 60 kg.");
  }
  const equipment = new Set(strList(input, "alat").filter((a) => (EQUIPMENT as readonly string[]).includes(a)));
  const plan = weeklyPlan({
    weightKg,
    activityLevel: profile?.activityLevel ?? "sedentary",
    goalType: profile?.goalType ?? "maintain",
    minutesPerDay: int(input, "menit_per_hari", 10, 180),
    equipment,
    consistentWeeks: int(input, "minggu_konsisten", 0, 52) ?? 0,
    healthConditions: profile?.healthConditions ?? [],
  });
  return {
    berat_dipakai_kg: weightKg,
    target_menit_setara_sedang: plan.targetModerateMinutes,
    menit_setara_sedang: plan.moderateMinutes,
    hari_latihan_kekuatan: plan.strengthDays,
    memenuhi_who: plan.meetsWho,
    total_kkal_seminggu: plan.totalCalories,
    jadwal: plan.days.map((day) => ({
      hari: day.dayName,
      sesi: day.sessions.length
        ? day.sessions.map((s) => ({ aktivitas: s.activity.name, menit: s.minutes, kkal: s.calories }))
        : "istirahat",
    })),
    catatan: [...notes, ...plan.notes],
  };
}

function hitungKaloriTerbakar(input: Input, ctx: ToolContext) {
  const name = str(input, "aktivitas");
  const minutes = int(input, "menit", 1, 600);
  if (!name || minutes == null) throw new ToolInputError("aktivitas dan menit wajib diisi.");
  const activity = findActivity(name);
  if (!activity) {
    throw new ToolInputError(
      `Aktivitas "${name}" belum ada di tabel MET. Pilihan: ${EXERCISE_ACTIVITIES.map((a) => a.name).join(", ")}.`,
    );
  }
  const weightKg = num(input, "berat_kg", 30, 300) ?? ctx.data.profile?.weightKg ?? null;
  if (!weightKg) {
    throw new ToolInputError("Berat badan belum diketahui; tanyakan berat badan pengguna atau minta melengkapi profil.");
  }
  return {
    aktivitas: activity.name,
    met: activity.met,
    menit: minutes,
    berat_kg: weightKg,
    kalori_terbakar_kkal: burnedCalories(activity, weightKg, minutes),
    rumus: "MET × berat (kg) × durasi (jam)",
  };
}

const HANDLERS: Record<string, (input: Input, ctx: ToolContext) => unknown | Promise<unknown>> = {
  hitung_kebutuhan: hitungKebutuhan,
  buat_meal_plan: buatMealPlan,
  cari_gizi: cariGizi,
  rekomendasi_menu: rekomendasiMenu,
  saran_olahraga: saranOlahraga,
  hitung_kalori_terbakar: hitungKaloriTerbakar,
};

/** Jalankan satu pemanggilan tool. Galat masukan dikembalikan sebagai tool_result is_error. */
export async function executeTool(call: LlmToolCall, ctx: ToolContext): Promise<LlmToolResult> {
  const handler = HANDLERS[call.name];
  if (!handler) {
    return { callId: call.id, name: call.name, content: `Tool "${call.name}" tidak dikenal.`, isError: true };
  }
  try {
    const output = await handler(call.input ?? {}, ctx);
    return { callId: call.id, name: call.name, content: JSON.stringify(output) };
  } catch (error) {
    if (error instanceof ToolInputError) {
      return { callId: call.id, name: call.name, content: error.message, isError: true };
    }
    console.error(`tool ${call.name} failed`, error);
    return {
      callId: call.id,
      name: call.name,
      content: "Mesin hitung gagal memproses permintaan ini. Jangan menebak angka; minta maaf dan sarankan mencoba lagi.",
      isError: true,
    };
  }
}

