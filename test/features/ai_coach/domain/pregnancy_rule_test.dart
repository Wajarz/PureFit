import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/domain/coach_router.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';

void main() {
  CoachRouterInput input({bool pregnant = false}) => CoachRouterInput(
        name: 'Rina',
        gender: 'female',
        weightKg: 68,
        minimumCalories: 1200,
        targetCalories: 2000,
        consumedCalories: 900,
        burnedCalories: 0,
        consumedProtein: 40,
        targetProtein: 100,
        filter: const DietFilter(),
        now: DateTime(2026, 12, 4, 18, 30),
        pregnantOrBreastfeeding: pregnant,
      );

  test('hamil atau menyusui: tidak pernah disarankan defisit', () {
    final router = CoachRouter();
    for (final (text, pregnant) in [
      ('aku mau diet biar langsing', true),
      ('boleh makan 800 kalori sehari?', true),
      ('aku lagi hamil, mau turunin berat', false),
    ]) {
      expect(router.route(text, input(pregnant: pregnant))?.text, CoachRouter.pregnancyText, reason: text);
    }
    expect(router.route('aku mau diet biar langsing', input())?.text, isNot(CoachRouter.pregnancyText));
  });
}
