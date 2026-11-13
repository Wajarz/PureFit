import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/main.dart';

void main() {
  testWidgets('PureFit menampilkan dashboard dan navigasi utama',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: PureFitApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PureFit'), findsOneWidget);
    expect(find.text('Ringkasan Hari Ini'), findsOneWidget);
    expect(find.text('Makanan'), findsOneWidget);
    expect(find.text('Olahraga'), findsWidgets);
  });
}
