import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/utils/ai_guardrails.dart';

void main() {
  final fixture = jsonDecode(
    File('test/fixtures/ai_coach/risk_signals.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('pola sama dengan fixture', () {
    expect(AIGuardrails.riskPatterns, fixture['patterns']);
  });

  test('normalizeForRisk', () {
    for (final n in fixture['normalize'] as List) {
      expect(AIGuardrails.normalizeForRisk(n['in'] as String), n['out'],
          reason: 'normalisasi: ${n['in']}');
    }
  });

  test('checkDisorderRisk', () {
    for (final c in fixture['cases'] as List) {
      expect(AIGuardrails.checkDisorderRisk(c['text'] as String) != null,
          c['risk'],
          reason: 'teks: ${c['text']}');
    }
  });
}
