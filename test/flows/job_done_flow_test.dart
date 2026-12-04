import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/models/models.dart';
import 'package:mashtal/state/app_state.dart';

import 'app_harness.dart';

/// US-31: the professional marks a job done with feedback, which appears in
/// the plant's history.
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

  /// An accepted pruning job for the customer's date palm, visiting on
  /// [visitDay]. The request was sent 3 days before the real now.
  Future<(AppState, Booking)> acceptedJob(WidgetTester tester, DateTime visitDay) async {
    final real = DateTime.now();
    var now = real.subtract(const Duration(days: 3));
    final app = await pumpMashtal(tester, clock: () => now);
    await signInAs(tester, app, '0500000005');
    late Booking b;
    await tester.runAsync(() async {
      final g = await app.backend.addToGarden('p04');
      b = await app.backend.requestProfessional(
        professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id, day: visitDay, slot: VisitSlot.evening,
      );
    });
    await signInAs(tester, app, '0500000004');
    await tester.runAsync(() => app.backend.acceptBooking(b.id, 200));
    now = real;
    return (app, b);
  }

  testWidgets('AC-02 before the visit day the button is off and says from when', (tester) async {
    final day = DateTime.now().add(const Duration(days: 2));
    final (_, b) = await acceptedJob(tester, day);
    go(tester, '/pro/jobs');
    await tester.pumpAndSettle();
    final button = tester.widget<ButtonStyleButton>(find.byKey(Key('markDone-${b.id}')));
    expect(button.onPressed, isNull);
    expect(find.byKey(Key('doneFrom-${b.id}')), findsOneWidget);
  });

  testWidgets('AC-01 on the visit day: feedback saved, shown to the customer and in the plant history', (tester) async {
    final (app, b) = await acceptedJob(tester, DateTime.now());
    go(tester, '/pro/jobs');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('markDone-${b.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmMarkDone')));
    await tester.pumpAndSettle();
    expect(find.text('Say what you did'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('workDone')), 'Pruned the dead fronds');
    await tester.enterText(find.byKey(const Key('advice')), 'Water deeply once a week');
    await tester.tap(find.byKey(const Key('confirmMarkDone')));
    await tester.pumpAndSettle();
    expect(app.backend.bookings.single.status, BookingStatus.done);
    expect(find.text('Job done'), findsOneWidget);

    await signInAs(tester, app, '0500000005');
    go(tester, '/bookings');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('feedback-${b.id}')), findsOneWidget);
    go(tester, '/garden/plant/${b.gardenPlantId}');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('Pruned the dead fronds'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Pruned the dead fronds'), findsOneWidget);
  });
}
