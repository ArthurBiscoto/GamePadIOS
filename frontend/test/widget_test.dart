import 'package:flutter_test/flutter_test.dart';
import 'package:fc_gamepad/main.dart';

void main() {
  testWidgets('app sobe', (tester) async {
    await tester.pumpWidget(const FcGamepadApp());
    expect(find.textContaining('FC Gamepad'), findsWidgets);
  });
}
