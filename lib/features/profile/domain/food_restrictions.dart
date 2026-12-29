/// Apakah makanan dengan tag [contains] aman untuk pengguna ini?
///
/// Tag memakai nilai persis dari `OnboardingOptions.allergies` ('Kacang', 'Seafood',
/// 'Susu/laktosa', 'Telur', 'Gluten', 'Kedelai') ditambah 'daging', 'ikan', 'madu', 'babi'.
/// Pakai tag, bukan kata bahan: "kacang panjang" itu sayur, sedangkan tahu, tempe dan kecap
/// mengandung kedelai tanpa menyebutnya.
bool allowedFor(
  Set<String> contains, {
  List<String> allergies = const [],
  List<String> dietPreferences = const [],
}) {
  final blocked = <String>{...allergies};
  final vegan = dietPreferences.contains('Vegan');
  if (vegan || dietPreferences.contains('Vegetarian')) {
    blocked.addAll(const ['daging', 'ikan', 'Seafood']);
  }
  if (vegan) blocked.addAll(const ['Telur', 'Susu/laktosa', 'madu']);
  if (dietPreferences.contains('Halal')) blocked.add('babi');
  return !contains.any(blocked.contains);
}
