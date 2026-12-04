import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/models/models.dart';
import 'package:mashtal/state/app_state.dart';

import 'app_harness.dart';

/// US-30: the professional accepts with a price inside the range, or rejects.
void main() {
  Future<(AppState, Booking)> requestThenSignInAsPr1(WidgetTester tester) async {
    final app = await pumpMashtal(tester);
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, '0500000005');
    late Booking b;
    await tester.runAsync(() async {
      final g = await app.backend.addToGarden('p04');
      b = await app.backend.requestProfessional(
        professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id,
        day: DateTime.now().add(const Duration(days: 3)), slot: VisitSlot.morning,
      );
      await app.backend.signOut();
    });
    await tester.pumpAndSettle();
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, '0500000004');
    return (app, b);
  }

  Future<void> signInAgainAsCustomer(WidgetTester tester, AppState app) async {
    await tester.runAsync(() => app.backend.signOut());
    await tester.pumpAndSettle();
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, '0500000005');
  }

  testWidgets('AC-01 accept with a price inside the admin range; the customer is told the price', (tester) async {
    final (app, b) = await requestThenSignInAsPr1(tester);
    await tester.tap(find.text('Jobs'));
    await tester.pumpAndSettle();
    expect(location(tester), '/pro/jobs');
    expect(find.byKey(Key('booking-${b.id}')), findsOneWidget);
    expect(find.text('Waiting for the professional'), findsOneWidget);

    await tester.tap(find.byKey(Key('acceptJob-${b.id}')));
    await tester.pumpAndSettle();
    // Pruning is 150–400 SAR.
    await tester.enterText(find.byKey(const Key('jobPrice')), '500');
    await tester.tap(find.byKey(const Key('confirmAcceptJob')));
    await tester.pumpAndSettle();
    expect(find.textContaining('The price must be between'), findsOneWidget);
    expect(app.backend.bookings.single.status, BookingStatus.requested);

    await tester.enterText(find.byKey(const Key('jobPrice')), '275');
    await tester.tap(find.byKey(const Key('confirmAcceptJob')));
    await tester.pumpAndSettle();
    expect(app.backend.bookings.single.status, BookingStatus.accepted);
    expect(app.backend.bookings.single.price, 275);
    expect(find.byKey(Key('acceptJob-${b.id}')), findsNothing);
    expect(find.byKey(Key('agreedPrice-${b.id}')), findsOneWidget);

    await signInAgainAsCustomer(tester, app);
    go(tester, '/notifications');
    await tester.pumpAndSettle();
    final notice = find.byKey(Key('notice-${b.id}:bookingAccepted'));
    expect(find.descendant(of: notice, matching: find.text('Abdullah Alzarai accepted your request')), findsOneWidget);
    expect(find.descendant(of: notice, matching: find.textContaining('Agreed price')), findsOneWidget);
    go(tester, '/bookings');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('agreedPrice-${b.id}')), findsOneWidget);
    expect(find.text('Accepted'), findsOneWidget);
  });

  testWidgets('AC-02 reject; the customer is told and can choose another professional', (tester) async {
    final (app, b) = await requestThenSignInAsPr1(tester);
    go(tester, '/pro/jobs');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('rejectJob-${b.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmRejectJob')));
    await tester.pumpAndSettle();
    expect(app.backend.bookings.single.status, BookingStatus.rejected);

    await signInAgainAsCustomer(tester, app);
    go(tester, '/notifications');
    await tester.pumpAndSettle();
    final notice = find.byKey(Key('notice-${b.id}:bookingRejected'));
    expect(find.descendant(of: notice, matching: find.text('Abdullah Alzarai declined your request')), findsOneWidget);
    await tester.tap(notice);
    await tester.pumpAndSettle();
    expect(location(tester), '/bookings');
    expect(find.byKey(Key('rejectedNote-${b.id}')), findsOneWidget);
    await tester.tap(find.byKey(Key('chooseAnother-${b.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pro-pr1')), findsNothing);
    expect(find.byKey(const Key('pro-pr2')), findsOneWidget);
  });
}
