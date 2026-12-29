import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/profile/data/account_repository.dart';
import 'package:purefit/features/profile/presentation/account_actions.dart';

class _FakeAccountRepository implements AccountRepository {
  _FakeAccountRepository({this.error});
  final Object? error;
  int deleteCalls = 0;

  @override
  Future<Map<String, dynamic>> exportData() async => {};

  @override
  Future<void> deleteAccount() async {
    deleteCalls++;
    if (error != null) throw error!;
  }
}

Future<void> _openDialog(WidgetTester tester, _FakeAccountRepository fake) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [accountRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: Scaffold(body: AccountActions())),
    ),
  );
  await tester.tap(find.text('Hapus akun'));
  await tester.pumpAndSettle();
}

Finder get _confirmButton => find.widgetWithText(FilledButton, 'Hapus akun');

void main() {
  testWidgets('tombol konfirmasi aktif hanya setelah HAPUS diketik', (tester) async {
    await _openDialog(tester, _FakeAccountRepository());
    expect(tester.widget<FilledButton>(_confirmButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'hapus');
    await tester.pump();
    expect(tester.widget<FilledButton>(_confirmButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), ' HAPUS ');
    await tester.pump();
    expect(tester.widget<FilledButton>(_confirmButton).onPressed, isNotNull);
  });

  testWidgets('server belum punya fungsi hapus akun: tampil info, satu panggilan', (tester) async {
    final fake = _FakeAccountRepository(error: const AccountDeletionUnavailable());
    await _openDialog(tester, fake);
    await tester.enterText(find.byType(TextField), 'HAPUS');
    await tester.pump();
    await tester.tap(_confirmButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('belum aktif di server'), findsOneWidget);
    expect(fake.deleteCalls, 1);
  });

  testWidgets('hapus berhasil: tampil pesan sukses', (tester) async {
    await _openDialog(tester, _FakeAccountRepository());
    await tester.enterText(find.byType(TextField), 'HAPUS');
    await tester.pump();
    await tester.tap(_confirmButton);
    await tester.pumpAndSettle();
    expect(find.text('Akunmu sudah dihapus.'), findsOneWidget);
  });
}
