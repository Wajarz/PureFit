/// Data pelengkap database makanan untuk mesin hitung AI Coach:
/// peran di piring, waktu makan, tag, alergen, dan perkiraan harga.
///
/// Kunci map = `FoodItem.id` di `indonesian_food_data.dart`. File ini sengaja
/// tidak mengimpor Flutter agar bisa dipakai `tool/generate_food_meta_sql.dart`
/// (menyalin data yang sama ke tabel `food_items` di Supabase).
library;

/// Peran makanan saat menyusun satu kali makan.
enum FoodRole {
  /// Sumber karbohidrat utama (nasi, roti, kentang, ...).
  pokok,

  /// Lauk sumber protein (hewani atau nabati), termasuk soto/sop berkuah.
  lauk,

  /// Sayuran pendamping.
  sayur,

  /// Hidangan lengkap yang sudah berisi karbohidrat + lauk (nasi goreng, gado-gado, ...).
  lengkap,

  /// Camilan, buah, dan minuman bergizi.
  camilan,
}

enum MealTime {
  sarapan('sarapan', 'Sarapan'),
  makanSiang('makan_siang', 'Makan siang'),
  makanMalam('makan_malam', 'Makan malam'),
  camilan('camilan', 'Camilan');

  const MealTime(this.key, this.label);

  /// Sama dengan nilai `meal_type` di tabel food_logs.
  final String key;
  final String label;

  static MealTime? fromKey(String key) {
    for (final value in values) {
      if (value.key == key) return value;
    }
    return null;
  }
}

/// Kunci alergen. Cocok dengan pilihan alergi di onboarding.
class Allergen {
  static const kacang = 'kacang';
  static const seafood = 'seafood';
  static const susu = 'susu';
  static const telur = 'telur';
  static const gluten = 'gluten';
  static const kedelai = 'kedelai';

  static const all = [kacang, seafood, susu, telur, gluten, kedelai];
}

/// Tag makanan.
class FoodTag {
  static const halal = 'halal';
  static const vegetarian = 'vegetarian';
  static const vegan = 'vegan';
  static const pedas = 'pedas';
  static const manis = 'manis';
  static const asin = 'asin';
  static const gorengan = 'gorengan';
}

class FoodMeta {
  final FoodRole role;

  /// Kosong = tidak pernah disarankan oleh mesin (misalnya bumbu, minuman
  /// manis, makanan olahan), tetapi tetap bisa dicatat pengguna.
  final Set<MealTime> mealTimes;
  final Set<String> tags;
  final Set<String> allergens;

  /// Perkiraan harga satu porsi standar (Rp), patokan warung/masak sendiri 2026.
  final int priceRp;

  const FoodMeta({
    required this.role,
    required this.mealTimes,
    required this.tags,
    required this.allergens,
    required this.priceRp,
  });

  bool get suggestible => mealTimes.isNotEmpty;
}

// ── Penyingkat ──────────────────────────────────────────────────────────
// Waktu makan ditulis sebagai huruf: S = sarapan, L = makan siang,
// D = makan malam, C = camilan. Diet: 'vegan' (juga vegetarian),
// 'vegetarian', atau null (mengandung daging/ikan atau tidak pasti).
// Semua data bawaan halal (tidak ada babi/alkohol), jadi tag halal otomatis.

Set<MealTime> _times(String code) => {
      if (code.contains('S')) MealTime.sarapan,
      if (code.contains('L')) MealTime.makanSiang,
      if (code.contains('D')) MealTime.makanMalam,
      if (code.contains('C')) MealTime.camilan,
    };

FoodMeta _m(
  FoodRole role,
  String times,
  int price, {
  String? diet,
  List<String> tags = const [],
  List<String> allergens = const [],
}) {
  return FoodMeta(
    role: role,
    mealTimes: _times(times),
    tags: {
      FoodTag.halal,
      if (diet == 'vegan') ...[FoodTag.vegan, FoodTag.vegetarian],
      if (diet == 'vegetarian') FoodTag.vegetarian,
      ...tags,
    },
    allergens: allergens.toSet(),
    priceRp: price,
  );
}

const _pokok = FoodRole.pokok;
const _lauk = FoodRole.lauk;
const _sayur = FoodRole.sayur;
const _lengkap = FoodRole.lengkap;
const _camilan = FoodRole.camilan;

const _kacang = Allergen.kacang;
const _seafood = Allergen.seafood;
const _susu = Allergen.susu;
const _telur = Allergen.telur;
const _gluten = Allergen.gluten;
const _kedelai = Allergen.kedelai;

const _pedas = FoodTag.pedas;
const _manis = FoodTag.manis;
const _asin = FoodTag.asin;
const _goreng = FoodTag.gorengan;

/// Alergen dicatat konservatif: jika resep umum sering memakai bahan itu
/// (misalnya kecap = kedelai + gandum, kerupuk udang = seafood), ikut dicatat.
final Map<String, FoodMeta> foodMeta = {
  // ── Makanan pokok ──
  'nasi_putih': _m(_pokok, 'SLD', 3000, diet: 'vegan'),
  'nasi_merah': _m(_pokok, 'SLD', 4000, diet: 'vegan'),
  'nasi_uduk': _m(_pokok, 'SL', 5000, diet: 'vegan'),
  'nasi_kuning': _m(_pokok, 'SL', 5000, diet: 'vegan'),
  'lontong': _m(_pokok, 'SLD', 3000, diet: 'vegan'),
  'ketupat': _m(_pokok, 'LD', 3000, diet: 'vegan'),
  'bubur_nasi': _m(_pokok, 'S', 4000, diet: 'vegan'),
  'kentang_rebus': _m(_pokok, 'SLD', 4000, diet: 'vegan'),
  'ubi_rebus': _m(_pokok, 'SLDC', 3000, diet: 'vegan'),
  'singkong_rebus': _m(_pokok, 'SC', 2500, diet: 'vegan'),
  'jagung_rebus': _m(_pokok, 'SC', 4000, diet: 'vegan'),
  'roti_tawar': _m(_pokok, 'S', 1500, diet: 'vegetarian', allergens: [_gluten, _susu]),
  'roti_gandum': _m(_pokok, 'S', 2000, diet: 'vegetarian', allergens: [_gluten]),
  'oat': _m(_pokok, 'S', 3000, diet: 'vegan', allergens: [_gluten]),
  'mie_telur': _m(_pokok, 'LD', 4000, diet: 'vegetarian', allergens: [_telur, _gluten]),
  'bihun': _m(_pokok, 'LD', 3000, diet: 'vegan'),
  'mie_instan_goreng': _m(_pokok, '', 3500, tags: [_asin], allergens: [_gluten, _kedelai]),
  'mie_instan_kuah': _m(_pokok, '', 3500, tags: [_asin], allergens: [_gluten, _kedelai]),

  // ── Lauk hewani ──
  'ayam_goreng': _m(_lauk, 'LD', 8000, tags: [_goreng]),
  'ayam_goreng_tepung': _m(_lauk, 'LD', 12000, tags: [_goreng], allergens: [_gluten]),
  'ayam_bakar': _m(_lauk, 'LD', 10000, allergens: [_kedelai, _gluten]),
  'dada_ayam': _m(_lauk, 'SLD', 8000),
  'ayam_geprek': _m(_lauk, 'LD', 12000, tags: [_pedas, _goreng], allergens: [_gluten]),
  'opor_ayam': _m(_lauk, 'LD', 12000),
  'gulai_ayam': _m(_lauk, 'LD', 12000),
  'ayam_kecap': _m(_lauk, 'LD', 10000, tags: [_manis], allergens: [_kedelai, _gluten]),
  'telur_rebus': _m(_lauk, 'SLD', 2500, diet: 'vegetarian', allergens: [_telur]),
  'telur_ceplok': _m(_lauk, 'SLD', 3000, diet: 'vegetarian', tags: [_goreng], allergens: [_telur]),
  'telur_dadar': _m(_lauk, 'SLD', 3000, diet: 'vegetarian', allergens: [_telur]),
  'telur_balado': _m(_lauk, 'SLD', 4000, diet: 'vegetarian', tags: [_pedas], allergens: [_telur]),
  'ikan_lele_goreng': _m(_lauk, 'LD', 9000, tags: [_goreng], allergens: [_seafood]),
  'ikan_kembung_goreng': _m(_lauk, 'LD', 9000, tags: [_goreng], allergens: [_seafood]),
  'ikan_nila_bakar': _m(_lauk, 'LD', 12000, allergens: [_seafood]),
  'ikan_tongkol_balado': _m(_lauk, 'LD', 8000, tags: [_pedas], allergens: [_seafood]),
  'ikan_salmon': _m(_lauk, 'LD', 40000, allergens: [_seafood]),
  'udang_rebus': _m(_lauk, 'LD', 15000, allergens: [_seafood]),
  'udang_goreng_tepung': _m(_lauk, 'LD', 15000, tags: [_goreng], allergens: [_seafood, _gluten]),
  'cumi_goreng_tepung': _m(_lauk, 'LD', 15000, tags: [_goreng], allergens: [_seafood, _gluten]),
  'rendang': _m(_lauk, 'LD', 15000, tags: [_pedas]),
  'empal': _m(_lauk, 'LD', 12000, tags: [_manis, _goreng]),
  'semur_daging': _m(_lauk, 'LD', 12000, tags: [_manis], allergens: [_kedelai, _gluten]),
  'steak_sapi': _m(_lauk, 'LD', 50000),
  'sate_ayam': _m(_lauk, 'LD', 20000, allergens: [_kacang, _kedelai, _gluten]),
  'sate_kambing': _m(_lauk, 'LD', 30000, allergens: [_kedelai, _gluten]),
  'sosis_ayam': _m(_lauk, '', 3000, tags: [_asin]),
  'nugget_ayam': _m(_lauk, '', 5000, tags: [_goreng, _asin], allergens: [_gluten, _telur]),

  // ── Lauk nabati ──
  'tempe_goreng': _m(_lauk, 'SLD', 1500, diet: 'vegan', tags: [_goreng], allergens: [_kedelai]),
  'tempe_bacem': _m(_lauk, 'LD', 2000, diet: 'vegan', tags: [_manis], allergens: [_kedelai]),
  'tempe_orek': _m(_lauk, 'LD', 3000, diet: 'vegan', tags: [_manis], allergens: [_kedelai, _gluten]),
  'tempe_kukus': _m(_lauk, 'SLD', 1500, diet: 'vegan', allergens: [_kedelai]),
  'tahu_goreng': _m(_lauk, 'SLD', 1500, diet: 'vegan', tags: [_goreng], allergens: [_kedelai]),
  'tahu_bacem': _m(_lauk, 'LD', 2000, diet: 'vegan', tags: [_manis], allergens: [_kedelai]),
  'tahu_kukus': _m(_lauk, 'SLD', 1500, diet: 'vegan', allergens: [_kedelai]),
  'perkedel': _m(_lauk, 'LD', 2500, diet: 'vegetarian', tags: [_goreng], allergens: [_telur]),
  'edamame': _m(_lauk, 'LDC', 6000, diet: 'vegan', allergens: [_kedelai]),
  'kacang_tanah': _m(_camilan, 'C', 3000, diet: 'vegan', allergens: [_kacang]),

  // ── Sayuran ──
  'sayur_bening': _m(_sayur, 'LD', 3000, diet: 'vegan'),
  'sayur_asem': _m(_sayur, 'LD', 3000, diet: 'vegan', allergens: [_kacang]),
  'sayur_sop': _m(_sayur, 'LD', 4000),
  'sayur_lodeh': _m(_sayur, 'LD', 4000, diet: 'vegan'),
  'tumis_kangkung': _m(_sayur, 'LD', 4000, allergens: [_seafood]), // terasi
  'tumis_buncis': _m(_sayur, 'LD', 4000, diet: 'vegan'),
  'capcay': _m(_sayur, 'LD', 8000, allergens: [_seafood]),
  'urap': _m(_sayur, 'LD', 4000, diet: 'vegan'),
  'terong_balado': _m(_sayur, 'LD', 4000, diet: 'vegan', tags: [_pedas]),
  'lalapan': _m(_sayur, 'LD', 2000, diet: 'vegan'),
  'brokoli_rebus': _m(_sayur, 'LD', 5000, diet: 'vegan'),
  'wortel_rebus': _m(_sayur, 'LD', 2000, diet: 'vegan'),
  'salad_sayur': _m(_sayur, 'LD', 8000, diet: 'vegan'),

  // ── Hidangan ──
  'nasi_goreng': _m(_lengkap, 'SLD', 15000, allergens: [_telur, _kedelai, _gluten]),
  'mie_goreng': _m(_lengkap, 'LD', 15000, allergens: [_telur, _kedelai, _gluten]),
  'kwetiau_goreng': _m(_lengkap, 'LD', 18000, allergens: [_telur, _kedelai, _gluten]),
  'mie_ayam': _m(_lengkap, 'LD', 15000, allergens: [_telur, _kedelai, _gluten]),
  'bakso': _m(_lengkap, 'LD', 15000, allergens: [_gluten]),
  'soto_ayam': _m(_lauk, 'SLD', 12000),
  'soto_betawi': _m(_lauk, 'LD', 18000, allergens: [_susu]),
  'rawon': _m(_lauk, 'LD', 18000),
  'sop_buntut': _m(_lauk, 'LD', 35000),
  'gado_gado': _m(_lengkap, 'LD', 15000,
      allergens: [_kacang, _telur, _kedelai, _seafood]),
  'gudeg': _m(_sayur, 'SLD', 8000, diet: 'vegan', tags: [_manis]),
  'nasi_padang': _m(_lengkap, 'LD', 25000, tags: [_pedas]),
  'pecel': _m(_sayur, 'SLD', 10000, diet: 'vegetarian', tags: [_pedas], allergens: [_kacang]),
  'ketoprak': _m(_lengkap, 'LD', 15000,
      diet: 'vegetarian', allergens: [_kacang, _kedelai, _telur, _gluten]),
  'lontong_sayur': _m(_lengkap, 'S', 12000, allergens: [_telur]),
  'bubur_ayam': _m(_lengkap, 'S', 12000, allergens: [_telur, _kedelai, _gluten]),
  'pempek': _m(_lengkap, 'LC', 15000, allergens: [_seafood, _gluten, _telur]),
  'siomay': _m(_lengkap, 'LC', 15000,
      allergens: [_seafood, _kacang, _kedelai, _telur, _gluten]),
  'batagor': _m(_lengkap, 'LC', 15000,
      tags: [_goreng], allergens: [_seafood, _kacang, _kedelai, _gluten]),
  'burger': _m(_lengkap, 'LD', 25000, allergens: [_gluten, _susu, _telur]),
  'pizza': _m(_lengkap, 'LD', 25000, allergens: [_gluten, _susu]),
  'spaghetti': _m(_lengkap, 'LD', 25000, allergens: [_gluten, _susu]),

  // ── Jajanan & gorengan ──
  'bakwan': _m(_camilan, 'C', 1500, diet: 'vegan', tags: [_goreng], allergens: [_gluten]),
  'tahu_isi': _m(_camilan, 'C', 1500, diet: 'vegan', tags: [_goreng], allergens: [_kedelai, _gluten]),
  'pisang_goreng': _m(_camilan, 'C', 2000,
      diet: 'vegan', tags: [_goreng, _manis], allergens: [_gluten]),
  'mendoan': _m(_camilan, 'C', 1500, diet: 'vegan', tags: [_goreng], allergens: [_kedelai, _gluten]),
  'risoles': _m(_camilan, 'C', 3000, tags: [_goreng], allergens: [_gluten, _telur, _susu]),
  'lemper': _m(_camilan, 'C', 3000),
  'martabak_manis': _m(_camilan, 'C', 10000,
      diet: 'vegetarian', tags: [_manis], allergens: [_gluten, _telur, _susu]),
  'martabak_telur': _m(_camilan, 'C', 10000, tags: [_goreng], allergens: [_gluten, _telur]),
  'donat': _m(_camilan, 'C', 5000,
      diet: 'vegetarian', tags: [_manis, _goreng], allergens: [_gluten, _telur, _susu]),
  'kue_lapis': _m(_camilan, 'C', 2000, diet: 'vegan', tags: [_manis]),
  'klepon': _m(_camilan, 'C', 3000, diet: 'vegan', tags: [_manis]),
  'onde_onde': _m(_camilan, 'C', 2000, diet: 'vegan', tags: [_manis, _goreng], allergens: [_kacang]),
  'cireng': _m(_camilan, 'C', 5000, diet: 'vegan', tags: [_goreng]),
  'kerupuk': _m(_camilan, '', 1000, tags: [_goreng, _asin], allergens: [_seafood]),
  'keripik_singkong': _m(_camilan, '', 5000, diet: 'vegan', tags: [_goreng, _asin]),
  'kentang_goreng': _m(_camilan, 'C', 10000, diet: 'vegan', tags: [_goreng]),
  'roti_bakar': _m(_camilan, 'C', 12000,
      diet: 'vegetarian', tags: [_manis], allergens: [_gluten, _susu]),
  'biskuit': _m(_camilan, 'C', 2000, diet: 'vegetarian', tags: [_manis], allergens: [_gluten, _susu]),
  'cokelat_batang': _m(_camilan, 'C', 8000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),
  'es_krim': _m(_camilan, 'C', 8000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),

  // ── Buah ──
  'pisang': _m(_camilan, 'SC', 2000, diet: 'vegan'),
  'apel': _m(_camilan, 'SC', 5000, diet: 'vegan'),
  'jeruk': _m(_camilan, 'SC', 3000, diet: 'vegan'),
  'pepaya': _m(_camilan, 'SC', 3000, diet: 'vegan'),
  'semangka': _m(_camilan, 'SC', 3000, diet: 'vegan'),
  'mangga': _m(_camilan, 'SC', 6000, diet: 'vegan'),
  'melon': _m(_camilan, 'SC', 4000, diet: 'vegan'),
  'nanas': _m(_camilan, 'SC', 4000, diet: 'vegan'),
  'alpukat': _m(_camilan, 'SC', 6000, diet: 'vegan'),
  'salak': _m(_camilan, 'SC', 3000, diet: 'vegan'),
  'rambutan': _m(_camilan, 'SC', 4000, diet: 'vegan'),
  'jambu_biji': _m(_camilan, 'SC', 3000, diet: 'vegan'),
  'anggur': _m(_camilan, 'SC', 8000, diet: 'vegan'),
  'buah_naga': _m(_camilan, 'SC', 6000, diet: 'vegan'),
  'durian': _m(_camilan, 'C', 20000, diet: 'vegan', tags: [_manis]),
  'kurma': _m(_camilan, 'SC', 3000, diet: 'vegan', tags: [_manis]),
  'kiwi': _m(_camilan, 'SC', 6000, diet: 'vegan'),
  'stroberi': _m(_camilan, 'SC', 10000, diet: 'vegan'),

  // ── Minuman ──
  'air_putih': _m(_camilan, '', 0, diet: 'vegan'),
  'teh_manis': _m(_camilan, '', 3000, diet: 'vegan', tags: [_manis]),
  'es_teh_manis': _m(_camilan, '', 4000, diet: 'vegan', tags: [_manis]),
  'teh_tawar': _m(_camilan, '', 2000, diet: 'vegan'),
  'kopi_hitam': _m(_camilan, '', 5000, diet: 'vegan'),
  'kopi_susu': _m(_camilan, '', 20000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),
  'kopi_sachet': _m(_camilan, '', 2000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),
  'susu_full_cream': _m(_camilan, 'SC', 6000, diet: 'vegetarian', allergens: [_susu]),
  'susu_rendah_lemak': _m(_camilan, 'SC', 6000, diet: 'vegetarian', allergens: [_susu]),
  'susu_kedelai': _m(_camilan, 'SC', 5000, diet: 'vegan', allergens: [_kedelai]),
  'jus_jeruk': _m(_camilan, 'C', 8000, diet: 'vegan'),
  'jus_alpukat': _m(_camilan, '', 12000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),
  'es_jeruk': _m(_camilan, '', 5000, diet: 'vegan', tags: [_manis]),
  'minuman_soda': _m(_camilan, '', 8000, diet: 'vegan', tags: [_manis]),
  'boba': _m(_camilan, '', 20000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),
  'es_kelapa': _m(_camilan, '', 8000, diet: 'vegan', tags: [_manis]),

  // ── Lainnya ──
  'yogurt_plain': _m(_camilan, 'SC', 7000, diet: 'vegetarian', allergens: [_susu]),
  'keju': _m(_camilan, '', 4000, diet: 'vegetarian', tags: [_asin], allergens: [_susu]),
  'selai_kacang': _m(_camilan, '', 2000, diet: 'vegan', allergens: [_kacang]),
  'madu': _m(_camilan, '', 2000, diet: 'vegetarian', tags: [_manis]),
  'gula_pasir': _m(_camilan, '', 200, diet: 'vegan', tags: [_manis]),
  'susu_kental_manis': _m(_camilan, '', 1000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),
  'minyak_goreng': _m(_camilan, '', 300, diet: 'vegan'),
  'sambal': _m(_camilan, '', 1000, diet: 'vegan', tags: [_pedas]),
  'kecap_manis': _m(_camilan, '', 500, diet: 'vegan', tags: [_manis], allergens: [_kedelai, _gluten]),
  'mayones': _m(_camilan, '', 1000, diet: 'vegetarian', allergens: [_telur]),
  // Suplemen tidak pernah disarankan mesin (guardrail).
  'whey_protein': _m(_camilan, '', 15000, diet: 'vegetarian', allergens: [_susu]),

  // ── Tambahan PureFit 1.1: sarapan & camilan lokal ──
  'bubur_kacang_hijau': _m(_camilan, 'SC', 6000, diet: 'vegan', tags: [_manis]),
  'nasi_tim_ayam': _m(_lengkap, 'SL', 12000),
  'oatmeal_pisang': _m(_lengkap, 'S', 7000, diet: 'vegan', allergens: [_gluten]),
  'roti_gandum_telur': _m(_lengkap, 'S', 9000, diet: 'vegetarian', allergens: [_gluten, _telur]),
  'pepes_tahu': _m(_lauk, 'SLD', 4000, diet: 'vegetarian', allergens: [_kedelai, _telur]),
  'jagung_bakar': _m(_camilan, 'C', 8000, diet: 'vegan'),
  'getuk': _m(_camilan, 'C', 3000, diet: 'vegan', tags: [_manis]),
  'puding_susu': _m(_camilan, 'C', 5000, diet: 'vegetarian', tags: [_manis], allergens: [_susu]),
  'rujak_buah': _m(_camilan, 'C', 8000, diet: 'vegan', tags: [_pedas, _manis], allergens: [_kacang]),
};
