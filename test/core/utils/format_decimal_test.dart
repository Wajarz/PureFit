import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/widgets/app_widgets.dart';

void main() {
  test('formatDecimal memakai koma dan pembulatan', () {
    expect(formatDecimal(62, 1), '62,0');
    expect(formatDecimal(24.84, 1), '24,8');
    expect(formatDecimal(0.456, 2), '0,46');
    expect(formatDecimal(-0.3, 1), '-0,3');
  });
}
