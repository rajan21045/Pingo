import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart';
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

  testWidgets('valid login opens the home screen', (tester) async {
    await tester.pumpWidget(const PingoApp());

    await tester.enterText(find.byKey(const Key('email')), 'alex@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'password');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.text('Available balance'), findsOneWidget);
    expect(find.text('NPR 0.00'), findsOneWidget);
    expect(find.text('No recent activity'), findsOneWidget);
    expect(find.text('Alex'), findsOneWidget);
  });

  testWidgets('user can add money to the balance', (tester) async {
    await tester.pumpWidget(const PingoApp());

    await tester.enterText(find.byKey(const Key('email')), 'alex@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'password');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add income'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('add-money-amount')), '25.50');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('NPR 25.50'), findsOneWidget);
    expect(find.text('Income added'), findsOneWidget);
  });

  testWidgets('user can set a category budget', (tester) async {
    await tester.pumpWidget(const PingoApp());

    await tester.enterText(find.byKey(const Key('email')), 'alex@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'password');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Budget'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('budget-amount')), '500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Budget progress'), findsOneWidget);
    expect(find.textContaining('NPR 0.00 / 500.00'), findsOneWidget);
  });
}
