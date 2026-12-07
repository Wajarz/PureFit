import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/confirm_delete.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

/// Berat yang dipakai menghitung kalori olahraga: catatan timbangan terakhir,
/// atau berat di profil.
final workoutWeightProvider = Provider<double>((ref) {
  final latest = ref.watch(weightProvider.select((s) => s.currentWeight));
  return latest ?? ref.watch(userProfileProvider.select((p) => p.currentWeightKg));
});

/// Layar Olahraga: buku catatan aktivitas. Saran olahraga ada di AI Coach.
class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key});

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  static const _pageDays = 7;
  int _visibleDays = _pageDays;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workoutProvider);
    final summary = state.weekSummary(DateTime.now());
    final groups = groupWorkoutsByDay(state.logs);
    final visible = groups.take(_visibleDays).toList();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Olahraga')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(workoutProvider.notifier).load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TileTheme.hero(context, _WeekCard(summary: summary)),
            const SizedBox(height: 14),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: () => openWorkoutSheet(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Catat Olahraga', style: TextStyle(fontSize: 16)),
              ),
            ),
            if (state.syncError != null) ...[
              const SizedBox(height: 12),
              Card(
                color: scheme.errorContainer,
                child: ListTile(
                  leading: Icon(Icons.cloud_off_outlined, color: scheme.onErrorContainer),
                  title: Text(
                    state.syncError!,
                    style: TextStyle(fontSize: 12, color: scheme.onErrorContainer),
                  ),
                  trailing: IconButton(
                    tooltip: 'Tutup',
                    icon: Icon(Icons.close, color: scheme.onErrorContainer),
                    onPressed: ref.read(workoutProvider.notifier).dismissSyncError,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            const SectionHeader(title: 'Riwayat Aktivitas'),
            const SizedBox(height: 4),
            if (state.isLoading && groups.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (groups.isEmpty)
              const EmptyState(
                icon: Icons.directions_walk_rounded,
                title: 'Belum ada aktivitas',
                message: 'Catat jalan kaki, sepeda, senam, atau olahraga lain yang sudah kamu lakukan.',
              )
            else ...[
              for (final (day, logs) in visible) _DayGroup(day: day, logs: logs),
              if (groups.length > visible.length)
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _visibleDays += _pageDays),
                    child: const Text('Tampilkan lebih banyak'),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Text(
              'Butuh ide latihan? Tanya "olahraga apa yang cocok 20 menit di rumah?" di AI Coach.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, height: 1.4, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// Buka form catat olahraga (baru, atau [initial] untuk mengedit).
void openWorkoutSheet(BuildContext context, WidgetRef ref, {WorkoutLog? initial}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => WorkoutLogSheet(
      initial: initial,
      weightKg: ref.read(workoutWeightProvider),
      onSave: (log) async {
        final notifier = ref.read(workoutProvider.notifier);
        if (initial == null) {
          await notifier.add(log);
        } else {
          final ok = await notifier.update(log);
          if (!ok && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Perubahan belum tersimpan. Cek koneksi internetmu.')),
            );
            return;
          }
        }
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(initial == null
                ? '${log.activityName} ${log.minutes} menit dicatat (${formatThousands(log.calories)} kkal).'
                : 'Catatan olahraga diperbarui.'),
          ),
        );
      },
    ),
  );
}

Future<void> _confirmAndDelete(BuildContext context, WidgetRef ref, WorkoutLog log) async {
  final ok = await confirmDelete(
    context,
    title: 'Hapus ${log.activityName} ${log.minutes} menit tanggal ${_shortDate(log.loggedAt)}?',
  );
  if (!ok || !context.mounted) return;
  final notifier = ref.read(workoutProvider.notifier);
  await deleteWithUndo<WorkoutLog>(
    context,
    hide: () => notifier.hide(log.id),
    restore: notifier.restore,
    commit: notifier.commitDelete,
  );
}

class _WeekCard extends StatelessWidget {
  final WorkoutWeekSummary summary;

  const _WeekCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = summary.remaining == 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Minggu ini', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _Stat(value: '${summary.minutes}', unit: 'menit')),
                Expanded(child: _Stat(value: formatThousands(summary.calories), unit: 'kkal')),
                Expanded(child: _Stat(value: '${summary.sessions}', unit: 'sesi')),
              ],
            ),
            const SizedBox(height: 14),
            SoftProgressBar(value: summary.progress, color: scheme.primary),
            const SizedBox(height: 8),
            Text(
              done
                  ? 'Target WHO ${WorkoutWeekSummary.target} menit aktivitas sedang tercapai. Keren!'
                  : '${summary.moderateMinutes} dari ${WorkoutWeekSummary.target} menit aktivitas sedang '
                      '(saran WHO). Kurang ${summary.remaining} menit lagi.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String unit;

  const _Stat({required this.value, required this.unit});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: AppTheme.display.copyWith(fontSize: 26, height: 1.1, color: scheme.primary),
        ),
        Text(unit, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ],
    );
  }
}

class _DayGroup extends ConsumerWidget {
  final DateTime day;
  final List<WorkoutLog> logs;

  const _DayGroup({required this.day, required this.logs});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final minutes = logs.fold(0, (s, l) => s + l.minutes);
    final calories = logs.fold(0, (s, l) => s + l.calories);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _dayLabel(day),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    '$minutes menit · ${formatThousands(calories)} kkal',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            for (final log in logs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                onTap: () => openWorkoutSheet(context, ref, initial: log),
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(activityIcon(log.activity), size: 17, color: scheme.onPrimaryContainer),
                ),
                title: Text(log.activityName, style: const TextStyle(fontWeight: FontWeight.w500)),
                subtitle: Text(
                  [
                    _time(log.loggedAt),
                    '${log.minutes} menit',
                    if (log.distanceKm != null) '${_km(log.distanceKm!)} km',
                    if (log.note != null && log.note!.isNotEmpty) log.note!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${formatThousands(log.calories)} kkal',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: scheme.primary),
                    ),
                    IconButton(
                      tooltip: 'Hapus',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () => _confirmAndDelete(context, ref, log),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Form catat/edit olahraga. Kalori dihitung otomatis (MET × berat × durasi)
/// dan boleh diganti.
class WorkoutLogSheet extends StatefulWidget {
  final WorkoutLog? initial;
  final double weightKg;
  final Future<void> Function(WorkoutLog log) onSave;

  const WorkoutLogSheet({
    super.key,
    this.initial,
    required this.weightKg,
    required this.onSave,
  });

  @override
  State<WorkoutLogSheet> createState() => _WorkoutLogSheetState();
}

class _WorkoutLogSheetState extends State<WorkoutLogSheet> {
  late ExerciseActivity _activity;
  late DateTime _when;
  late final TextEditingController _minutes;
  late final TextEditingController _distance;
  late final TextEditingController _calories;
  late final TextEditingController _otherName;
  late final TextEditingController _note;
  bool _caloriesEdited = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _activity = initial?.activity ?? findActivity('jalan_cepat') ?? workoutActivityChoices.first;
    _when = initial?.loggedAt ?? DateTime.now();
    _minutes = TextEditingController(text: initial == null ? '' : '${initial.minutes}');
    _distance = TextEditingController(
        text: initial?.distanceKm == null ? '' : _km(initial!.distanceKm!));
    _calories = TextEditingController(text: initial == null ? '' : '${initial.calories}');
    _otherName = TextEditingController(
        text: initial != null && initial.activityId == otherActivity.id ? initial.activityName : '');
    _note = TextEditingController(text: initial?.note ?? '');
    // Saat mengedit, kalori lama dianggap pilihan pengguna.
    _caloriesEdited = initial != null &&
        initial.calories != burnedCalories(initial.activity, weightKg: widget.weightKg, minutes: initial.minutes);
  }

  @override
  void dispose() {
    _minutes.dispose();
    _distance.dispose();
    _calories.dispose();
    _otherName.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _minutesValue => int.tryParse(_minutes.text.trim());

  int get _autoCalories =>
      burnedCalories(_activity, weightKg: widget.weightKg, minutes: _minutesValue ?? 0);

  void _refreshCalories() {
    if (_caloriesEdited) return;
    final minutes = _minutesValue;
    _calories.text = minutes == null || minutes <= 0 ? '' : '$_autoCalories';
  }

  double? get _distanceValue {
    final text = _distance.text.trim().replaceAll(',', '.');
    return text.isEmpty ? null : double.tryParse(text);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _when.isAfter(now) ? now : _when,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
      helpText: 'Tanggal olahraga',
    );
    if (picked == null || !mounted) return;
    setState(() => _when = DateTime(picked.year, picked.month, picked.day, _when.hour, _when.minute));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (picked == null || !mounted) return;
    setState(() => _when = DateTime(_when.year, _when.month, _when.day, picked.hour, picked.minute));
  }

  Future<void> _submit() async {
    if (_saving) return;
    final minutes = _minutesValue;
    final distanceText = _distance.text.trim();
    final distance = _distanceValue;
    if (distanceText.isNotEmpty && distance == null) {
      setState(() => _error = 'Jarak harus berupa angka.');
      return;
    }
    final caloriesText = _calories.text.trim();
    final calories = caloriesText.isEmpty ? _autoCalories : int.tryParse(caloriesText);
    if (calories == null) {
      setState(() => _error = 'Kalori harus berupa angka bulat.');
      return;
    }
    final check = checkWorkoutInput(
      minutes: minutes,
      distanceKm: distance,
      calories: calories,
      loggedAt: _when,
    );
    if (!check.ok) {
      setState(() => _error = check.error);
      return;
    }
    final isOther = _activity.id == otherActivity.id;
    final otherName = _otherName.text.trim();
    if (isOther && otherName.isEmpty) {
      setState(() => _error = 'Tulis nama aktivitasnya, misalnya "Badminton".');
      return;
    }
    final note = _note.text.trim();
    final log = WorkoutLog(
      id: widget.initial?.id ?? 'new',
      activityId: _activity.id,
      activityName: isOther ? otherName : _activity.name,
      minutes: minutes!,
      distanceKm: distance,
      calories: calories,
      loggedAt: _when,
      note: note.isEmpty ? null : note,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    await widget.onSave(log);
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final minutes = _minutesValue;
    final warning = minutes != null && minutes > WorkoutLimits.warnMinutes && minutes <= WorkoutLimits.maxMinutes
        ? checkWorkoutInput(minutes: minutes, loggedAt: _when).warning
        : null;
    final isToday = DateUtils.isSameDay(_when, DateTime.now());

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.initial == null ? 'Catat Olahraga' : 'Ubah Catatan Olahraga',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _activity.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Jenis aktivitas'),
              items: [
                for (final a in workoutActivityChoices)
                  DropdownMenuItem(
                    value: a.id,
                    child: Row(
                      children: [
                        Icon(activityIcon(a), size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Text(a.name, overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                  ),
              ],
              onChanged: (id) {
                if (id == null) return;
                setState(() {
                  _activity = activityById(id);
                  _refreshCalories();
                });
              },
            ),
            if (_activity.id == otherActivity.id) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _otherName,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Nama aktivitas',
                  hintText: 'Misal: Badminton',
                  counterText: '',
                ),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
              decoration: const InputDecoration(labelText: 'Durasi (menit)', hintText: '30'),
              onChanged: (_) => setState(_refreshCalories),
            ),
            if (warning != null) ...[
              const SizedBox(height: 6),
              Text(warning, style: TextStyle(fontSize: 12, color: scheme.tertiary)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ActionChip(
                    avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(isToday ? 'Hari ini' : _shortDate(_when)),
                    onPressed: _pickDate,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ActionChip(
                    avatar: const Icon(Icons.schedule, size: 16),
                    label: Text(_time(_when)),
                    onPressed: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _distance,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Jarak (km)', hintText: 'Opsional'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _calories,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                    decoration: const InputDecoration(labelText: 'Kalori (kkal)'),
                    onChanged: (text) => setState(() => _caloriesEdited = text.trim().isNotEmpty),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _caloriesEdited
                  ? 'Kalori diisi manual. Kosongkan untuk hitung otomatis.'
                  : 'Kalori otomatis: MET ${_activity.met.toStringAsFixed(1).replaceAll('.', ',')} × '
                      'berat ${widget.weightKg.toStringAsFixed(1).replaceAll('.', ',')} kg × durasi.',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              maxLength: WorkoutLimits.maxNoteLength,
              decoration: const InputDecoration(labelText: 'Catatan', hintText: 'Opsional'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(_error!, style: TextStyle(fontSize: 12, color: scheme.error)),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }
}

IconData activityIcon(ExerciseActivity activity) => switch (activity.id) {
      'jalan_santai' || 'jalan_cepat' => Icons.directions_walk,
      'jogging' => Icons.directions_run,
      'bersepeda_santai' || 'bersepeda' => Icons.directions_bike,
      'renang' => Icons.pool,
      'yoga' => Icons.self_improvement,
      'angkat_beban' || 'latihan_beban_tubuh' => Icons.fitness_center,
      'senam_aerobik' => Icons.sports_gymnastics,
      'lompat_tali' => Icons.sports_handball,
      _ => Icons.sports,
    };

String _km(double km) {
  if (km == km.roundToDouble()) return km.round().toString();
  return km.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '').replaceAll('.', ',');
}

String _time(DateTime t) => '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

String _shortDate(DateTime date) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
  return '${date.day} ${months[date.month - 1]}';
}

String _dayLabel(DateTime day) {
  final today = DateUtils.dateOnly(DateTime.now());
  if (day == today) return 'Hari ini';
  if (day == today.subtract(const Duration(days: 1))) return 'Kemarin';
  return formatLongDate(day);
}
