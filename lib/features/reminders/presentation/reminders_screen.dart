import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/reminders/domain/reminder_settings.dart';
import 'package:purefit/features/reminders/presentation/reminders_provider.dart';

const _labels = {
  'sarapan': 'Sarapan',
  'makan_siang': 'Makan siang',
  'makan_malam': 'Makan malam',
  'minum': 'Minum (pagi)',
  'minum_sore': 'Minum (sore)',
  'olahraga': 'Olahraga',
  'timbang': 'Timbang',
  'check_in': 'Check-in harian',
};
const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

String _timeText(Reminder r) {
  final t = '${r.hour.toString().padLeft(2, '0')}.${r.minute.toString().padLeft(2, '0')}';
  return r.weekday == null ? t : '${_days[r.weekday! - 1]} $t';
}

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminders = ref.watch(remindersProvider);
    final notifier = ref.read(remindersProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengingat')),
      body: ListView(
        children: [
          for (final r in reminders)
            SwitchListTile(
              value: r.enabled,
              title: Text('${_labels[r.id] ?? r.title} · ${_timeText(r)}'),
              subtitle: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: r.hour, minute: r.minute),
                    );
                    if (t != null) notifier.setTime(r.id, t.hour, t.minute);
                  },
                  child: const Text('Ubah jam'),
                ),
              ),
              onChanged: (on) async {
                final error = await notifier.setEnabled(r.id, on);
                if (error != null && context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(error)));
                }
              },
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Pengingat dikirim sekitar jam yang dipilih (bisa bergeser beberapa menit agar hemat baterai).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
