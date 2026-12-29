import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/confirm_delete.dart';
import 'package:purefit/core/widgets/food_photo.dart';
import 'package:purefit/core/utils/weight_prediction.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/domain/weight_input_check.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

class WeightScreen extends ConsumerWidget {
  const WeightScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final intakeHistory =
        ref.watch(intakeHistoryProvider).valueOrNull ?? const <DateTime, int>{};
    final weightState = ref.watch(weightProvider);
    // Grafik dan prediksi: satu berat per hari supaya tren stabil.
    final daily = WeightState(entries: dailyWeights(weightState.entries));
    final currentWeight = weightState.currentWeight ?? profile.currentWeightKg;
    final prediction = _buildPrediction(
      profile: profile,
      intakeHistory: intakeHistory,
      weightState: daily,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Timbang & Prediksi')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'weight-fab',
        onPressed: () => _openInput(context, ref, currentWeight),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Catat timbangan'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          _PredictionCard(
            prediction: prediction,
            targetWeight: profile.targetWeightKg,
            targetWeeks: profile.targetWeeks,
            estimatedWeeks:
                profile.targetWeeksTooShort ? profile.estimatedWeeksToTarget : null,
          ),
          const SizedBox(height: 16),
          _WeightChartCard(
            weightState: daily,
            prediction: prediction,
            currentWeight: currentWeight,
          ),
          const SizedBox(height: 16),
          _WeeklyChangeCard(weeklyChange: prediction.weeklyChange),
          const SizedBox(height: 16),
          _HistoryCard(
            weightState: weightState,
            onDelete: (entry) => _confirmAndDelete(context, ref, entry),
          ),
          const SizedBox(height: 14),
          Text(
            'Prediksi bersifat estimasi, bukan jaminan. Faktor tidur, stres, hormon, dan retensi air dapat memengaruhi berat badan.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Lembar input berat dari tombol "Catat timbangan".
void _openInput(BuildContext context, WidgetRef ref, double currentWeight) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 12),
      child: SingleChildScrollView(
        child: WeightInputCard(
          currentWeight: currentWeight,
          onSaved: (weight, date) {
            Navigator.of(sheetContext).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Berat ${formatKg(weight)} kg berhasil dicatat.')),
            );
          },
        ),
      ),
    ),
  );
}

/// Hapus satu catatan berat: dialog konfirmasi, lalu SnackBar "Batalkan".
Future<void> _confirmAndDelete(BuildContext context, WidgetRef ref, WeightEntry entry) async {
  final ok = await confirmDelete(
    context,
    title: 'Hapus catatan ${formatKg(entry.weightKg)} kg tanggal ${_shortDate(entry.date)}?',
  );
  if (!ok || !context.mounted) return;
  final notifier = ref.read(weightProvider.notifier);
  // Container, bukan ref: "Batalkan" bisa ditekan setelah layar ini ditutup.
  final container = ProviderScope.containerOf(context);
  // Berat profil mengikuti timbangan terbaru yang tersisa, agar BMR/TDEE/target tidak basi.
  void syncProfile() {
    final latest = container.read(weightProvider).currentWeight;
    if (latest != null &&
        (latest - container.read(userProfileProvider).currentWeightKg).abs() > 0.01) {
      container.read(userProfileProvider.notifier).updateCurrentWeight(latest);
    }
  }

  await deleteWithUndo<WeightEntry>(
    context,
    hide: () {
      final removed = notifier.hide(entry.id);
      syncProfile();
      return removed;
    },
    restore: (item) {
      notifier.restore(item);
      syncProfile();
    },
    commit: (item) async {
      await notifier.commitDelete(item);
      syncProfile();
    },
  );
}

String _shortDate(DateTime date) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
  return '${date.day} ${months[date.month - 1]}';
}

/// Perubahan per minggu di atas foto.
class _WeeklyChangeCard extends StatelessWidget {
  final double weeklyChange;

  const _WeeklyChangeCard({required this.weeklyChange});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sign = weeklyChange >= 0.005 ? '+' : '';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: PhotoBackdrop(
        asset: PhotoBackdrop.panggang,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 170),
          alignment: Alignment.centerLeft,
          decoration: PhotoBackdrop.scrim(Alignment.centerLeft, Alignment.centerRight),
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$sign${formatDecimal(weeklyChange.abs() < 0.005 ? 0 : weeklyChange, 2)} kg',
                style: theme.textTheme.displaySmall?.copyWith(color: AppPalette.dark.heroNumber),
              ),
              Text(
                'perkiraan per minggu',
                style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PredictionData {
  final double currentWeight;
  final double adaptiveTdee;
  final double dailyIntake;
  final double weeklyChange;
  final double projectedWeight;
  final double optimist;
  final double conservative;
  final DateTime? targetDate;
  final List<double> predictions;
  final int weeks;
  final bool hasAdaptiveData;
  final int daysNeeded;
  final bool intakeFromLogs;

  const _PredictionData({
    required this.currentWeight,
    required this.adaptiveTdee,
    required this.dailyIntake,
    required this.weeklyChange,
    required this.projectedWeight,
    required this.optimist,
    required this.conservative,
    required this.targetDate,
    required this.predictions,
    required this.weeks,
    required this.hasAdaptiveData,
    required this.daysNeeded,
    required this.intakeFromLogs,
  });
}

_PredictionData _buildPrediction({
  required UserProfile profile,
  required Map<DateTime, int> intakeHistory,
  required WeightState weightState,
}) {
  final currentWeight =
      weightState.currentWeight ?? profile.currentWeightKg;
  final bmr = WeightPredictionModel.calculateBMR(
    weight: currentWeight,
    height: profile.heightCm,
    age: profile.age,
    gender: profile.gender,
  );
  final baseTdee =
      WeightPredictionModel.calculateTDEE(bmr, profile.activityLevel);

  final now = DateTime.now();
  final targetIntake = profile.dailyCalorieTarget.toDouble();
  final reference = WeightPredictionModel.referenceIntake(
    dailyIntake: intakeHistory,
    targetIntake: targetIntake,
    now: now,
  );
  final dailyIntake = reference.kcal;
  final result = WeightPredictionModel.estimateAdaptiveTdee(
    formulaTdee: baseTdee,
    weighIns: [
      for (final e in weightState.entries) (date: e.date, weightKg: e.weightKg),
    ],
    dailyIntake: intakeHistory,
    targetIntake: targetIntake,
    now: now,
  );
  final adaptiveTdee = result.tdee;

  var weeks = profile.targetWeeks;
  weeks = weeks < 2 ? 2 : (weeks > 12 ? 12 : weeks);

  final predictions = WeightPredictionModel.predictWeight(
    currentWeight: currentWeight,
    adaptiveTDEE: adaptiveTdee,
    dailyCaloriesIn: dailyIntake,
    weeks: weeks,
  );

  final weeklyChange = (dailyIntake - adaptiveTdee) * 7 / 7700;
  // predictions berisi satu nilai per hari selama `weeks` minggu.
  // Ambil nilai terakhir agar sesuai dengan judul "Prediksi X Minggu".
  final projectedWeight = predictions.last;

  final optimistic =
      currentWeight + weeklyChange * weeks * 1.10;
  final conservative =
      currentWeight + weeklyChange * weeks * 0.90;

  DateTime? targetDate;
  final difference = profile.targetWeightKg - currentWeight;
  if (weeklyChange.abs() > 0.005) {
    final weeksNeeded = difference / weeklyChange;
    if (weeksNeeded > 0 && weeksNeeded <= 104) {
      targetDate =
          DateTime.now().add(Duration(days: (weeksNeeded * 7).round()));
    }
  }

  return _PredictionData(
    currentWeight: currentWeight,
    adaptiveTdee: adaptiveTdee,
    dailyIntake: dailyIntake,
    weeklyChange: weeklyChange,
    projectedWeight: projectedWeight,
    optimist: optimistic,
    conservative: conservative,
    targetDate: targetDate,
    predictions: predictions,
    weeks: weeks,
    hasAdaptiveData: result.isAdaptive,
    daysNeeded: result.daysNeeded,
    intakeFromLogs: reference.fromLogs,
  );
}

/// Form catat berat: cek input tidak wajar sebelum disimpan, tombol mati
/// selama menyimpan, dan jeda 30 detik jika terlalu sering.
class WeightInputCard extends ConsumerStatefulWidget {
  final double currentWeight;
  final void Function(double weight, DateTime date) onSaved;

  const WeightInputCard({
    super.key,
    required this.currentWeight,
    required this.onSaved,
  });

  @override
  ConsumerState<WeightInputCard> createState() => _WeightInputCardState();
}

class _WeightInputCardState extends ConsumerState<WeightInputCard> {
  late final TextEditingController _controller;
  DateTime _date = DateTime.now();
  String? _error;
  String? _info;
  bool _saving = false;
  DateTime? _cooldownUntil;

  bool get _coolingDown {
    final until = _cooldownUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  @override
  void initState() {
    super.initState();
    _controller =
        TextEditingController(text: formatDecimal(widget.currentWeight, 1));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
      helpText: 'Tanggal timbang',
    );
    if (picked == null || !mounted) return;
    final isToday = DateUtils.isSameDay(picked, now);
    // Hari lain: jam 07.00 (anggap timbang pagi).
    setState(() => _date = isToday ? now : DateTime(picked.year, picked.month, picked.day, 7));
  }

  Future<void> _submit() async {
    if (_saving || _coolingDown) return;
    final value = double.tryParse(_controller.text.trim().replaceAll(',', '.'));
    if (value == null) {
      setState(() {
        _error = 'Masukkan angka yang valid.';
        _info = null;
      });
      return;
    }
    final notifier = ref.read(weightProvider.notifier);
    final entries = ref.read(weightProvider).entries;
    final isToday = DateUtils.isSameDay(_date, DateTime.now());
    final date = isToday ? DateTime.now() : _date;
    final check = checkWeightInput(value, date, entries, recentSaves: notifier.recentSaves);

    switch (check.kind) {
      case WeightCheckKind.outOfRange:
      case WeightCheckKind.futureDate:
        setState(() {
          _error = check.message;
          _info = null;
        });
        return;
      case WeightCheckKind.rateLimited:
        setState(() {
          _error = check.message;
          _info = null;
          _cooldownUntil = DateTime.now().add(WeightRules.cooldown);
        });
        Future<void>.delayed(WeightRules.cooldown, () {
          if (mounted) setState(() => _cooldownUntil = null);
        });
        return;
      case WeightCheckKind.duplicate:
        setState(() {
          _error = null;
          _info = check.message;
        });
        return;
      case WeightCheckKind.tooManyToday:
        final replace = await _ask(
          title: 'Ganti catatan hari itu?',
          message: check.message!,
          cancel: 'Batal',
          confirm: 'Ganti',
        );
        if (!replace || !mounted) return;
        await _save(value, date, replace: check.replaceCandidate);
        return;
      case WeightCheckKind.bigJump:
        final keep = await _ask(
          title: 'Cek lagi angkanya',
          message: check.message!,
          cancel: 'Perbaiki',
          confirm: 'Tetap simpan',
        );
        if (!keep || !mounted) return;
        await _save(value, date);
        return;
      case WeightCheckKind.ok:
        await _save(value, date);
    }
  }

  Future<bool> _ask({
    required String title,
    required String message,
    required String cancel,
    required String confirm,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirm),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _save(double value, DateTime date, {WeightEntry? replace}) async {
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final notifier = ref.read(weightProvider.notifier);
    final rounded = double.parse(value.toStringAsFixed(1));
    if (replace != null) {
      await notifier.replaceEntry(replace, rounded, date: date);
    } else {
      await notifier.addEntry(rounded, date: date);
    }
    notifier.recordSave(DateTime.now());
    // Berat profil hanya diganti jika ini catatan terbaru.
    final latest = ref.read(weightProvider).latest;
    if (latest == null || !latest.date.isAfter(date)) {
      ref.read(userProfileProvider.notifier).updateCurrentWeight(rounded);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onSaved(rounded, date);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = DateUtils.isSameDay(_date, DateTime.now());
    final disabled = _saving || _coolingDown;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.monitor_weight_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Catat Berat Badan',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(isToday ? 'Hari ini' : _shortDate(_date)),
                  onPressed: disabled ? null : _pickDate,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Berat (kg)',
                      hintText: 'Misal: 64,5',
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: disabled ? null : _submit,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Simpan'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(fontSize: 12, color: scheme.error)),
            ],
            if (_info != null) ...[
              const SizedBox(height: 8),
              Text(_info!, style: TextStyle(fontSize: 12, color: scheme.primary)),
            ],
            const SizedBox(height: 8),
            Text(
              'Timbang di waktu yang konsisten, misalnya pagi setelah bangun tidur.',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _PredictionCard extends StatelessWidget {
  final _PredictionData prediction;
  final double targetWeight;
  final int targetWeeks;
  final int? estimatedWeeks;

  const _PredictionCard({
    required this.prediction,
    required this.targetWeight,
    required this.targetWeeks,
    this.estimatedWeeks,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDown = prediction.weeklyChange < 0;
    final stable = prediction.weeklyChange.abs() < 0.005;
    final changeColor = stable
        ? scheme.onSurfaceVariant
        : (isDown ? scheme.primary : scheme.tertiary);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Prediksi ${prediction.weeks} Minggu',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: changeColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        stable
                            ? Icons.trending_flat
                            : (isDown ? Icons.trending_down : Icons.trending_up),
                        size: 14,
                        color: changeColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        stable ? 'Stabil' : '${isDown ? 'Turun' : 'Naik'} ${formatDecimal(prediction.weeklyChange.abs(), 2)} kg/mgg',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: changeColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BigWeight(
                  label: 'Sekarang',
                  value: prediction.currentWeight,
                  color: scheme.onSurface,
                ),
                const SizedBox(width: 12),
                _BigWeight(
                  label: 'Perkiraan',
                  value: prediction.projectedWeight,
                  color: scheme.primary,
                  end: true,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Target ${formatDecimal(targetWeight, 1)} kg dalam $targetWeeks minggu',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (estimatedWeeks != null) ...[
              const SizedBox(height: 4),
              Text(
                'Dengan target kalori harianmu, perkiraannya sekitar $estimatedWeeks minggu. Lebih pelan juga tidak apa-apa dan lebih mudah dijaga.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 14),
            _InfoRow(
              icon: Icons.local_fire_department_outlined,
              label: prediction.hasAdaptiveData ? 'TDEE adaptif' : 'TDEE (rumus)',
              value: '${formatThousands(prediction.adaptiveTdee.round())} kkal',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.restaurant_outlined,
              label: prediction.intakeFromLogs ? 'Rata-rata asupan 14 hari' : 'Asupan acuan (target)',
              value: '${formatThousands(prediction.dailyIntake.round())} kkal',
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.date_range_outlined,
              label: 'Estimasi capai target',
              value: prediction.targetDate == null
                  ? 'Terus catat berat badan'
                  : _formatDate(prediction.targetDate!),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _RangeValue(
                      label: 'Optimis',
                      value: prediction.optimist,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 32,
                    color: scheme.outlineVariant,
                  ),
                  Expanded(
                    child: _RangeValue(
                      label: 'Konservatif',
                      value: prediction.conservative,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              prediction.hasAdaptiveData
                  ? 'TDEE disesuaikan dari perubahan berat dan asupan yang tercatat.'
                  : 'Masih memakai rumus. TDEE adaptif butuh ${prediction.daysNeeded} hari lagi: timbang minimal 4 kali selama minimal 14 hari dan catat makan lengkap minimal 7 hari.',
              style: TextStyle(
                fontSize: 11,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigWeight extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  final bool end;

  const _BigWeight({
    required this.label,
    required this.value,
    required this.color,
    this.end = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${formatDecimal(value, 1)} kg',
              style: AppTheme.display.copyWith(fontSize: 34, height: 1.2, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}

class _RangeValue extends StatelessWidget {
  final String label;
  final double value;

  const _RangeValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          '${formatDecimal(value, 1)} kg',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}

class _WeightChartCard extends StatelessWidget {
  final WeightState weightState;
  final _PredictionData prediction;
  final double currentWeight;

  const _WeightChartCard({
    required this.weightState,
    required this.prediction,
    required this.currentWeight,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final actualSpots = <FlSpot>[];
    final predictionSpots = <FlSpot>[];

    void addPredictionSpots(double startX) {
      predictionSpots.add(FlSpot(startX, currentWeight));
      for (var i = 0; i < prediction.predictions.length; i += 7) {
        predictionSpots.add(
          FlSpot(startX + i + 1, prediction.predictions[i]),
        );
      }
      // Pastikan garis prediksi mencapai hari terakhir, bukan berhenti
      // di titik mingguan terakhir sebelum akhir periode.
      final lastIndex = prediction.predictions.length - 1;
      if (lastIndex >= 0 && lastIndex % 7 != 0) {
        predictionSpots.add(
          FlSpot(startX + lastIndex + 1, prediction.predictions[lastIndex]),
        );
      }
    }

    if (weightState.entries.isEmpty) {
      addPredictionSpots(0);
    } else {
      // Satu titik per hari kalender (timbangan terakhir hari itu), agar tidak ada garis vertikal.
      int dayNo(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
      final firstDay = dayNo(weightState.entries.first.date);
      final perDay = <int, double>{};
      for (final entry in weightState.entries) {
        perDay[dayNo(entry.date)] = entry.weightKg;
      }
      for (final e in perDay.entries) {
        actualSpots.add(FlSpot((e.key - firstDay).toDouble(), e.value));
      }
      addPredictionSpots(actualSpots.last.x);
    }

    final allValues = <double>[
      currentWeight,
      ...prediction.predictions,
      ...actualSpots.map((spot) => spot.y),
    ];
    final minValue = allValues.reduce(math.min);
    final maxValue = allValues.reduce(math.max);
    final range = math.max(maxValue - minValue, 1.0);
    final step = math.max((range / 4).ceilToDouble(), 1.0);
    final minY = (minValue / step).floorToDouble() * step;
    var maxY = (maxValue / step).ceilToDouble() * step;
    if (maxY - minY < step) {
      maxY = minY + step;
    }
    final maxX = predictionSpots.last.x;
    final bottomInterval = math.max((maxX / 4).ceilToDouble(), 1.0);
    final leftInterval = step;

    final bars = <LineChartBarData>[
      LineChartBarData(
        spots: predictionSpots,
        isCurved: true,
        color: scheme.tertiary,
        barWidth: 2.5,
        dashArray: const [6, 4],
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(
          show: true,
          color: scheme.tertiary.withValues(alpha: 0.08),
        ),
      ),
    ];

    if (actualSpots.isNotEmpty) {
      bars.add(
        LineChartBarData(
          spots: actualSpots,
          isCurved: true,
          color: scheme.primary,
          barWidth: 3,
          dotData: const FlDotData(show: true),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                'Tren Berat Badan',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  _LegendDot(color: scheme.primary, label: 'Aktual'),
                  const SizedBox(width: 12),
                  _LegendDot(color: scheme.tertiary, label: 'Prediksi'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 220,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: maxX < 1 ? 1 : maxX,
                  minY: minY,
                  maxY: maxY,
                  lineBarsData: bars,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: leftInterval,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        interval: leftInterval,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            formatDecimal(value, 1),
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        interval: bottomInterval,
                        getTitlesWidget: (value, meta) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'H${value.toInt()}',
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (weightState.entries.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                child: Text(
                  'Garis prediksi dimulai dari berat profilmu. Catat berat badan untuk melihat garis aktual.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final WeightState weightState;
  final ValueChanged<WeightEntry> onDelete;

  const _HistoryCard({
    required this.weightState,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = weightState.entries.reversed.take(5).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Riwayat Timbangan',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            if (entries.isEmpty)
              Text(
                'Belum ada riwayat. Catat berat badan pertamamu di atas.',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              ...entries.map((entry) {
                final index = weightState.entries.indexOf(entry);
                final previous =
                    index > 0 ? weightState.entries[index - 1] : null;
                final delta = previous == null
                    ? null
                    : entry.weightKg - previous.weightKg;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(
                      Icons.monitor_weight_outlined,
                      size: 16,
                      color: scheme.primary,
                    ),
                  ),
                  title: Text(
                    '${formatDecimal(entry.weightKg, 1)} kg',
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    _formatDate(entry.date),
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (delta != null)
                        Text(
                          '${delta > 0 ? '+' : ''}${formatDecimal(delta, 1)} kg',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: delta <= 0
                                ? scheme.primary
                                : scheme.tertiary,
                          ),
                        ),
                      IconButton(
                        onPressed: () => onDelete(entry),
                        tooltip: 'Hapus',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}
