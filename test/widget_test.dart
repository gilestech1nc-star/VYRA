import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vyra/features/auth/auth_screen.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-publishable-key',
    );
  });

  testWidgets('VYRA sign-in screen can switch to account creation', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    expect(find.text('Welcome back.'), findsOneWidget);
    await tester.ensureVisible(find.text('New to VYRA? Create an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New to VYRA? Create an account'));
    await tester.pumpAndSettle();

    expect(find.text('Join your world.'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
  });
}
