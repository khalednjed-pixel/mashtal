import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

/// US-37: the English screens show English names in the demo account list.
void main() {
  testWidgets('demo accounts are listed in English on the English sign-in screen', (tester) async {
    await pumpMashtal(tester);
    go(tester, '/login');
    await tester.pumpAndSettle();
    expect(find.text('Al Rawdah Nursery'), findsWidgets);
    expect(find.text('Abdullah Alzarai'), findsOneWidget);
    expect(find.text('مشتل الروضة'), findsNothing);
    expect(find.text('سارة'), findsNothing);
  });

  testWidgets('and in Arabic on the Arabic one', (tester) async {
    await pumpMashtal(tester, lang: 'ar');
    go(tester, '/login');
    await tester.pumpAndSettle();
    expect(find.text('مشتل الروضة'), findsWidgets);
    expect(find.text('Abdullah Alzarai'), findsNothing);
  });
}
