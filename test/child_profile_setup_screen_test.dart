import 'package:calmwatch_app/screens/onboarding/child_profile_setup_screen.dart';
import 'package:calmwatch_app/screens/auth/login_screen.dart';
import 'package:calmwatch_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('keeps login first and runs account, child, then trigger steps', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider(create: (_) => ProfileState())],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );

    expect(find.text('Sign in'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Sign up'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('Create your account'), findsOneWidget);
    await tester.tap(find.text('Continue to child profile'));
    await tester.pumpAndSettle();
    expect(find.text('Complete your name, email, and both password fields to continue.'), findsOneWidget);

    final guardianFields = find.byType(TextField);
    await tester.enterText(guardianFields.at(0), 'Taylor Guardian');
    await tester.enterText(guardianFields.at(1), 'taylor@example.com');
    await tester.enterText(guardianFields.at(2), 'safePass123');
    await tester.enterText(guardianFields.at(3), 'safePass123');
    await tester.tap(find.text('Continue to child profile'));
    await tester.pumpAndSettle();

    expect(find.text('Child profile'), findsOneWidget);
    final childFields = find.byType(TextField);
    await tester.enterText(childFields.at(0), 'Jordan Lee');
    await tester.enterText(childFields.at(1), '7');
    await tester.scrollUntilVisible(
      find.text('Continue to triggers'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Continue to triggers'));
    await tester.pumpAndSettle();

    expect(find.text('What can overwhelm Jordan Lee?'), findsOneWidget);
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('collects a blank child profile before asking about triggers', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider(create: (_) => ProfileState())],
        child: const MaterialApp(home: ChildProfileSetupScreen()),
      ),
    );

    expect(find.text('Child profile'), findsOneWidget);
    expect(find.text('Child name'), findsOneWidget);
    expect(find.text('Diagnosis (optional)'), findsOneWidget);
    expect(find.text('Enter the child\'s name'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Jordan Lee');
    await tester.tap(fields.at(2));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarDatePicker), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '7');

    await tester.scrollUntilVisible(
      find.text('Continue to triggers'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Continue to triggers'));
    await tester.pumpAndSettle();

    expect(find.text('What can overwhelm Jordan Lee?'), findsOneWidget);
  });
}
