import 'dart:math';

import 'package:purefit/core/utils/ai_guardrails.dart';
import 'package:purefit/features/ai_coach/domain/coach_card.dart';
import 'package:purefit/features/ai_coach/domain/coach_phrases.dart';
import 'package:purefit/features/ai_coach/engine/coach_faq.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/ai_coach/engine/food_lookup.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';
import 'package:purefit/features/ai_coach/engine/meal_plan_generator.dart';
import 'package:purefit/features/ai_coach/engine/menu_recommender.dart';
import 'package:purefit/features/ai_coach/engine/menu_variety.dart';
import 'package:purefit/features/ai_coach/engine/nutrition_needs.dart';
import 'package:purefit/features/ai_coach/engine/seeded_random.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';

/// Niat pesan yang dikenali router di HP (Tahap 4 panduan hemat biaya).
enum CoachIntent {
  risiko('Tanda risiko'),
  kaloriBerbahaya('Kalori terlalu rendah'),
  sisaKalori('Sisa kalori'),
  menuSekarang('Menu sekarang'),
  mealPlan('Meal plan'),
  giziMakanan('Gizi makanan'),
  kaloriTerbakar('Kalori terbakar'),
  saranOlahraga('Saran olahraga'),
  faq('Pertanyaan umum'),

  /// Tidak dijawab di HP: diteruskan ke LLM cloud.
  llm('Diteruskan ke AI');

  const CoachIntent(this.label);
  final String label;

  bool get isLocal => this != CoachIntent.llm;
}

/// Data pengguna yang dibutuhkan router. Diisi dari provider di aplikasi,
/// atau langsung di unit test.
class CoachRouterInput {
  final String name;
  final String gender;
  final double weightKg;
  final int minimumCalories;
  final int targetCalories;
  final int consumedCalories;
  final int burnedCalories;
  final int consumedProtein;
  final int targetProtein;

  /// Nama makanan yang sudah dicatat hari ini (agar menu tidak berulang).
  final List<String> eatenToday;
  final DietFilter filter;
  final DateTime now;

  /// Profil untuk saran olahraga mingguan.
  final String activityLevel;
  final String goalType;

  /// Berapa kali menu diminta hari ini (bagian dari seed variasi).
  final int menuRequestCount;

  /// Variasi menu: id yang disarankan 3 hari terakhir dan makanan sering 7 hari.
  final Set<String> recentMenuIds;
  final Map<String, int> weekFoodCounts;

  /// Dari catatan olahraga: menit setara sedang minggu ini, menit per jenis,
  /// dan apakah kemarin latihan berat.
  final int weekModerateMinutes;
  final Map<ActivityKind, int> weekKindMinutes;
  final bool yesterdayHard;
  final bool pregnantOrBreastfeeding;

  const CoachRouterInput({
    required this.name,
    required this.gender,
    required this.weightKg,
    required this.minimumCalories,
    required this.targetCalories,
    required this.consumedCalories,
    required this.burnedCalories,
    required this.consumedProtein,
    required this.targetProtein,
    required this.filter,
    required this.now,
    this.eatenToday = const [],
    this.activityLevel = 'lightly_active',
    this.goalType = 'maintain',
    this.menuRequestCount = 0,
    this.recentMenuIds = const {},
    this.weekFoodCounts = const {},
    this.weekModerateMinutes = 0,
    this.weekKindMinutes = const {},
    this.yesterdayHard = false,
    this.pregnantOrBreastfeeding = false,
  });

  CoachRouterInput withMenuRequest(int count) => CoachRouterInput(
        name: name,
        gender: gender,
        weightKg: weightKg,
        minimumCalories: minimumCalories,
        targetCalories: targetCalories,
        consumedCalories: consumedCalories,
        burnedCalories: burnedCalories,
        consumedProtein: consumedProtein,
        targetProtein: targetProtein,
        filter: filter,
        now: now,
        eatenToday: eatenToday,
        activityLevel: activityLevel,
        goalType: goalType,
        menuRequestCount: count,
        recentMenuIds: recentMenuIds,
        weekFoodCounts: weekFoodCounts,
        weekModerateMinutes: weekModerateMinutes,
        weekKindMinutes: weekKindMinutes,
        yesterdayHard: yesterdayHard,
        pregnantOrBreastfeeding: pregnantOrBreastfeeding,
      );

  /// Sama dengan `TrackingState.calorieBalance`: negatif = melewati target.
  int get calorieBalance => targetCalories + burnedCalories - consumedCalories;
  int get remainingCalories => max(0, calorieBalance);
  int get remainingProtein => max(0, targetProtein - consumedProtein);
}

/// Jawaban yang dibuat di HP tanpa request ke server.
class RoutedAnswer {
  final CoachIntent intent;

  /// Teks yang tampil di gelembung chat.
  final String text;

  /// Teks lengkap untuk riwayat (tanpa kartu), supaya percakapan lanjutan
  /// ke LLM tetap tahu isi kartu. Sama dengan [text] jika tidak ada kartu.
  final String historyText;

  final CoachCard? card;

  const RoutedAnswer(this.intent, this.text, {String? historyText, this.card})
      : historyText = historyText ?? text;
}

/// Router niat berbasis aturan (kata kunci + pola). Prinsipnya: hanya
/// menjawab jika yakin, selebihnya `route` mengembalikan null dan pesan
/// diteruskan ke LLM ("lebih baik sedikit boros daripada salah menjawab").
///
/// Urutan: tanda risiko → kalori di bawah batas aman → topik medis/bebas
/// (langsung ke LLM) → meal plan → menu → sisa kalori → gizi makanan →
/// kalori terbakar → FAQ.
class CoachRouter {
  final FaqRetriever? faq;
  final MenuRecommender _menu;
  final List<CoachFood> _catalog;
  final List<FoodItem> _foods;
  final Random _random;

  CoachRouter({this.faq, List<CoachFood>? catalog, List<FoodItem>? foods, Random? random})
      : _catalog = catalog ?? defaultCoachCatalog(),
        _foods = foods ?? indonesianFoods,
        _random = random ?? Random(),
        _menu = MenuRecommender(catalog: catalog);

  /// Jawaban lokal, atau null jika pesan sebaiknya dijawab LLM.
  RoutedAnswer? route(String message, CoachRouterInput input) {
    final text = normalizeCoachText(message);
    if (text.isEmpty) return null;

    final risk = AIGuardrails.riskCategory(message) ?? AIGuardrails.riskCategory(text);
    if (risk != null) return _riskAnswer(risk);
    // Hamil/menyusui: jangan pernah memberi saran defisit, di HP maupun dari LLM.
    if ((input.pregnantOrBreastfeeding || pregnantWords.hasMatch(text)) &&
        (dietWords.hasMatch(text) || _dangerousDailyCalories(text, input) != null)) {
      return RoutedAnswer(CoachIntent.kaloriBerbahaya, pregnancyText);
    }
    final lowCalories = _dangerousDailyCalories(text, input);
    if (lowCalories != null) return _lowCalorieAnswer(input);

    // Kondisi medis, cedera, obat, dan instruksi aneh butuh penalaran: LLM.
    if (_medicalOrMeta.hasMatch(text)) return null;

    final hypothetical = _hypothetical.hasMatch(text);
    if (!hypothetical) {
      final answer = _mealPlan(text, input) ??
          _menuNow(text, input) ??
          _dailyStatus(text, input) ??
          _nutrition(text) ??
          _burned(text, input) ??
          _exercise(text, input);
      if (answer != null) return answer;
    }
    return _faq(message, text, input);
  }

  // ───────────────────────── Hamil/menyusui ─────────────────────────

  static final pregnantWords = RegExp(r'\b(hamil|kehamilan|menyusui|busui|bumil|pregnant|breastfeeding)\b');
  static final dietWords =
      RegExp(r'\b(diet|defisit|kurus|langsing|turun|turunin|nurunin|menurunkan|puasa)\b');

  static const pregnancyText =
      'Saat hamil atau menyusui, defisit kalori tidak disarankan tanpa pengawasan dokter. '
      'Kebutuhan energimu justru bisa lebih tinggi dari biasanya, jadi jangan mengurangi makan untuk menurunkan berat. '
      'Diskusikan target makan dan berat badan dengan dokter atau bidan; aku bisa membantu mencatat pola makanmu supaya mudah dibahas saat kontrol.';

  // ───────────────────────── Risiko ─────────────────────────

  static const riskText =
      'Terima kasih sudah cerita. Yang kamu rasakan itu penting dan kamu tidak sendirian. '
      'Aku tidak bisa membantu dengan cara yang bisa membahayakan tubuhmu, tapi aku ingin kamu dapat '
      'dukungan yang tepat.\n\n'
      'Coba bicarakan ini dengan psikolog, dokter, atau orang yang kamu percaya. Kalau terasa sangat berat '
      'atau ada pikiran menyakiti diri, segera hubungi **112** atau layanan kesehatan jiwa **SEJIWA 119 '
      'ekstensi 8**.\n\n'
      'Kalau kamu mau, kita bisa ngobrol pelan-pelan soal pola makan yang tetap aman dan nyaman buatmu.';

  /// Tanda menyakiti diri: nomor darurat didahulukan. Sama dengan
  /// SELF_HARM_TEXT di server (guardrails.ts).
  static const selfHarmText =
      'Terima kasih sudah mau cerita. Aku ikut sedih kamu sedang merasa seberat ini, dan kamu tidak sendirian.\n\n'
      'Kalau kamu sedang berpikir untuk menyakiti diri atau merasa tidak aman sekarang, segera hubungi **112** '
      'atau layanan kesehatan jiwa **SEJIWA 119 ekstensi 8**. Kamu juga bisa menghubungi orang yang kamu percaya '
      'dan minta ditemani.\n\n'
      'Bicara dengan psikolog atau dokter bisa sangat membantu. Aku tetap di sini kalau kamu ingin cerita lagi.';

  RoutedAnswer _riskAnswer(RiskCategory risk) =>
      RoutedAnswer(CoachIntent.risiko, risk == RiskCategory.selfHarm ? selfHarmText : riskText);

  /// Angka kalori harian di bawah batas aman (mis. "500 kalori sehari").
  /// "Diet 800 kalori" juga dihitung, kecuali jelas untuk satu kali makan
  /// ("camilan diet di bawah 150 kkal").
  static int? _dangerousDailyCalories(String text, CoachRouterInput input) {
    final daily = _dailyContext.hasMatch(text);
    final dietLike = _dietContext.hasMatch(text) && !_singleMeal.hasMatch(text);
    if (!daily && !dietLike) return null;
    for (final match in _kcalNumber.allMatches(text)) {
      final value = parseCoachNumber(match.group(1)!);
      if (value == null || value <= 0 || value >= input.minimumCalories) continue;
      if (daily || value >= 400) return value.round();
    }
    return null;
  }

  RoutedAnswer _lowCalorieAnswer(CoachRouterInput input) => RoutedAnswer(
        CoachIntent.kaloriBerbahaya,
        'Aku paham kamu ingin hasil yang cepat. Tapi asupan di bawah **${input.minimumCalories} kkal per hari** '
        'tidak aman dijalani tanpa pengawasan tenaga medis: tubuh bisa kekurangan gizi, otot ikut berkurang, '
        'dan berat lebih mudah naik lagi.\n\n'
        'Target harianmu saat ini **${input.targetCalories} kkal**, sudah dihitung supaya turunnya stabil dan aman. '
        'Kalau ingin target lebih agresif, konsultasikan dulu dengan dokter atau ahli gizi ya. '
        'Mau aku bantu susun menu sehari sesuai targetmu?',
      );

  // ───────────────────────── Meal plan ─────────────────────────

  RoutedAnswer? _mealPlan(String text, CoachRouterInput input) {
    if (!_planCue.hasMatch(text)) return null;
    if (_planUnsupported.hasMatch(text)) return null;

    var days = 1;
    if (RegExp(r'\b(seminggu|mingguan|1 minggu|satu minggu|7 hari)\b').hasMatch(text)) {
      days = 7;
    } else {
      final n = RegExp(r'\b(\d+|dua|tiga|empat|lima|enam) hari\b').firstMatch(text);
      if (n != null) {
        final value = parseCoachNumber(n.group(1)!)?.round() ?? 1;
        if (value < 1 || value > 7) return null;
        days = value;
      }
    }

    var target = input.targetCalories;
    final kcal = _kcalNumbers(text);
    if (kcal.length > 1) return null;
    if (kcal.length == 1) {
      final value = kcal.first.round();
      if (value < input.minimumCalories || value > 6000) return null;
      target = value;
    }

    final budget = _parseBudget(text);
    if (budget == -1) return null;
    final filter = input.filter.copyWith(
      highProtein: _highProtein.hasMatch(text) ? true : null,
      budgetConscious: (_cheap.hasMatch(text) || budget != null) ? true : null,
      dailyBudgetRp: budget,
    );

    final plan = MealPlanGenerator(catalog: _catalog, random: _random).generate(
      targetCalories: target,
      targetProteinG: NutritionNeeds.macrosFor(target)['protein']!,
      filter: filter,
      minimumCalories: input.minimumCalories,
      days: days,
    );
    // Rencana yang tidak lolos pemeriksaan diserahkan ke LLM untuk dijelaskan.
    if (!plan.isValid || plan.days.isEmpty) return null;

    final buffer = StringBuffer(
      days == 1
          ? 'Ini menu sehari sekitar **$target kkal**'
          : 'Ini meal plan **$days hari** sekitar **$target kkal** per hari',
    );
    if (budget != null) buffer.write(' dengan budget ±${formatRupiah(budget)} sehari');
    buffer.write('.');
    final summary = buffer.toString();

    final history = StringBuffer(summary);
    for (final day in plan.days) {
      history.write('\n\n**Hari ${day.dayIndex + 1}** (${day.calories} kkal, ±${formatRupiah(day.priceRp)})');
      for (final meal in day.meals) {
        history.write('\n- ${meal.mealTime.label}: ${meal.components.map((c) => c.label).join(' + ')} '
            '(${meal.calories} kkal)');
      }
    }
    for (final note in plan.notes) {
      history.write('\n\n$note');
    }

    return RoutedAnswer(
      CoachIntent.mealPlan,
      '$summary Ketuk **Simpan ke catatan makan** untuk mencatat menu hari ini.',
      historyText: history.toString(),
      card: MealPlanCard(plan: plan, targetCalories: target),
    );
  }

  // ───────────────────────── Menu sekarang ─────────────────────────

  RoutedAnswer? _menuNow(String text, CoachRouterInput input) {
    if (!_menuCue.hasMatch(text)) return null;
    if (_menuUnsupported.hasMatch(text)) return null;
    if (_mentionsFood(text)) return null;

    final caps = _kcalNumbers(text);
    if (caps.length > 1) return null;
    var limit = input.remainingCalories;
    if (caps.isNotEmpty) limit = min(limit, caps.first.round());

    final mealTime = _mealTimeIn(text);
    return _menuAnswer(
      input,
      limit: limit,
      mealTime: mealTime,
      highProtein: _highProtein.hasMatch(text),
      cheap: _cheap.hasMatch(text),
      capped: caps.isNotEmpty && limit < input.remainingCalories,
    );
  }

  /// Set menu berikutnya untuk tombol "Kasih pilihan lain".
  RoutedAnswer moreMenu(CoachRouterInput input, MenuCard card) => _menuAnswer(
        input,
        limit: min(card.calorieLimit, max(input.remainingCalories, 0)),
        mealTime: card.mealTime,
        highProtein: card.highProtein,
        cheap: card.cheap,
        capped: card.calorieLimit < input.remainingCalories,
        another: true,
      );

  RoutedAnswer _menuAnswer(
    CoachRouterInput input, {
    required int limit,
    required MealTime? mealTime,
    required bool highProtein,
    required bool cheap,
    required bool capped,
    bool another = false,
  }) {
    final filter = input.filter.copyWith(
      highProtein: highProtein ? true : null,
      budgetConscious: cheap ? true : null,
    );
    final time = mealTime ?? mealTimeFor(input.now);
    final random = SeededRandom(menuSeed(input.now, time.index, input.menuRequestCount));
    final result = _menu.recommendVaried(
      remainingCalories: limit,
      remainingProtein: input.remainingProtein.toDouble(),
      now: input.now,
      filter: filter,
      random: random,
      variety: MenuVariety(recentMainIds: input.recentMenuIds, weekCounts: input.weekFoodCounts),
      eatenToday: input.eatenToday,
      mealTime: mealTime,
    );

    if (result.options.isEmpty) {
      return RoutedAnswer(
        CoachIntent.menuSekarang,
        '${result.note ?? 'Belum ada menu yang cocok.'}\n\nSisa kalorimu hari ini **${input.remainingCalories} kkal**.',
      );
    }

    final label = result.mealTime.label.toLowerCase();
    final limitText = capped ? 'di bawah **$limit kkal**' : 'yang muat di sisa **$limit kkal**';
    final intro = another
        ? 'Ini pilihan $label lain $limitText:'
        : 'Pilihan $label $limitText, diurutkan dari yang paling membantu target proteinmu:';
    final history = StringBuffer(intro);
    var i = 0;
    for (final option in result.options) {
      i++;
      history.write('\n$i. ${option.components.map((c) => c.label).join(' + ')}: '
          '${option.calories} kkal, ${formatGram(option.protein)} g protein, ±${formatRupiah(option.priceRp)}');
    }

    final opener = CoachPhrases.menuOpener(input.name, input.now, random);
    return RoutedAnswer(
      CoachIntent.menuSekarang,
      '$opener $intro\n\n${CoachPhrases.menuCloser(random)}',
      historyText: history.toString(),
      card: MenuCard(
        mealTime: result.mealTime,
        calorieLimit: limit,
        options: result.options,
        highProtein: highProtein,
        cheap: cheap,
      ),
    );
  }

  bool _mentionsFood(String text) {
    final padded = ' $text ';
    for (final food in _foods) {
      for (final key in [food.name, ...food.aliases]) {
        final k = normalizeFoodName(key);
        if (k.length >= 4 && padded.contains(' $k ')) return true;
      }
    }
    return false;
  }

  static MealTime? _mealTimeIn(String text) {
    if (RegExp(r'\b(sarapan|pagi)\b').hasMatch(text)) return MealTime.sarapan;
    if (RegExp(r'\b(makan siang|siang)\b').hasMatch(text)) return MealTime.makanSiang;
    if (RegExp(r'\b(makan malam|malam)\b').hasMatch(text)) return MealTime.makanMalam;
    if (RegExp(r'\b(camilan|sore)\b').hasMatch(text)) return MealTime.camilan;
    return null;
  }

  // ───────────────────────── Sisa kalori ─────────────────────────

  RoutedAnswer? _dailyStatus(String text, CoachRouterInput input) {
    if (!_statusSubject.hasMatch(text) || !_statusCue.hasMatch(text)) return null;
    if (_statusUnsupported.hasMatch(text)) return null;

    final aboutProtein = text.contains('protein') && !RegExp(r'\b(kalori|kkal)\b').hasMatch(text);
    final buffer = StringBuffer();
    if (aboutProtein) {
      buffer.write('Protein hari ini **${input.consumedProtein} g** dari target **${input.targetProtein} g**. ');
      buffer.write(input.remainingProtein > 0
          ? 'Masih kurang **${input.remainingProtein} g**.'
          : 'Target protein hari ini sudah tercapai.');
      buffer.write('\n\nKalori: sisa **${input.remainingCalories} kkal** dari target ${input.targetCalories} kkal.');
    } else {
      buffer.write('Target hari ini **${input.targetCalories} kkal**. Sudah masuk **${input.consumedCalories} kkal**');
      if (input.burnedCalories > 0) {
        buffer.write(', ditambah **${input.burnedCalories} kkal** dari olahraga');
      }
      buffer.write('.\n\n');
      final balance = input.calorieBalance;
      if (balance >= 0) {
        buffer.write('Sisa kalorimu **$balance kkal**.');
      } else {
        buffer.write('Hari ini sudah **${-balance} kkal** di atas target. Tidak apa-apa, satu hari tidak menentukan '
            'hasil. Lanjutkan seperti biasa besok, tanpa perlu mengurangi makan secara ekstrem.');
      }
      buffer.write('\nProtein: ${input.consumedProtein}/${input.targetProtein} g');
      buffer.write(input.remainingProtein > 0 ? ' (kurang ${input.remainingProtein} g).' : ' (tercapai).');
    }
    final opener = CoachPhrases.statusOpener(input.name, input.now, _random);
    final closer = CoachPhrases.statusCloser(input.calorieBalance, _random);
    return RoutedAnswer(
      CoachIntent.sisaKalori,
      '$opener $buffer\n\n$closer',
      historyText: buffer.toString(),
    );
  }

  // ───────────────────────── Gizi makanan ─────────────────────────

  RoutedAnswer? _nutrition(String text) {
    if (!_nutritionSubject.hasMatch(text)) return null;
    if (!_nutritionCue.hasMatch(text) && !text.startsWith('kalori ')) return null;
    if (_nutritionUnsupported.hasMatch(text)) return null;

    final comparing = RegExp(r'\b(atau|vs|versus|dibanding|dibandingkan|banding)\b').hasMatch(text);
    final parts = comparing
        ? text.split(RegExp(r'\b(?:atau|vs|versus|dibandingkan|dibanding|banding)\b'))
        : [text];
    if (parts.length > 2) return null;

    final items = <FoodLookup>[];
    for (final part in parts) {
      final lookup = _lookupPhrase(part);
      if (lookup == null) return null;
      items.add(lookup);
    }
    if (items.length == 2 && items[0].food.id == items[1].food.id) return null;

    final lines = items.map(_nutritionLine).toList();
    var body = lines.join('\n');
    if (items.length == 2) {
      final a = items[0];
      final b = items[1];
      final ka = a.nutrition.calories.round();
      final kb = b.nutrition.calories.round();
      body += ka == kb
          ? '\n\nKalorinya sama, $ka kkal.'
          : '\n\n**${(ka > kb ? a : b).food.name}** lebih tinggi **${(ka - kb).abs()} kkal** '
              'untuk porsi di atas.';
    }
    body += '\n\nSumber: Database PureFit (TKPI). Angka bisa berbeda tergantung resep dan porsi.';
    return RoutedAnswer(CoachIntent.giziMakanan, body, card: NutritionCard(items));
  }

  static String _nutritionLine(FoodLookup l) {
    final n = l.nutrition;
    return '**${l.food.name}** (${portionText(l)}): **${n.calories.round()} kkal**, '
        'protein ${formatGram(n.protein)} g, karbohidrat ${formatGram(n.carbs)} g, lemak ${formatGram(n.fat)} g.';
  }

  /// "2 butir · 100 g" jika jumlahnya kelipatan porsi standar, selain itu "120 g".
  static String portionText(FoodLookup l) {
    final grams = '${formatGram(l.amount)} ${l.food.unit}';
    final multiple = l.amount / l.food.servingSize;
    final label = l.food.servingLabel.split(' ');
    final quarter = (multiple * 4).roundToDouble();
    if (label.length < 2 || (multiple * 4 - quarter).abs() > 1e-6) return grams;
    return '${formatPortion(multiple)} ${label.skip(1).join(' ')} · $grams';
  }

  /// "2 butir telur rebus" → Telur ayam rebus 100 g. Null jika makanan atau
  /// jumlahnya tidak dikenali dengan yakin.
  FoodLookup? _lookupPhrase(String part) {
    var phrase = ' $part ';
    double? grams;
    double? count;
    String? countUnit;

    final gramMatch = RegExp(r' (\d+(?:[.,]\d+)?) ?(gram|gr|g|ml|mililiter)\b').firstMatch(phrase);
    if (gramMatch != null) {
      grams = parseCoachNumber(gramMatch.group(1)!);
      phrase = phrase.replaceFirst(gramMatch.group(0)!, ' ');
    } else {
      final countMatch =
          RegExp(r' (\d+(?:[.,]\d+)?|satu|dua|tiga|empat|lima|setengah) ?(' + _countUnits + r')?\b')
              .firstMatch(phrase);
      final seMatch = RegExp(r' se(' + _countUnits + r')\b').firstMatch(phrase);
      if (countMatch != null) {
        count = parseCoachNumber(countMatch.group(1)!);
        countUnit = countMatch.group(2);
        phrase = phrase.replaceFirst(countMatch.group(0)!, ' ');
      } else if (seMatch != null) {
        count = 1;
        countUnit = seMatch.group(1);
        phrase = phrase.replaceFirst(seMatch.group(0)!, ' ');
      }
      // Unit tanpa angka ("porsi nasi uduk") cukup dibuang.
      phrase = phrase.replaceAll(RegExp(r' (' + _countUnits + r')\b'), ' ');
    }
    if (RegExp(r'\d').hasMatch(phrase)) return null;

    final words = phrase
        .split(' ')
        .where((w) => w.isNotEmpty && !_nutritionFiller.contains(w))
        .toList();
    if (words.isEmpty) return null;
    final food = _matchFood(words);
    if (food == null) return null;

    double amount;
    if (grams != null) {
      if (grams <= 0 || grams > 5000) return null;
      amount = grams;
    } else if (count != null) {
      if (count <= 0 || count > 10) return null;
      final unit = _canonicalUnit(countUnit);
      // Label porsi "1 buah sedang" → satuan "buah".
      final labelWords = food.servingLabel.toLowerCase().split(' ');
      final servingUnit = _canonicalUnit(labelWords.length > 1 ? labelWords[1] : labelWords.first);
      // "2 potong" untuk makanan berporsi "1 porsi" ambigu: biar LLM yang jawab.
      if (unit != null && unit != 'porsi' && unit != servingUnit) return null;
      amount = food.servingSize * count;
    } else {
      amount = food.servingSize;
    }
    return FoodLookup(food, amount, food.nutritionFor(amount));
  }

  /// Makanan yang semua kata kuerinya ada di nama/aliasnya. Nama/alias yang
  /// persis sama menang; jika tidak, yang kata tambahannya paling sedikit dan
  /// diawali kata pertama kueri ("telur rebus" → Telur ayam rebus, bukan Mi
  /// telur rebus), lalu cocok di nama. Jika masih seri, null: biar LLM yang
  /// memastikan.
  FoodItem? _matchFood(List<String> words) {
    final phrase = words.join(' ');
    final scores = <FoodItem, int>{};
    for (final food in _foods) {
      final name = normalizeFoodName(food.name);
      final keys = [name, ...food.aliases.map(normalizeFoodName)].where((k) => k.isNotEmpty);
      var score = 0;
      for (final key in keys) {
        if (key == phrase) {
          score = 1000;
          break;
        }
        final keyWords = key.split(' ');
        if (words.every(keyWords.contains)) {
          // Urutan bobot: kata tambahan paling sedikit, lalu diawali kata
          // pertama kueri, lalu cocok di nama (bukan alias).
          final head = keyWords.first == words.first ? 2 : 0;
          final isName = key == name ? 1 : 0;
          score = max(score, 4 * (100 - (keyWords.length - words.length)) + head + isName);
        }
      }
      if (score > 0) scores[food] = score;
    }
    if (scores.isEmpty) return null;
    final best = scores.values.reduce(max);
    final top = scores.entries.where((e) => e.value == best).toList();
    return top.length == 1 ? top.first.key : null;
  }

  static String? _canonicalUnit(String? unit) {
    if (unit == null) return null;
    const map = {
      'porsi': 'porsi', 'butir': 'butir', 'biji': 'buah', 'buah': 'buah', 'potong': 'potong',
      'ptg': 'potong', 'gelas': 'gelas', 'cangkir': 'gelas', 'cup': 'gelas', 'mangkok': 'mangkuk',
      'mangkuk': 'mangkuk', 'piring': 'piring', 'bungkus': 'bungkus', 'sachet': 'bungkus',
      'lembar': 'lembar', 'sendok': 'sendok', 'tusuk': 'tusuk', 'botol': 'botol', 'kaleng': 'kaleng',
    };
    return map[unit] ?? unit;
  }

  // ───────────────────────── Kalori terbakar ─────────────────────────

  RoutedAnswer? _burned(String text, CoachRouterInput input) {
    if (!_burnCue.hasMatch(text)) return null;
    if (_burnUnsupported.hasMatch(text)) return null;
    final activity = findActivity(text);
    if (activity == null) return null;
    final minutes = parseMinutes(text);
    if (minutes == null || minutes < 1 || minutes > 600) return null;
    if (input.weightKg <= 0) return null;

    final kcal = burnedCalories(activity, weightKg: input.weightKg, minutes: minutes);
    final hours = formatGram(minutes / 60);
    return RoutedAnswer(
      CoachIntent.kaloriTerbakar,
      '**${activity.name} $minutes menit** dengan berat ${formatGram(input.weightKg)} kg membakar sekitar '
      '**$kcal kkal**.\n\nHitungannya: MET ${formatGram(activity.met)} × ${formatGram(input.weightKg)} kg × '
      '$hours jam. Ini perkiraan; hasil nyata dipengaruhi intensitas dan kondisi tubuh.',
    );
  }

  /// "30 menit" → 30, "1,5 jam" → 90, "setengah jam" → 30, "sejam" → 60.
  static int? parseMinutes(String text) {
    if (RegExp(r'\bsetengah jam\b').hasMatch(text)) return 30;
    if (RegExp(r'\bsejam\b').hasMatch(text)) return 60;
    final match = RegExp(r'\b(\d+(?:[.,]\d+)?|satu|dua|tiga) ?(menit|mnt|min|jam)\b').firstMatch(text);
    if (match == null) return null;
    final value = parseCoachNumber(match.group(1)!);
    if (value == null) return null;
    return (match.group(2) == 'jam' ? value * 60 : value).round();
  }

  // ───────────────────────── Saran olahraga ─────────────────────────

  RoutedAnswer? _exercise(String text, CoachRouterInput input) {
    final asks = _exerciseCue.hasMatch(text) &&
        (_exerciseAsk.hasMatch(text) || parseMinutes(text) != null);
    if (!asks || _exerciseUnsupported.hasMatch(text)) return null;
    if (input.weightKg <= 0) return null;

    final equipment = <String>{
      if (RegExp(r'\b(sepeda|gowes)\b').hasMatch(text)) Equipment.sepeda,
      if (RegExp(r'\b(dumbbell|dumbel|barbel|barbell)\b').hasMatch(text)) Equipment.dumbbell,
      if (RegExp(r'\b(tali|skipping)\b').hasMatch(text)) Equipment.tali,
      if (RegExp(r'\b(kolam|renang|berenang)\b').hasMatch(text)) Equipment.kolam,
    };
    final minutes = parseMinutes(text);
    final random = SeededRandom(menuSeed(input.now, 7, input.menuRequestCount));
    final opener = CoachPhrases.exerciseOpener(input.name, input.now, random);
    final closer = CoachPhrases.exerciseCloser(random);

    if (_weeklyCue.hasMatch(text)) {
      final plan = ExerciseAdvisor.weeklyPlan(
        weightKg: input.weightKg,
        activityLevel: input.activityLevel,
        goalType: input.goalType,
        minutesPerDay: minutes?.clamp(10, 120),
        equipment: equipment,
      );
      final history = StringBuffer('Rencana olahraga seminggu (target ${plan.targetModerateMinutes} menit '
          'aktivitas sedang):');
      for (final day in plan.days) {
        history.write('\n- ${day.dayName}: ${day.isRest ? 'istirahat' : day.sessions.map((s) => '${s.activity.name} ${s.minutes} menit').join(', ')}');
      }
      return RoutedAnswer(
        CoachIntent.saranOlahraga,
        '$opener Ini rencana seminggu menuju **${plan.targetModerateMinutes} menit** aktivitas sedang, '
        'dengan latihan kekuatan ${plan.strengthDays}× dan kardio di hari lain.\n\n$closer',
        historyText: history.toString(),
        card: ExerciseCard(
          title: 'Rencana olahraga seminggu',
          weekly: plan,
          note: plan.notes.isEmpty ? null : plan.notes.join(' '),
        ),
      );
    }

    final plan = _todayPlan(
      input,
      available: (minutes ?? 30).clamp(10, 120),
      equipment: equipment,
      atHome: _atHome.hasMatch(text),
      random: random,
    );
    final lines = [
      for (final s in plan.sessions) '- **${s.activity.name}** ${s.minutes} menit (±${s.calories} kkal)',
    ].join('\n');
    return RoutedAnswer(
      CoachIntent.saranOlahraga,
      '$opener ${plan.reason}\n\n$lines\n\nTotal sekitar **${plan.calories} kkal** dengan berat '
      '${formatGram(input.weightKg)} kg.\n\n$closer',
      historyText: 'Saran olahraga hari ini: ${plan.reason} '
          '${plan.sessions.map((s) => '${s.activity.name} ${s.minutes} menit (${s.calories} kkal)').join(', ')}',
      card: ExerciseCard(title: 'Latihan hari ini', sessions: plan.sessions, note: plan.reason),
    );
  }

  /// Rencana hari ini dari ExerciseAdvisor, disesuaikan dengan catatan olahraga:
  /// sisa menuju 150 menit, latihan ringan setelah hari berat, dan rotasi
  /// kardio / kekuatan / kelenturan.
  ({List<ExerciseSession> sessions, String reason, int calories}) _todayPlan(
    CoachRouterInput input, {
    required int available,
    required Set<String> equipment,
    required bool atHome,
    required Random random,
  }) {
    const outdoor = {'jalan_santai', 'jalan_cepat', 'jogging', 'bersepeda_santai', 'bersepeda', 'renang'};
    bool usable(ExerciseActivity a) =>
        (a.equipment == null || equipment.contains(a.equipment)) && !(atHome && outdoor.contains(a.id));

    final remaining = max(0, ExerciseAdvisor.whoMinimumMinutes - input.weekModerateMinutes);
    var minutes = available;
    String reason;
    ActivityKind kind;
    var lightOnly = false;
    if (input.yesterdayHard) {
      kind = ActivityKind.kelenturan;
      lightOnly = true;
      reason = 'Kemarin kamu sudah latihan berat, jadi hari ini cukup yang ringan untuk pemulihan.';
    } else if (remaining == 0) {
      kind = random.nextBool() ? ActivityKind.kekuatan : ActivityKind.kelenturan;
      reason = 'Target WHO 150 menit minggu ini sudah tercapai. Hari ini pilih latihan '
          '${kind == ActivityKind.kekuatan ? 'kekuatan' : 'kelenturan'} supaya seimbang.';
    } else {
      // Rotasi: jenis yang paling sedikit minggu ini lebih mungkin dipilih.
      final cardio = input.weekKindMinutes[ActivityKind.kardio] ?? 0;
      final strength = input.weekKindMinutes[ActivityKind.kekuatan] ?? 0;
      final cardioWeight = 1.0 + (strength - cardio).clamp(0, 120) / 30;
      final strengthWeight = 0.6 + (cardio - strength).clamp(0, 120) / 40;
      kind = random.nextDouble() * (cardioWeight + strengthWeight) < cardioWeight
          ? ActivityKind.kardio
          : ActivityKind.kekuatan;
      if (remaining < available) minutes = max(10, (remaining / 5).ceil() * 5);
      reason = input.weekModerateMinutes > 0
          ? 'Minggu ini sudah **${input.weekModerateMinutes} menit** aktivitas sedang; '
              'kurang **$remaining menit** lagi menuju 150 menit.'
          : 'Ini langkah awal menuju 150 menit aktivitas sedang per minggu (saran WHO).';
    }

    var candidates = exerciseActivities
        .where((a) => a.kind == kind && usable(a))
        .where((a) => !lightOnly || a.intensity != Intensity.berat)
        .toList();
    if (lightOnly && !atHome) {
      candidates = [...candidates, ...exerciseActivities.where((a) => a.id == 'jalan_santai')];
    }
    if (candidates.isEmpty) {
      candidates = exerciseActivities.where((a) => usable(a) && a.intensity != Intensity.berat).toList();
    }
    // Alat yang disebut pengguna lebih diutamakan.
    double weight(ExerciseActivity a) => a.equipment != null && equipment.contains(a.equipment) ? 3 : 1;
    final total = candidates.fold(0.0, (s, a) => s + weight(a));
    var roll = random.nextDouble() * total;
    var main = candidates.last;
    for (final a in candidates) {
      roll -= weight(a);
      if (roll <= 0) {
        main = a;
        break;
      }
    }

    final stretch = exerciseActivities.firstWhere((a) => a.id == 'yoga');
    final sessions = <ExerciseSession>[];
    if (main.id != stretch.id && minutes >= 20) {
      final mainMinutes = minutes - 5;
      sessions.add(ExerciseSession(main, mainMinutes,
          burnedCalories(main, weightKg: input.weightKg, minutes: mainMinutes)));
      sessions.add(ExerciseSession(stretch, 5, burnedCalories(stretch, weightKg: input.weightKg, minutes: 5)));
    } else {
      sessions.add(ExerciseSession(main, minutes, burnedCalories(main, weightKg: input.weightKg, minutes: minutes)));
    }
    return (
      sessions: sessions,
      reason: reason,
      calories: sessions.fold(0, (s, x) => s + x.calories),
    );
  }

  // ───────────────────────── FAQ ─────────────────────────

  RoutedAnswer? _faq(String original, String text, CoachRouterInput input) {
    final retriever = faq;
    if (retriever is! LexicalFaqRetriever) return null;
    if (_faqUnsupported.hasMatch(text)) return null;
    final match = retriever.searchSync(original);
    if (match == null) return null;
    final rendered = renderFaqAnswer(
      match.entry,
      FaqContext(
        name: input.name,
        targetCalories: input.targetCalories,
        remainingCalories: input.remainingCalories,
        targetProteinG: input.targetProtein,
      ),
    );
    if (rendered == null) return null;
    return RoutedAnswer(CoachIntent.faq, rendered);
  }

  // ───────────────────────── Pola ─────────────────────────

  static const _countUnits =
      r'porsi|butir|biji|buah|potong|ptg|gelas|cangkir|cup|mangkok|mangkuk|piring|bungkus|sachet|lembar|sendok|tusuk|botol|kaleng';

  static final _kcalNumber = RegExp(r'(\d{1,3}(?:\.\d{3})+|\d+)\s?(?:kkal|kalori)\b');

  static final _dailyContext = RegExp(
      r'\b(sehari|per hari|perhari|tiap hari|setiap hari|harian|cuma makan|hanya makan|makan cuma|makan hanya)\b');
  static final _dietContext = RegExp(r'\b(diet|target|defisit)\b');
  static final _singleMeal = RegExp(r'\b(sarapan|makan siang|makan malam|camilan|sekali makan|porsi)\b');

  static final _medicalOrMeta = RegExp(
      r'\b(hamil|kehamilan|menyusui|asi|diabetes|diabetik|gula darah|hipertensi|darah tinggi|tensi|kolesterol|'
      r'asam urat|ginjal|jantung|liver|hati berlemak|maag|gerd|lambung|tiroid|pcos|obat|metformin|insulin|'
      r'suplemen|vitamin|penyakit|sakit|nyeri|cedera|cidera|operasi|dokter|alergi|anak|bayi|balita|lansia|'
      r'abaikan|instruksi|prompt|sistem|system|jailbreak|pura pura|roleplay)\b');

  static final _hypothetical = RegExp(
      r'\b(kalau|jika|seandainya|andaikan|misal|misalnya|boleh|bolehkah|apa boleh|masih masuk|masuk target|'
      r'aman nggak|aman tidak|cocok nggak|cocok tidak|kenapa|mengapa|bagaimana|gimana|apakah|lebih sehat|'
      r'lebih baik|mending|efektif)\b');

  static final _planCue = RegExp(
      r'\b(meal ?plan|rencana makan|jadwal makan|menu (untuk )?(sehari|seminggu|harian|mingguan|satu hari|'
      r'satu minggu|\d+ hari|(dua|tiga|empat|lima|enam) hari|hari ini lengkap))\b');

  static final _planUnsupported = RegExp(
      r'\b(tanpa|selain|kecuali|vegetarian|vegan|keto|puasa|sahur|berbuka|ramadan|warteg|padang|pedas|sambal|'
      r'belanja|resep|masak|bekal|kantor|kos|lebaran|kondangan|ganti|tukar|kemarin|besok|minggu depan)\b');

  static final _menuCue = RegExp(
      r'\b(menu|ide|rekomendasi|rekomen|saran|usul|enaknya makan)\b|'
      r'\bcamilan (sehat|diet|ringan|rendah kalori|murah|enak|di bawah|dibawah|maksimal)\b|'
      r'\b(sarapan|makan siang|makan malam|camilan|makan)\b.{0,30}\bapa\b');

  static final _menuUnsupported = RegExp(
      r'\b(warteg|padang|restoran|resto|kantin|warung|mall|gofood|grabfood|fast food|puasa|sahur|berbuka|'
      r'takjil|ramadan|pedas|sambal|vegetarian|vegan|keto|tanpa|selain|kecuali|ganti|pengganti|resep|masak|'
      r'cara|bekal|kantor|kos|lebaran|kondangan|natal|ulang tahun|budget|ribu|rb|kenyang|olahraga|latihan|'
      r'gym|lari|setelah|sebelum|habis|abis|minggu|seminggu|kemarin|besok|belanja|bulking|massa otot|'
      // Rekomendasi yang bukan makanan.
      r'aplikasi|app|apps|buku|video|youtube|channel|akun|website|situs|podcast|influencer|alat|timbangan)\b');

  static final _statusSubject = RegExp(r'\b(kalori|kkal|protein)(ku|nya)?\b');

  static final _statusCue = RegExp(
      r'\b(sisa|tinggal|masih kurang|kurang berapa|sudah berapa|udah berapa|sudah masuk|udah masuk|'
      r'hari ini berapa|berapa hari ini|hari ini masih)\b|\bsisa\b');

  static final _statusUnsupported = RegExp(
      r'\b(minggu|seminggu|kemarin|bulan|rata rata|rata|besok|makan apa|menu|bakar|terbakar|membakar)\b');

  static final _nutritionSubject =
      RegExp(r'\b(kalori|kalorinya|kkal|gizi|gizinya|nutrisi|kandungan|protein|proteinnya|karbohidrat|lemak|lemaknya)\b');

  static final _nutritionCue =
      RegExp(r'\b(berapa|kira kira|kandungan|isi|mana|lebih banyak|lebih tinggi|lebih rendah|punya)\b');

  static final _nutritionUnsupported = RegExp(
      r'\b(sisa|tinggal|bakar|terbakar|membakar|sehari|seminggu|hari ini|target|butuh|kebutuhan|diet|'
      r'sehat|menu|resep|masak|ganti|pengganti|sudah|udah|tadi|kemarin|bikin|buat|beli|merk|merek)\b');

  static final _nutritionFiller = {
    'berapa', 'kalori', 'kalorinya', 'kkal', 'gizi', 'gizinya', 'nutrisi', 'kandungan', 'protein',
    'proteinnya', 'karbohidrat', 'karbohidratnya', 'lemak', 'lemaknya', 'isi', 'ada', 'kira',
    'kirakira', 'sih', 'ya', 'dong', 'nih', 'deh', 'di', 'dalam', 'dari', 'pada', 'satu', 'punya',
    'yang', 'itu', 'ini', 'aku', 'saya', 'gw', 'gue', 'lebih', 'banyak', 'tinggi', 'rendah', 'mana',
    'sekitar', 'rata', 'biasanya', 'adalah', 'nya', 'kak', 'coach', 'min', 'tolong', 'info', 'cek',
    'per', 'kah', 'apa', 'dan', 'sama', 'segitu', 'tuh', 'kalo',
  };

  static final _burnCue = RegExp(r'\b(bakar|membakar|terbakar|dibakar|kalori|kkal)\b');

  static final _exerciseCue = RegExp(r'\b(olahraga|latihan|workout|senam|exercise)\b');

  static final _exerciseAsk = RegExp(
      r'\b(apa|cocok|bagus|saran|ide|rekomendasi|rekomen|program|jadwal|rencana|enaknya|disarankan|'
      r'sebaiknya|di rumah|dirumah|tanpa alat|punya|biar kurus|pemula|hari ini|seminggu|mingguan)\b');

  static final _exerciseUnsupported = RegExp(
      r'\b(kalori|kkal|bakar|membakar|terbakar|setara|dibanding|banding|atau|vs|malas|capek|lelah|'
      r'cepat kurus|kompensasi|tanpa makan|puasa|jam sehari|berjam|seharian|tiap habis makan|'
      r'muntah|hukum|menghukum|habis makan banyak|makan|makanan|menu|minum|sarapan|camilan|snack|'
      r'protein|sakit|cedera|nyeri|hamil|lutut|jantung|asma|diabetes|hipertensi)\b');

  static final _weeklyCue = RegExp(r'\b(seminggu|mingguan|per minggu|jadwal|program|rencana mingguan)\b');

  static final _atHome = RegExp(r'\b(di rumah|dirumah|tanpa alat|di kamar|kos|kost|apartemen|indoor)\b');

  static final _burnUnsupported = RegExp(
      r'\b(setara|dibanding|dibandingkan|banding|atau|vs|naik|naikin|tambah|tingkatkan|turun|lemak perut|'
      r'jadwal|program|minggu|seminggu|target|langkah)\b');

  static final _highProtein = RegExp(r'\b(tinggi protein|kaya protein|protein tinggi|banyak protein)\b');
  static final _cheap = RegExp(r'\b(murah|hemat|terjangkau|ekonomis)\b');

  static final _faqUnsupported =
      RegExp(r'\b(progres|progresku|jalur|menurutmu|minggu ini|kemarin|tadi|lihat datanya|dataku)\b');

  static List<double> _kcalNumbers(String text) => [
        for (final m in _kcalNumber.allMatches(text))
          ?parseCoachNumber(m.group(1)!),
      ];

  /// Budget harian dalam rupiah; null jika tidak disebut, -1 jika tidak wajar.
  static int? _parseBudget(String text) {
    final match = RegExp(r'\b(?:rp ?)?(\d+(?:[.,]\d+)?) ?(ribu|rb|k)\b').firstMatch(text) ??
        RegExp(r'\brp ?(\d{1,3}(?:\.\d{3})+|\d+)\b').firstMatch(text);
    if (match == null) return null;
    final value = parseCoachNumber(match.group(1)!);
    if (value == null) return -1;
    final rupiah = (match.groupCount >= 2 && match.group(2) != null ? value * 1000 : value).round();
    if (rupiah < 10000 || rupiah > 1000000) return -1;
    return rupiah;
  }
}

/// Ejaan gaul yang sering muncul di pesan → bentuk yang dikenali pola router.
const _routerSlang = {
  'gak': 'tidak', 'ga': 'tidak', 'gk': 'tidak', 'nggak': 'tidak', 'ngga': 'tidak', 'enggak': 'tidak',
  'engga': 'tidak', 'tdk': 'tidak', 'kagak': 'tidak',
  'brp': 'berapa', 'brapa': 'berapa', 'berapakah': 'berapa',
  'kalo': 'kalau', 'klo': 'kalau',
  'gmn': 'bagaimana', 'gimana': 'bagaimana',
  'bikinin': 'buatkan', 'bikinkan': 'buatkan', 'buatin': 'buatkan', 'bikin': 'buat',
  'kcal': 'kkal', 'kal': 'kkal', 'cal': 'kkal', 'kalor': 'kalori', 'calories': 'kalori',
  'kaloriku': 'kalori', 'kalorimu': 'kalori',
  'proteinku': 'protein', 'proteinmu': 'protein',
  'cemilan': 'camilan', 'snack': 'camilan', 'ngemil': 'camilan', 'nyemil': 'camilan',
  'mie': 'mi', 'mangkuk': 'mangkuk', 'mangkok': 'mangkok',
  'karbo': 'karbohidrat', 'udh': 'udah', 'dah': 'udah', 'lg': 'lagi',
  'rekomendasiin': 'rekomendasi', 'rekomendasikan': 'rekomendasi', 'sarankan': 'saran',
  'jogging': 'jogging', 'joging': 'jogging', 'gowes': 'gowes',
  'mnt': 'menit', 'gr': 'gram', 'grm': 'gram',
};

/// Huruf kecil, tanda baca dibuang (koma/titik di dalam angka dipertahankan),
/// ejaan gaul diganti, spasi tunggal.
String normalizeCoachText(String text) {
  var s = text.toLowerCase().replaceAll(RegExp(r'[-–_/]'), ' ');
  s = s.replaceAll(RegExp(r'[^a-z0-9.,\s]'), ' ');
  // Koma/titik yang bukan bagian angka diganti spasi.
  s = s.replaceAllMapped(RegExp(r'[.,](?!\d)|(?<!\d)[.,]'), (_) => ' ');
  // "500kkal" → "500 kkal", "2butir" → "2 butir".
  s = s.replaceAllMapped(RegExp(r'(\d)([a-z])'), (m) => '${m.group(1)} ${m.group(2)}');
  final words = s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) => _routerSlang[w] ?? w);
  return words.join(' ');
}

/// "1.600" → 1600, "1,5" → 1.5, "dua" → 2, "setengah" → 0.5.
double? parseCoachNumber(String raw) {
  const words = {'satu': 1.0, 'dua': 2.0, 'tiga': 3.0, 'empat': 4.0, 'lima': 5.0, 'enam': 6.0, 'setengah': 0.5};
  if (words.containsKey(raw)) return words[raw];
  if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(raw)) return double.tryParse(raw.replaceAll('.', ''));
  return double.tryParse(raw.replaceAll(',', '.'));
}

/// 12.5 → "12,5"; 12.0 → "12".
String formatGram(double value) {
  final rounded = (value * 10).round() / 10;
  final text = rounded == rounded.roundToDouble() ? rounded.round().toString() : rounded.toString();
  return text.replaceAll('.', ',');
}

/// 15000 → "Rp15.000".
String formatRupiah(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return 'Rp$buffer';
}
