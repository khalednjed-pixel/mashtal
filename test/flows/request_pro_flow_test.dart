import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/models/models.dart';

import 'app_harness.dart';

/// US-29: request a professional for a day and time.
void main() {
  testWidgets('AC-01 from the professionals list, choose plant, service, day and slot; the request is sent', (tester) async {
    final app = await pumpMashtal(tester);
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, '0500000005');
    await tester.runAsync(() => app.backend.addToGarden('p04'));
    final g = app.backend.garden.single;
    go(tester, '/garden/care?service=pruning&plant=${g.id}');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('request-pr1')));
    await tester.pumpAndSettle();
    expect(location(tester), '/garden/request?pro=pr1&service=pruning&plant=${g.id}');
    expect(find.text('Abdullah Alzarai'), findsOneWidget);
    expect(find.text('Date palm'), findsOneWidget, reason: 'the plant comes chosen from the list');

    // Nothing is sent until the day and time are chosen.
    await tester.ensureVisible(find.byKey(const Key('sendRequest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sendRequest')));
    await tester.pumpAndSettle();
    expect(find.text('Choose the plant, service, day and time'), findsOneWidget);
    expect(app.backend.bookings, isEmpty);

    await tester.tap(find.byKey(const Key('bookDay')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // The evening slot of the first day offered is always 24 hours away.
    await tester.tap(find.byKey(const Key('slot-evening')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('sendRequest')));
    await tester.tap(find.byKey(const Key('sendRequest')));
    await tester.pumpAndSettle();

    final b = app.backend.bookings.single;
    expect(b.status, BookingStatus.requested);
    expect(b.service, ServiceType.pruning);
    expect(b.gardenPlantId, g.id);
    expect(b.slot, VisitSlot.evening);
    expect(b.visitAt.difference(DateTime.now()) >= const Duration(hours: 24), isTrue);
    expect(location(tester), '/bookings');
    expect(find.text('Waiting for the professional'), findsOneWidget);
  });

  testWidgets('a customer with no garden plants is asked to add one first', (tester) async {
    await pumpMashtal(tester);
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, '0500000005');
    go(tester, '/garden/request?pro=pr1&service=planting');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bookNoPlants')), findsOneWidget);
    expect(find.byKey(const Key('sendRequest')), findsNothing);
  });

  testWidgets('AC-02 an unanswered request expires after 24 hours; the customer is told and shown other professionals', (tester) async {
    // The request was sent 25 hours ago.
    final sent = DateTime.now().subtract(const Duration(hours: 25));
    final app = await pumpMashtal(tester, clock: () => sent);
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, '0500000005');
    late Booking b;
    await tester.runAsync(() async {
      final g = await app.backend.addToGarden('p04');
      b = await app.backend.requestProfessional(
        professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id,
        day: sent.add(const Duration(days: 3)), slot: VisitSlot.morning,
      );
    });

    expect(app.unseenCount(DateTime.now()), 1);
    go(tester, '/notifications');
    await tester.pumpAndSettle();
    expect(find.text('Abdullah Alzarai did not answer your request'), findsOneWidget);
    await tester.tap(find.text('Abdullah Alzarai did not answer your request'));
    await tester.pumpAndSettle();
    expect(location(tester), '/bookings');
    expect(find.byKey(Key('expiredNote-${b.id}')), findsOneWidget);
    expect(find.text('No answer'), findsOneWidget);

    await tester.tap(find.byKey(Key('chooseAnother-${b.id}')));
    await tester.pumpAndSettle();
    expect(location(tester), '/garden/care?service=pruning&plant=${b.gardenPlantId}&except=pr1');
    expect(find.byKey(const Key('pro-pr1')), findsNothing, reason: 'the one who did not answer is left out');
    expect(find.byKey(const Key('pro-pr2')), findsOneWidget);
  });
}
