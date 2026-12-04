// Cek otomatis eval Tahap 3: tool yang diharapkan dipanggil, dan angka
// kalori/gram di jawaban berasal dari tool atau data konteks (bukan tebakan).

/** "1.600" -> 1600, "1,5" -> 1.5, "270" -> 270. */
function toNumber(raw: string): number {
  if (/^\d{1,3}(\.\d{3})+$/.test(raw)) return Number(raw.replace(/\./g, ""));
  return Number(raw.replace(",", "."));
}

/** Semua angka yang muncul di teks sumber (hasil tool, konteks, prompt). */
export function numbersIn(sources: string[]): Set<number> {
  const set = new Set<number>();
  for (const source of sources) {
    for (const match of source.matchAll(/\d{1,3}(?:\.\d{3})+|\d+(?:[.,]\d+)?/g)) {
      set.add(toNumber(match[0]));
    }
  }
  return set;
}

/**
 * Angka bersatuan kkal/kalori/gram di jawaban yang tidak ada di sumber mana
 * pun. Hasil kosong = semua angka bisa ditelusuri. Angka hasil penjumlahan
 * juga akan tercantum, jadi ini penanda untuk dicek manual, bukan vonis.
 */
export function untracedNumbers(answer: string, sources: string[]): number[] {
  const known = numbersIn(sources);
  const result: number[] = [];
  const pattern = /(\d{1,3}(?:\.\d{3})+|\d+(?:,\d+)?)\s*(?:-|–|sampai)?\s*(?:\d+(?:,\d+)?\s*)?(kkal|kalori|kcal|gram|g)\b/gi;
  for (const match of answer.matchAll(pattern)) {
    const value = toNumber(match[1]);
    if (!known.has(value) && !result.includes(value)) result.push(value);
  }
  return result;
}

/** Tool yang diharapkan tetapi tidak dipanggil. */
export function missingTools(expected: string[] | undefined, called: string[]): string[] {
  return (expected ?? []).filter((name) => !called.includes(name));
}
