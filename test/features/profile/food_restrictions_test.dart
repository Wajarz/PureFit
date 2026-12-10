import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/onboarding/domain/onboarding_options.dart';
import 'package:purefit/features/profile/domain/food_restrictions.dart';

void main() {
  test('Setiap alergi memblokir tag yang memuatnya dan melewatkan yang tidak', () {
    for (final a in OnboardingOptions.allergies) {
      expect(allowedFor({a, 'daging'}, allergies: [a]), isFalse, reason: a);
      expect(allowedFor({'Apel'}, allergies: [a]), isTrue, reason: a);
    }
  });

  test('Vegetarian blokir daging dan ikan, boleh telur', () {
    const p = ['Vegetarian'];
    expect(allowedFor({'daging'}, dietPreferences: p), isFalse);
    expect(allowedFor({'ikan'}, dietPreferences: p), isFalse);
    expect(allowedFor({'Seafood'}, dietPreferences: p), isFalse);
    expect(allowedFor({'Telur', 'Susu/laktosa'}, dietPreferences: p), isTrue);
  });

  test('Vegan blokir telur, susu dan madu; Halal blokir babi', () {
    const p = ['Vegan'];
    for (final t in ['Telur', 'Susu/laktosa', 'madu', 'daging']) {
      expect(allowedFor({t}, dietPreferences: p), isFalse, reason: t);
    }
    expect(allowedFor({'babi'}, dietPreferences: ['Halal']), isFalse);
    expect(allowedFor({'babi'}, dietPreferences: ['Tinggi protein']), isTrue);
  });

  test('Alergi yang tidak dikenal tidak memblokir apa pun', () {
    expect(allowedFor({'Kacang', 'daging'}, allergies: ['Durian']), isTrue);
  });
}
