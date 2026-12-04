import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/models/models.dart';
import 'package:mashtal/state/app_state.dart';

import 'app_harness.dart';

/// US-13 AC-02: when the admin changes a price range, accepted bookings keep
/// the price agreed at acceptance.
void main() {
  Future<void> signInAs(WidgetTester tester, AppState app, String phone) async {
    if (app.user != null) {
      await tester.runAsync(() => app.backend.signOut());
      await tester.pumpAndSettle();
    }
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, phone);
  }

  testWidgets('AC-02 a range change does not change an accepted booking\'s price; new answers use the new range', (tester) async {
    final app = await pumpMashtal(tester);
    await signInAs(tester, app, '0500000005');
    late Booking first;
    late Booking second;
    late GardenPlant g;
    await tester.runAsync(() async {
      g = await app.backend.addToGarden('p04');
      Future<Booking> ask() => app.backend.requestProfessional(
            professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id,
            day: DateTime.now().add(const Duration(days: 3)), slot: VisitSlot.morning,
          );
      first = await ask();
      second = await ask();
    });

    // pr1 accepts the first at 300 SAR while pruning is 150–400.
    await signInAs(tester, app, '0500000004');
    await tester.runAsync(() => app.backend.acceptBooking(first.id, 300));

    // The admin lowers pruning to 100–200 on the Professionals tab.
    await signInAs(tester, app, '0500000001');
    go(tester, '/admin/professionals');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('range-pruning')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('range-pruning')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('rangeMin')), '100');
    await tester.enterText(find.byKey(const Key('rangeMax')), '200');
    await tester.tap(find.byKey(const Key('saveRange')));
    await tester.pumpAndSettle();
    expect(app.backend.priceRanges.firstWhere((r) => r.service == ServiceType.pruning).max, 200);

    // The customer still sees the agreed 300.
    await signInAs(tester, app, '0500000005');
    go(tester, '/bookings');
    await tester.pumpAndSettle();
    final agreed = tester.widget<Text>(find.byKey(Key('agreedPrice-${first.id}'))).data!;
    expect(agreed, contains('300'));
    expect(app.backend.bookings.firstWhere((b) => b.id == first.id).price, 300);

    // So does the professional; the open request must now use the new range.
    await signInAs(tester, app, '0500000004');
    go(tester, '/pro/jobs');
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(Key('agreedPrice-${first.id}'))).data!, contains('300'));
    await tester.ensureVisible(find.byKey(Key('acceptJob-${second.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('acceptJob-${second.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('jobPrice')), '300');
    await tester.tap(find.byKey(const Key('confirmAcceptJob')));
    await tester.pumpAndSettle();
    expect(find.textContaining('The price must be between'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('jobPrice')), '180');
    await tester.tap(find.byKey(const Key('confirmAcceptJob')));
    await tester.pumpAndSettle();
    expect(app.backend.bookings.firstWhere((b) => b.id == second.id).price, 180);
    expect(app.backend.bookings.firstWhere((b) => b.id == first.id).price, 300);
  });
}
