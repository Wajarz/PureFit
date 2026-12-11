import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/workout_tracker/domain/gps_track.dart';
import 'package:purefit/features/workout_tracker/domain/workout_stats.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_detail_sheet.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workoutProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Olahraga')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TileTheme.hero(
            context,
            _LiveWorkoutCard(
              state: state,
              points: ref.read(workoutProvider.notifier).livePoints,
              onToggle: () async {
                final notifier = ref.read(workoutProvider.notifier);
                if (state.isTracking) {
                  _stopAndAsk(context, notifier);
                } else {
                  final message = await notifier.startTracking(
                    state.activityType,
                  );
                  if (message != null && context.mounted) {
                    final settings = message.startsWith('Izin lokasi ditolak');
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(message),
                        action: settings
                            ? SnackBarAction(
                                label: 'Pengaturan',
                                onPressed: Geolocator.openAppSettings,
                              )
                            : null,
                      ),
                    );
                  }
                }
              },
            ),
          ),
          const SizedBox(height: 16),
          _ActivityPicker(
            state: state,
            onSelect: (type) =>
                ref.read(workoutProvider.notifier).setActivityType(type),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(Icons.add_task, color: scheme.primary),
              ),
              title: const Text(
                'Tambah Aktivitas Manual',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text(
                'Gym, yoga, renang, atau aktivitas non-GPS lainnya.',
                style: TextStyle(fontSize: 11),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openManualSheet(context, ref),
            ),
          ),
          const SizedBox(height: 16),
          _StatsCard(history: state.history),
          const SizedBox(height: 16),
          _HistoryCard(
            history: state.history,
            onDelete: (session) => _confirmDelete(context, ref, session),
          ),
          const SizedBox(height: 14),
          Text(
            'Lari, jalan dan sepeda direkam dengan GPS. Jenis lain dihitung dari durasi.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _stopAndAsk(
    BuildContext context,
    WorkoutNotifier notifier,
  ) async {
    final draft = notifier.stopTracking();
    final error = validateWorkout(
      minutes: draft.durationMinutes,
      distanceKm: draft.distanceKm,
    );
    final save = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Simpan sesi?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              error ??
                  '${typeLabel(draft.type)} · ${draft.durationMinutes.round()} menit · ${formatDecimal(draft.distanceKm, 2)} km · ${draft.calories.round()} kkal',
            ),
            if (error == null) ...[
              const SizedBox(height: 8),
              Text(
                draft.source == 'gps' && draft.distanceKm == 0
                    ? 'GPS belum menerima lokasi, jadi jarak 0 km.'
                    : draft.source == 'gps'
                    ? 'Jarak dari GPS. Kalori diperkirakan dari durasi dan berat badanmu.'
                    : 'Mode demo: jarak dan kalori diperkirakan dari durasi.',
                style: TextStyle(fontSize: 11),
              ),
            ],
          ],
        ),
        actions: error != null
            ? [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Tutup'),
                ),
              ]
            : [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Buang'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Simpan'),
                ),
              ],
      ),
    );
    if (save == true) {
      final ok = await notifier.saveSession(draft);
      notifier.resetSummary();
      if (context.mounted) _showSaved(context, ok);
    } else {
      notifier.resetSummary();
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    WorkoutSession session,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus aktivitas?'),
        content: Text(
          '${typeLabel(session.type)} · ${session.durationMinutes.round()} menit akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref.read(workoutProvider.notifier).removeSession(session.id);
    }
  }

  void _showSaved(BuildContext context, bool ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Aktivitas berhasil dicatat.'
              : 'Aktivitas dicatat di perangkat, tapi belum tersimpan ke server.',
        ),
      ),
    );
  }

  Future<void> _openManualSheet(BuildContext context, WidgetRef ref) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return _ManualWorkoutSheet(
          onSave: (type, minutes, distance, calories) => ref
              .read(workoutProvider.notifier)
              .addManualSession(
                type: type,
                minutes: minutes,
                distanceKm: distance,
                calories: calories,
              ),
        );
      },
    );
    if (ok != null && context.mounted) _showSaved(context, ok);
  }
}

class _LiveWorkoutCard extends StatelessWidget {
  final WorkoutState state;
  final List<TrackPoint> points;
  final VoidCallback onToggle;

  const _LiveWorkoutCard({
    required this.state,
    required this.points,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onSurface = scheme.onSurface;
    final pace = _paceLabel(state);

    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: scheme.surface,
                  child: Icon(typeIcon(state.activityType), color: onSurface),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.isTracking ? 'Sesi Aktif' : 'Siap Bergerak',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        typeLabel(state.activityType),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.isTracking)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: onSurface,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'LIVE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              formatDuration(state.duration),
              style: AppTheme.display.copyWith(
                fontSize: 40,
                height: 1,
                color: onSurface,
                // Lebar angka sama: timer tidak bergeser tiap detik.
                fontFeatures: const [
                  FontFeature.liningFigures(),
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            Builder(
              builder: (context) {
                final scheme = Theme.of(context).colorScheme;
                final gpsMessage = state.isTracking ? state.gpsMessage : null;
                return Text(
                  gpsMessage ??
                      (state.isTracking
                          ? 'Sedang merekam aktivitas...'
                          : 'Tekan mulai untuk memulai sesi.'),
                  style: TextStyle(
                    fontSize: 12,
                    color: gpsMessage != null
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _LiveStat(
                    label: 'Jarak',
                    value: '${formatDecimal(state.distance, 2)} km',
                  ),
                ),
                Expanded(
                  child: _LiveStat(
                    label: 'Kalori',
                    value: '${state.caloriesBurned.round()} kkal',
                  ),
                ),
                Expanded(
                  child: _LiveStat(
                    label: state.activityType == 'cycling'
                        ? 'Kecepatan'
                        : 'Pace',
                    value: pace,
                  ),
                ),
              ],
            ),
            if (state.isTracking && points.isNotEmpty) ...[
              const SizedBox(height: 18),
              LiveRouteMap(points: points),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onToggle,
                icon: Icon(
                  state.isTracking
                      ? Icons.stop_circle_outlined
                      : Icons.play_arrow,
                ),
                label: Text(state.isTracking ? 'Stop Sesi' : 'Mulai Sesi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveStat extends StatelessWidget {
  final String label;
  final String value;

  const _LiveStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: onSurface,
          ),
        ),
      ],
    );
  }
}

class _ActivityPicker extends StatelessWidget {
  final WorkoutState state;
  final ValueChanged<String> onSelect;

  const _ActivityPicker({required this.state, required this.onSelect});

  static const _types = ['running', 'walking', 'cycling', 'gym'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Jenis Aktivitas',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _types.map((type) {
                return ChoiceChip(
                  avatar: Icon(typeIcon(type), size: 16),
                  label: Text(typeLabel(type)),
                  selected: state.activityType == type,
                  showCheckmark: false,
                  onSelected: state.isTracking ? null : (_) => onSelect(type),
                );
              }).toList(),
            ),
            if (state.isTracking) ...[
              const SizedBox(height: 8),
              Text(
                'Hentikan sesi untuk mengganti jenis aktivitas.',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  final List<WorkoutSession> history;
  const _StatsCard({required this.history});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final week = weekStart(now);
    final month = monthStart(now);
    final rec = records(history);
    final recLines = <String>[
      for (final t in const ['running', 'walking', 'cycling'])
        if (rec.longestKm[t] != null)
          '${typeLabel(t)} terjauh: ${formatDecimal(rec.longestKm[t]!, 2)} km',
      for (final t in const ['running', 'walking'])
        if (rec.bestPace[t] != null)
          '${typeLabel(t)} tercepat: ${paceText(t, 1, rec.bestPace[t]!)}',
      if (rec.fastestKmSeconds != null)
        'Km tercepat (lari): ${formatSplit(rec.fastestKmSeconds!)}',
    ];
    final small = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);

    Widget row(String label, WorkoutTotals t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          SizedBox(width: 90, child: Text(label, style: small)),
          Expanded(
            child: Text(
              '${t.sessions} sesi${t.km > 0 ? ' · ${formatDecimal(t.km, 1)} km' : ''} · ${t.minutes.round()} menit · ${t.kcal.round()} kkal',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Statistik',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            row(
              'Minggu ini',
              totals(history, week, DateTime(week.year, week.month, week.day + 7)),
            ),
            row(
              'Bulan ini',
              totals(history, month, DateTime(month.year, month.month + 1)),
            ),
            const SizedBox(height: 12),
            const Text(
              'Rekor (GPS)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            if (rec.isEmpty)
              Text(
                'Rekor muncul setelah sesi lari, jalan atau sepeda dengan GPS.',
                style: small,
              )
            else
              for (final line in recLines)
                Text(line, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final List<WorkoutSession> history;
  final ValueChanged<WorkoutSession> onDelete;

  const _HistoryCard({required this.history, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sessions = history.reversed.take(8).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Riwayat Aktivitas',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            if (sessions.isEmpty)
              Text(
                'Belum ada aktivitas. Mulai sesi pertamamu hari ini.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              )
            else
              ...sessions.map((session) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onTap: () => showWorkoutDetail(context, session),
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(
                      typeIcon(session.type),
                      size: 17,
                      color: scheme.primary,
                    ),
                  ),
                  title: Text(
                    typeLabel(session.type),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    '${formatDate(session.date)} · ${session.durationMinutes.round()} menit${session.distanceKm > 0 ? ' · ${formatDecimal(session.distanceKm, 2)} km' : ''}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${session.calories.round()} kkal',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: scheme.primary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Hapus aktivitas',
                        onPressed: () => onDelete(session),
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

class _ManualWorkoutSheet extends StatefulWidget {
  final Future<bool> Function(
    String type,
    double minutes,
    double distance,
    double calories,
  )
  onSave;

  const _ManualWorkoutSheet({required this.onSave});

  @override
  State<_ManualWorkoutSheet> createState() => _ManualWorkoutSheetState();
}

class _ManualWorkoutSheetState extends State<_ManualWorkoutSheet> {
  static const _types = ['running', 'walking', 'cycling', 'gym', 'yoga', 'swimming'];

  late String _type;
  late final TextEditingController _minutesController;
  late final TextEditingController _distanceController;
  late final TextEditingController _caloriesController;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _type = 'gym';
    _minutesController = TextEditingController();
    _distanceController = TextEditingController();
    _caloriesController = TextEditingController();
  }

  @override
  void dispose() {
    _minutesController.dispose();
    _distanceController.dispose();
    _caloriesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final minutes = double.tryParse(
      _minutesController.text.replaceAll(',', '.'),
    );
    if (minutes == null) {
      setState(() => _error = 'Isi durasi dalam menit.');
      return;
    }
    final distance =
        double.tryParse(_distanceController.text.replaceAll(',', '.')) ?? 0;
    final calories =
        double.tryParse(_caloriesController.text.replaceAll(',', '.')) ?? 0;
    final error = validateWorkout(
      minutes: minutes,
      distanceKm: distance,
      calories: calories,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _saving = true; // cegah simpan ganda saat menunggu server
    final ok = await widget.onSave(_type, minutes, distance, calories);
    if (mounted) Navigator.of(context).pop(ok);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aktivitas Manual',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: _types.map((type) {
                return ChoiceChip(
                  avatar: Icon(typeIcon(type), size: 16),
                  label: Text(typeLabel(type)),
                  selected: _type == type,
                  onSelected: (_) => setState(() => _type = type),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _minutesController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Durasi (menit)',
                hintText: '30',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _distanceController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Jarak (km)',
                      hintText: '0',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _caloriesController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Kalori (opsional)',
                      hintText: 'Otomatis',
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan Aktivitas'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _paceLabel(WorkoutState state) {
  if (state.duration <= 0 || state.distance <= 0) {
    return state.activityType == 'cycling' ? '0.0 km/j' : '--:--';
  }
  return paceText(state.activityType, state.distance, state.duration);
}
