import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/storage/local_json_store.dart';
import 'package:purefit/features/reminders/data/reminder_scheduler.dart';
import 'package:purefit/features/reminders/presentation/reminders_screen.dart';

void main() {
  testWidgets('7 tile dan toggle menyalakan switch', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        localJsonStoreProvider.overrideWithValue(InMemoryLocalJsonStore()),
        reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
      ],
      child: const MaterialApp(home: RemindersScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNWidgets(7));
    expect(find.text('Sarapan · 07.00'), findsOneWidget);
    expect(find.text('Timbang · Senin 07.00'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
  });
}
