import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

/// Lokasi set FAQ bawaan aplikasi.
const coachFaqAsset = 'assets/data/coach_faq.json';

/// Satu entri FAQ: beberapa contoh pertanyaan dan satu jawaban (template).
class FaqEntry {
  final String id;
  final String category;
  final List<String> questions;

  /// Boleh memuat variabel {nama}, {target_kalori}, {sisa_kalori}, {target_protein}.
  final String answer;

  const FaqEntry({
    required this.id,
    required this.category,
    required this.questions,
    required this.answer,
  });

  factory FaqEntry.fromJson(Map<String, dynamic> json) => FaqEntry(
        id: json['id'] as String,
        category: (json['kategori'] as String?) ?? 'umum',
        questions: (json['pertanyaan'] as List).cast<String>(),
        answer: json['jawaban'] as String,
      );

  /// Variabel yang dipakai jawaban, misalnya {'target_kalori'}.
  Set<String> get variables =>
      {for (final m in _variablePattern.allMatches(answer)) m.group(1)!};
}

final _variablePattern = RegExp(r'\{([a-z_]+)\}');

List<FaqEntry> parseCoachFaq(String source) {
  final data = jsonDecode(source) as Map<String, dynamic>;
  return [
    for (final item in data['faq'] as List) FaqEntry.fromJson(item as Map<String, dynamic>),
  ];
}

Future<List<FaqEntry>> loadCoachFaq({AssetBundle? bundle}) async =>
    parseCoachFaq(await (bundle ?? rootBundle).loadString(coachFaqAsset));

class FaqMatch {
  final FaqEntry entry;

  /// Kemiripan 0..1.
  final double score;

  const FaqMatch(this.entry, this.score);
}

/// Pencari FAQ. Implementasi sekarang leksikal (TF-IDF); nanti bisa diganti
/// embedding on-device (ambang 0.8 sesuai panduan) tanpa mengubah pemanggil.
abstract class FaqRetriever {
  /// Kecocokan terbaik di atas ambang, atau null (pertanyaan diteruskan ke LLM).
  Future<FaqMatch?> search(String query);

  /// Kandidat terdekat tanpa ambang (untuk saran "Mungkin maksudmu:").
  List<FaqMatch> rank(String query, {int limit = 3});
}

/// Pencarian leksikal: kata dinormalkan (bahasa gaul, imbuhan -nya), lalu
/// dibandingkan dengan TF-IDF + cosine terhadap setiap contoh pertanyaan.
class LexicalFaqRetriever implements FaqRetriever {
  /// Ambang untuk skor leksikal; tidak sebanding dengan ambang embedding.
  static const defaultThreshold = 0.6;

  final List<FaqEntry> entries;
  final double threshold;

  final Map<String, double> _idf = {};
  final List<(FaqEntry, Map<String, double>)> _docs = [];

  LexicalFaqRetriever(this.entries, {this.threshold = defaultThreshold}) {
    final tokenized = [
      for (final entry in entries)
        for (final question in entry.questions) (entry, faqFeatures(question)),
    ];
    final df = <String, int>{};
    for (final (_, features) in tokenized) {
      for (final f in features.toSet()) {
        df.update(f, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final n = tokenized.length;
    df.forEach((term, count) => _idf[term] = log((n + 1) / (count + 1)) + 1);
    for (final (entry, features) in tokenized) {
      _docs.add((entry, _vector(features)));
    }
  }

  @override
  Future<FaqMatch?> search(String query) async => searchSync(query);

  FaqMatch? searchSync(String query) {
    final best = rank(query, limit: 1);
    if (best.isEmpty || best.first.score < threshold) return null;
    return best.first;
  }

  /// Entri terurut dari yang paling mirip (untuk debug dan uji).
  @override
  List<FaqMatch> rank(String query, {int limit = 3}) {
    final features = faqFeatures(query);
    if (features.isEmpty) return const [];
    final vector = _vector(features);
    final bestByEntry = <String, FaqMatch>{};
    for (final (entry, doc) in _docs) {
      final score = _cosine(vector, doc);
      final current = bestByEntry[entry.id];
      if (current == null || score > current.score) bestByEntry[entry.id] = FaqMatch(entry, score);
    }
    final sorted = bestByEntry.values.toList()..sort((a, b) => b.score.compareTo(a.score));
    return sorted.take(limit).toList();
  }

  Map<String, double> _vector(List<String> features) {
    final tf = <String, double>{};
    for (final f in features) {
      tf.update(f, (v) => v + 1, ifAbsent: () => 1);
    }
    // Kata yang tidak ada di FAQ tetap diberi bobot tinggi agar menurunkan skor.
    final maxIdf = _idf.isEmpty ? 1.0 : _idf.values.reduce(max);
    return tf.map((term, count) => MapEntry(term, count * (_idf[term] ?? maxIdf)));
  }

  static double _cosine(Map<String, double> a, Map<String, double> b) {
    var dot = 0.0;
    a.forEach((term, weight) => dot += weight * (b[term] ?? 0));
    if (dot == 0) return 0;
    double norm(Map<String, double> v) => sqrt(v.values.fold(0.0, (s, x) => s + x * x));
    return dot / (norm(a) * norm(b));
  }
}

/// Ejaan gaul/singkatan -> bentuk baku.
const _slang = {
  'gak': 'tidak', 'ga': 'tidak', 'gk': 'tidak', 'nggak': 'tidak', 'ngga': 'tidak',
  'enggak': 'tidak', 'tdk': 'tidak', 'engga': 'tidak', 'kagak': 'tidak',
  'gimana': 'bagaimana', 'gmn': 'bagaimana', 'bgmn': 'bagaimana',
  'brp': 'berapa', 'brapa': 'berapa',
  'kalo': 'kalau', 'klo': 'kalau', 'kl': 'kalau',
  'aja': 'saja', 'doang': 'saja',
  'bikin': 'buat', 'bkin': 'buat', 'membuat': 'buat',
  'gendut': 'gemuk', 'gemukin': 'gemuk',
  'kalor': 'kalori', 'kal': 'kalori', 'kkal': 'kalori', 'kcal': 'kalori', 'calories': 'kalori',
  'mie': 'mi', 'indomie': 'mi',
  'olah': 'olahraga', 'workout': 'olahraga', 'latihan': 'olahraga',
  'jogging': 'lari', 'joging': 'lari', 'running': 'lari',
  'nimbang': 'timbang', 'menimbang': 'timbang', 'timbangan': 'timbang',
  'kurusin': 'kurus', 'langsing': 'kurus',
  'turunin': 'turun', 'menurunkan': 'turun', 'penurunan': 'turun',
  'naikin': 'naik', 'menaikkan': 'naik', 'kenaikan': 'naik', 'menambah': 'naik', 'nambah': 'naik',
  'mens': 'haid', 'menstruasi': 'haid',
  'buncit': 'perut',
  'sehari': 'hari', 'harian': 'hari', 'perhari': 'hari',
  'seminggu': 'minggu', 'mingguan': 'minggu', 'perminggu': 'minggu',
  'kilo': 'kg', 'kilogram': 'kg',
  'makan2': 'makan', 'makanan': 'makan', 'memakan': 'makan', 'dimakan': 'makan',
  'minuman': 'minum', 'meminum': 'minum',
  'sayuran': 'sayur', 'buah2an': 'buah', 'buahan': 'buah',
  'karbo': 'karbohidrat', 'carb': 'karbohidrat', 'carbs': 'karbohidrat',
  'snack': 'camilan', 'ngemil': 'camilan', 'cemilan': 'camilan', 'jajan': 'camilan',
  'bukber': 'berbuka', 'buka': 'berbuka',
  'begadang': 'tidur',
  'fasting': 'puasa', 'if': 'puasa',
};

/// Kata yang tidak membawa makna untuk pencocokan.
const _stopwords = {
  'yang', 'dan', 'di', 'ke', 'dari', 'itu', 'ini', 'apa', 'apakah', 'saya', 'aku', 'gue', 'gua',
  'gw', 'kamu', 'untuk', 'dengan', 'ada', 'adalah', 'atau', 'juga', 'sih', 'dong',
  'ya', 'yah', 'kok', 'deh', 'nih', 'tuh', 'kah', 'lah', 'pun', 'sudah', 'udah', 'udh', 'mau',
  'ingin', 'pengen', 'pingin', 'bisa', 'pada', 'saat', 'lagi', 'lg', 'tolong', 'mohon', 'kak',
  'min', 'coach', 'halo', 'hai', 'nya', 'seperti', 'tapi', 'tetapi', 'padahal', 'jadi', 'jika',
  'kalau', 'agar', 'supaya', 'sama', 'dalam', 'para', 'oleh', 'akan', 'bagi', 'tentang', 'the',
  'a', 'an', 'is', 'of', 'pas', 'ketika', 'waktu', 'saja', 'banget', 'bgt', 'sekali', 'amat', 'benar', 'beneran', 'dg',
  'dgn', 'yg', 'utk', 'dr', 'sm', 'aj',
};

/// Token baku dari kalimat: huruf kecil, ejaan gaul diganti, imbuhan -nya/-kah dibuang.
List<String> faqTokens(String text) {
  final words = text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').split(' ');
  final tokens = <String>[];
  for (var word in words) {
    if (word.isEmpty) continue;
    for (final suffix in const ['nya', 'kah', 'lah']) {
      if (word.length > suffix.length + 3 && word.endsWith(suffix)) {
        word = word.substring(0, word.length - suffix.length);
        break;
      }
    }
    word = _slang[word] ?? word;
    if (_stopwords.contains(word)) continue;
    tokens.add(word);
  }
  return tokens;
}

/// Fitur pencocokan: token tunggal ditambah pasangan kata bertetangga.
/// Pasangan diurutkan alfabetis supaya "kalori nasi" = "nasi kalori".
List<String> faqFeatures(String text) {
  final tokens = faqTokens(text);
  return [
    ...tokens,
    for (var i = 0; i + 1 < tokens.length; i++)
      tokens[i].compareTo(tokens[i + 1]) <= 0
          ? '${tokens[i]}_${tokens[i + 1]}'
          : '${tokens[i + 1]}_${tokens[i]}',
  ];
}

/// Data pengguna untuk mengisi variabel jawaban.
class FaqContext {
  final String? name;
  final int? targetCalories;
  final int? remainingCalories;
  final int? targetProteinG;

  const FaqContext({this.name, this.targetCalories, this.remainingCalories, this.targetProteinG});

  Map<String, String> toVariables() => {
        'nama': (name == null || name!.trim().isEmpty) ? 'kamu' : name!.trim(),
        if (targetCalories != null) 'target_kalori': '$targetCalories',
        if (remainingCalories != null) 'sisa_kalori': '${max(0, remainingCalories!)}',
        if (targetProteinG != null) 'target_protein': '$targetProteinG',
      };
}

/// Isi variabel jawaban. Null jika ada variabel yang datanya belum ada,
/// supaya pertanyaan diteruskan ke LLM alih-alih menjawab dengan angka kosong.
String? renderFaqAnswer(FaqEntry entry, FaqContext context) {
  final values = context.toVariables();
  if (!entry.variables.every(values.containsKey)) return null;
  return entry.answer.replaceAllMapped(_variablePattern, (m) => values[m.group(1)!]!);
}

class FaqAnswer {
  final FaqEntry entry;
  final double score;
  final String text;

  const FaqAnswer(this.entry, this.score, this.text);
}

/// Jawab dari FAQ jika cocok; null berarti teruskan ke LLM.
Future<FaqAnswer?> answerFromFaq(
  FaqRetriever retriever,
  String question,
  FaqContext context,
) async {
  final match = await retriever.search(question);
  if (match == null) return null;
  final text = renderFaqAnswer(match.entry, context);
  return text == null ? null : FaqAnswer(match.entry, match.score, text);
}
