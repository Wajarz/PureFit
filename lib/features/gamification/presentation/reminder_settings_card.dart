import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/notifications/reminder_provider.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';

/// Pengaturan pengingat check-in di Profil: aktif/nonaktif dan jamnya.
class ReminderSettingsCard extends ConsumerStatefulWidget {
  const ReminderSettingsCard({super.key});

  @override
  ConsumerState<ReminderSettingsCard> createState() => _ReminderSettingsCardState();
}

class _ReminderSettingsCardState extends ConsumerState<ReminderSettingsCard> {
  bool _denied = false;

  bool get _checkedIn => ref.read(gamificationProvider).checkedInToday;

  Future<void> _toggle(bool enabled) async {
    final notifier = ref.read(reminderProvider.notifier);
    await notifier.setEnabled(enabled, checkedInToday: _checkedIn);
    if (mounted) setState(() => _denied = enabled && notifier.permissionDenied);
  }

  Future<void> _pickTime(ReminderSettings settings) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: settings.hour, minute: settings.minute),
      helpText: 'Jam pengingat check-in',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    await ref.read(reminderProvider.notifier).setTime(picked.hour, picked.minute, checkedInToday: _checkedIn);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(reminderProvider);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Pengingat check-in'),
            subtitle: Text(settings.enabled ? 'Setiap hari jam ${settings.timeLabel}' : 'Nonaktif'),
            value: settings.enabled,
            onChanged: _toggle,
          ),
          if (settings.enabled)
            ListTile(
              leading: const Icon(Icons.schedule_rounded),
              title: const Text('Jam pengingat'),
              trailing: Text(settings.timeLabel, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600)),
              onTap: () => _pickTime(settings),
            ),
          if (_denied)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'Izin notifikasi belum diberikan. Aktifkan di pengaturan HP agar pengingat bisa muncul.',
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
