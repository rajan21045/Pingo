import 'package:flutter_test/flutter_test.dart';
import 'package:pingo/main.dart';

void main() {
  testWidgets('switches between log in and sign up', (tester) async {
    await tester.pumpWidget(const PingoApp());
    expect(find.text('Log in to Pingo'), findsOneWidget);

    await tester.tap(find.text('New here? Create an account'));
    await tester.pump();
    expect(find.text('Create your account'), findsOneWidget);
  });
}