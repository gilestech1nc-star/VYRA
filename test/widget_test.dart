import 'package:flutter_test/flutter_test.dart';
import 'package:vyra/app/vyra_app.dart';

void main() {
  testWidgets('VYRA opens on Connect and switches between main areas',
      (tester) async {
    await tester.pumpWidget(const VyraApp());

    expect(find.text('VYRA'), findsOneWidget);
    expect(find.text('Your people, your space.'), findsOneWidget);

    await tester.tap(find.text('Learn').last);
    await tester.pumpAndSettle();
    expect(find.text('Learn together.'), findsOneWidget);

    await tester.tap(find.text('Discover').last);
    await tester.pumpAndSettle();
    expect(find.text('Discover something new.'), findsOneWidget);
  });
}
