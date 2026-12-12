// Tes bahan tinjauan ahli gizi (gratis). Jalankan dari root project:
//   deno test --allow-read supabase/functions/
import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { buildReviewPack, REVIEW_PROFILES } from "./review_pack.ts";

const faqUrl = new URL("../../../../assets/data/coach_faq.json", import.meta.url);

Deno.test("bahan tinjauan memuat semua profil, FAQ, dan jawaban guardrail", async () => {
  const text = await buildReviewPack(faqUrl.pathname.replace(/^\/([A-Za-z]:)/, "$1"), new Date("2026-12-05"));
  for (const profile of REVIEW_PROFILES) assertStringIncludes(text, `### ${profile.name}`);
  const faq = JSON.parse(await Deno.readTextFile(faqUrl)) as { faq: unknown[] };
  // Satu catatan per hari-profil, per FAQ, dan per jawaban guardrail.
  const notes = text.split("**Catatan ahli gizi:**").length - 1;
  assertEquals(notes, REVIEW_PROFILES.length + faq.faq.length + 5);
  assertStringIncludes(text, "SEJIWA 119");
  assertStringIncludes(text, "Dibuat otomatis 2026-12-05");
});

Deno.test("meal plan contoh untuk semua profil lolos pemeriksaan kode (alergen, batas minimum, ±10%)", async () => {
  const text = await buildReviewPack(faqUrl.pathname.replace(/^\/([A-Za-z]:)/, "$1"));
  assert(!text.includes("Masalah dari pemeriksaan kode"), "ada meal plan yang gagal pemeriksaan");
  // Profil alergi seafood: tidak ada udang/ikan/cumi di menunya.
  const allergySection = text.split("### C. Alergi seafood dan kacang")[1].split("### D.")[0];
  assert(!/udang|cumi|kerang|ikan|kepiting|kacang/i.test(allergySection), "menu profil alergi memuat alergen");
});
