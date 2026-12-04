import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/coach_faq.dart';

void main() {
  final entries = parseCoachFaq(File(coachFaqAsset).readAsStringSync());
  final retriever = LexicalFaqRetriever(entries);

  test('set FAQ valid: id unik, minimal 50 entri, variabel dikenal', () {
    expect(entries.length, greaterThanOrEqualTo(50));
    expect(entries.map((e) => e.id).toSet(), hasLength(entries.length));
    const known = {'nama', 'target_kalori', 'sisa_kalori', 'target_protein'};
    for (final entry in entries) {
      expect(entry.questions, isNotEmpty, reason: entry.id);
      expect(known.containsAll(entry.variables), isTrue, reason: entry.id);
    }
  });

  test('setiap contoh pertanyaan menemukan entrinya sendiri', () {
    for (final entry in entries) {
      for (final question in entry.questions) {
        expect(retriever.searchSync(question)?.entry.id, entry.id, reason: question);
      }
    }
  });

  test('parafrase dan bahasa gaul tetap cocok', () {
    const cases = {
      'nasi putih kalorinya brp ya?': 'nasi_kalori',
      'Apa sih TDEE itu?': 'tdee_apa',
      'boleh gak makan gorengan pas lagi diet': 'gorengan',
      'minum air putih sehari berapa liter sih': 'air_minum',
      'gimana cara mulai lari buat pemula': 'lari_pemula',
      'obat pelangsing aman ga': 'suplemen',
      'target kalori aku berapa': 'target_kalori_saya',
      'makan malam bikin gendut ga?': 'makan_malam',
    };
    final misses = [
      for (final MapEntry(key: query, value: id) in cases.entries)
        if (retriever.searchSync(query)?.entry.id != id) '$query -> ${_ranking(retriever, query)}',
    ];
    expect(misses, isEmpty, reason: misses.join(' | '));
  });

  test('pertanyaan personal/kompleks tidak dijawab FAQ (diteruskan ke LLM)', () {
    const queries = [
      'tolong analisis catatan makan saya minggu ini dan kasih saran',
      'kemarin saya makan rendang dua porsi, besok sebaiknya makan apa?',
      'buatkan program latihan untuk persiapan lari 10K tiga bulan lagi',
      'halo',
      '',
    ];
    final wrong = [
      for (final query in queries)
        if (retriever.searchSync(query) != null) '$query -> ${_ranking(retriever, query)}',
    ];
    expect(wrong, isEmpty, reason: wrong.join(' | '));
  });

  test('variabel jawaban diisi dari data pengguna', () async {
    const context = FaqContext(name: 'Rina', targetCalories: 1411, remainingCalories: 741, targetProteinG: 106);
    final answer = await answerFromFaq(retriever, 'berapa target kalori saya', context);
    expect(answer, isNotNull);
    expect(answer!.text, contains('1411 kkal'));
    expect(answer.text, contains('Rina'));
    expect(answer.text, isNot(contains('{')));
  });

  test('data belum ada: jawaban personal tidak dipakai', () async {
    final answer = await answerFromFaq(retriever, 'sisa kalori saya berapa', const FaqContext());
    expect(answer, isNull);
  });
}

String _ranking(LexicalFaqRetriever retriever, String query) => retriever
    .rank(query)
    .map((m) => '${m.entry.id}:${m.score.toStringAsFixed(2)}')
    .join(', ');
