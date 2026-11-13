import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
          _LiveWorkoutCard(
            state: state,
            onToggle: () {
              final notifier = ref.read(workoutProvider.notifier);
              if (state.isTracking) {
                notifier.stopTracking();
              } else {
                notifier.startTracking(state.activityType);
              }
            },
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
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: CircleAvatar(
                backgroundColor: scheme.primary.withValues(alpha: 0.10),
                child: Icon(Icons.add_task, color: scheme.primary),
              ),
              title: const Text(
                'Tambah Aktivitas Manual',
                style: TextStyle(fontWeight: FontWeight.w700),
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
          _HistoryCard(history: state.history),
          const SizedBox(height: 14),
          Text(
            'Mode demo: jarak dan kalori diestimasi dari durasi serta jenis aktivitas. Integrasi GPS perangkat dapat ditambahkan pada fase berikutnya.',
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

  void _openManualSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return _ManualWorkoutSheet(
          onSave: (type, minutes, distance, calories) {
            ref.read(workoutProvider.notifier).addManualSession(
                  type: type,
                  minutes: minutes,
                  distanceKm: distance,
                  calories: calories,
                );
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Aktivitas manual berhasil dicatat.')),
            );
          },
        );
      },
    );
  }
}

class _LiveWorkoutCard extends StatelessWidget {
  final WorkoutState state;
  final VoidCallback onToggle;

  const _LiveWorkoutCard({required this.state, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onPrimary = scheme.onPrimary;
    final pace = _paceLabel(state);

    return Card(
      color: scheme.primary,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: onPrimary.withValues(alpha: 0.16),
                  child: Icon(_typeIcon(state.activityType), color: onPrimary),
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
                          color: onPrimary.withValues(alpha: 0.75),
                        ),
                      ),
                      Text(
                        _typeLabel(state.activityType),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: onPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.isTracking)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: onPrimary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: onPrimary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'LIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: onPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              _formatDuration(state.duration),
              style: TextStyle(
                fontSize: 40,
                height: 1,
                fontWeight: FontWeight.w800,
                color: onPrimary,
                letterSpacing: 1,
              ),
            ),
            Text(
              state.isTracking
                  ? 'Sedang merekam aktivitas...'
                  : 'Tekan mulai untuk memulai sesi.',
              style: TextStyle(
                fontSize: 12,
                color: onPrimary.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _LiveStat(
                    label: 'Jarak',
                    value: '${state.distance.toStringAsFixed(2)} km',
                  ),
                ),
                Expanded(
                  child: _LiveStat(
                    label: 'Kalori',
                    value: '${state.caloriesBurned.round()} kcal',
                  ),
                ),
                Expanded(
                  child: _LiveStat(
                    label: state.activityType == 'cycling' ? 'Kecepatan' : 'Pace',
                    value: pace,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onToggle,
                style: FilledButton.styleFrom(
                  backgroundColor: onPrimary,
                  foregroundColor: scheme.primary,
                ),
                icon: Icon(
                  state.isTracking ? Icons.stop_circle_outlined : Icons.play_arrow,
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
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: onPrimary.withValues(alpha: 0.70),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: onPrimary,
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
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _types.map((type) {
                return ChoiceChip(
                  avatar: Icon(_typeIcon(type), size: 16),
                  label: Text(_typeLabel(type)),
                  selected: state.activityType == type,
                  onSelected: state.isTracking ? null : (_) => onSelect(type),
                );
              }).toList(),
            ),
            if (state.isTracking) ...[
              const SizedBox(height: 8),
              Text(
                'Hentikan sesi untuk mengganti jenis aktivitas.',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final List<WorkoutSession> history;

  const _HistoryCard({required this.history});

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
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            if (sessions.isEmpty)
              Text(
                'Belum ada aktivitas. Mulai sesi pertamamu hari ini.',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              ...sessions.map((session) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: scheme.primary.withValues(alpha: 0.10),
                    child: Icon(
                      _typeIcon(session.type),
                      size: 17,
                      color: scheme.primary,
                    ),
                  ),
                  title: Text(
                    _typeLabel(session.type),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${_formatDate(session.date)} · ${session.durationMinutes.round()} menit · ${session.distanceKm.toStringAsFixed(2)} km',
                    style: const TextStyle(fontSize: 10),
                  ),
                  trailing: Text(
                    '${session.calories.round()} kcal',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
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
  final void Function(
    String type,
    double minutes,
    double distance,
    double calories,
  ) onSave;

  const _ManualWorkoutSheet({required this.onSave});

  @override
  State<_ManualWorkoutSheet> createState() => _ManualWorkoutSheetState();
}

class _ManualWorkoutSheetState extends State<_ManualWorkoutSheet> {
  static const _types = ['running', 'walking', 'cycling', 'gym'];

  late String _type;
  late final TextEditingController _minutesController;
  late final TextEditingController _distanceController;
  late final TextEditingController _caloriesController;
  String? _error;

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

  void _submit() {
    final minutes =
        double.tryParse(_minutesController.text.replaceAll(',', '.'));
    if (minutes == null || minutes <= 0) {
      setState(() => _error = 'Durasi harus lebih dari 0 menit.');
      return;
    }
    final distance =
        double.tryParse(_distanceController.text.replaceAll(',', '.')) ?? 0;
    final calories =
        double.tryParse(_caloriesController.text.replaceAll(',', '.')) ?? 0;
    widget.onSave(_type, minutes, distance, calories);
    Navigator.of(context).pop();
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
            const Text(
              'Aktivitas Manual',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: _types.map((type) {
                return ChoiceChip(
                  avatar: Icon(_typeIcon(type), size: 16),
                  label: Text(_typeLabel(type)),
                  selected: _type == type,
                  onSelected: (_) => setState(() => _type = type),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _minutesController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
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
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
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

String _typeLabel(String type) {
  switch (type) {
    case 'running':
      return 'Lari';
    case 'walking':
      return 'Jalan';
    case 'cycling':
      return 'Sepeda';
    case 'gym':
    default:
      return 'Gym';
  }
}

IconData _typeIcon(String type) {
  switch (type) {
    case 'running':
      return Icons.directions_run;
    case 'walking':
      return Icons.directions_walk;
    case 'cycling':
      return Icons.directions_bike;
    case 'gym':
    default:
      return Icons.fitness_center;
  }
}

String _formatDuration(double minutes) {
  final totalSeconds = (minutes * 60).round();
  final hours = totalSeconds ~/ 3600;
  final mins = (totalSeconds % 3600) ~/ 60;
  final secs = totalSeconds % 60;
  final mm = mins.toString().padLeft(2, '0');
  final ss = secs.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
  }
  return '$mm:$ss';
}

String _paceLabel(WorkoutState state) {
  if (state.duration <= 0 || state.distance <= 0) {
    return state.activityType == 'cycling' ? '0.0 km/j' : '--:--';
  }
  if (state.activityType == 'cycling') {
    final speed = state.distance / (state.duration / 60);
    return '${speed.toStringAsFixed(1)} km/j';
  }
  final pace = state.duration / state.distance;
  final mins = pace.floor();
  final secs = ((pace - mins) * 60).round();
  return "$mins'${secs.toString().padLeft(2, '0')}\"/km";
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
