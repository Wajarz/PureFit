import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/food_scanner/presentation/food_scan_screen.dart';

void main() {
  test('spreadLabelTops', () {
    expect(spreadLabelTops([10, 18, 200], 500), [10, 34, 200]);
    expect(spreadLabelTops([100, 100, 100], 500), [100, 124, 148]);
    expect(spreadLabelTops([490, 495], 500), [476, 500]);
    expect(spreadLabelTops([200, 10, 18], 500), [200, 10, 34]);
  });
}
