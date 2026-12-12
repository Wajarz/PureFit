// Utilitas angka yang meniru perilaku Dart, supaya hasil mesin hitung
// identik dengan versi aplikasi (lib/features/ai_coach/engine/).

/** `double.round()` Dart: pembulatan setengah menjauhi nol. */
export function dartRound(value: number): number {
  return value < 0 ? -Math.round(-value) : Math.round(value);
}

/** `double.toString()` Dart untuk porsi: 1 -> "1.0", 1.5 -> "1.5". */
export function dartDoubleString(value: number): string {
  return Number.isInteger(value) ? value.toFixed(1) : String(value);
}

/** `String.compareTo` Dart (perbandingan unit kode UTF-16). */
export function compareStrings(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

export function compareNumbers(a: number, b: number): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

export function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}
