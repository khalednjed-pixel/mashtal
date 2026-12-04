import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/models/models.dart';
import 'package:mashtal/state/app_state.dart';

import 'app_harness.dart';

/// US-32: the customer confirms a done job and rates the professional and
/// the job once; unconfirmed jobs close after 72 hours.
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

  /// A pruning job pr1 marked done [doneAgo] before the real now.
  Future<(AppState, Booking)> doneJob(WidgetTester tester, Duration doneAgo) async {
    final real = DateTime.now();
    final doneAt = real.subtract(doneAgo);
    var now = doneAt.subtract(const Duration(days: 3));
    final app = await pumpMashtal(tester, clock: () => now);
    await signInAs(tester, app, '0500000005');
    late Booking b;
    await tester.runAsync(() async {
      final g = await app.backend.addToGarden('p04');
      b = await app.backend.requestProfessional(
        professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id,
        day: doneAt.subtract(const Duration(hours: 1)), slot: VisitSlot.morning,
      );
    });
    await signInAs(tester, app, '0500000004');
    await tester.runAsync(() async {
      await app.backend.acceptBooking(b.id, 200);
      now = doneAt;
      await app.backend.markJobDone(b.id, workDone: 'Pruned the dead fronds');
    });
    now = real;
    await signInAs(tester, app, '0500000005');
    return (app, b);
  }

  testWidgets('AC-01 confirm and rate once; the rating shows to both sides', (tester) async {
    final (app, b) = await doneJob(tester, const Duration(hours: 1));
    final before = app.backend.professionals.firstWhere((p) => p.id == 'pr1');
    go(tester, '/notifications');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('notice-${b.id}:bookingDone')), findsOneWidget);
    go(tester, '/bookings');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('confirmRate-${b.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sendRating')));
    await tester.pumpAndSettle();
    expect(find.text('Rate both the professional and the job'), findsOneWidget);
    // Screen readers name each star.
    expect(find.byTooltip('The professional: 4 of 5 stars'), findsOneWidget);
    expect(find.byTooltip('The job: 5 of 5 stars'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ratePro-4')));
    await tester.tap(find.byKey(const Key('rateJob-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sendRating')));
    await tester.pumpAndSettle();

    final c = app.backend.bookings.single;
    expect((c.status, c.proRating, c.jobRating), (BookingStatus.confirmed, 4, 5));
    expect(find.byKey(Key('yourRating-${b.id}')), findsOneWidget);
    // US-13: the agreed price is still shown once confirmed.
    expect(tester.widget<Text>(find.byKey(Key('agreedPrice-${b.id}'))).data!, contains('200'));
    expect(find.byKey(Key('confirmRate-${b.id}')), findsNothing, reason: 'once only');
    expect(app.backend.professionals.firstWhere((p) => p.id == 'pr1').jobsDone, before.jobsDone + 1);

    await signInAs(tester, app, '0500000004');
    go(tester, '/pro/jobs');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('customerRating-${b.id}')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(Key('agreedPrice-${b.id}'))).data!, contains('200'));
  });

  testWidgets('AC-02 after 72 hours it is closed without a rating', (tester) async {
    final (_, b) = await doneJob(tester, const Duration(hours: 73));
    go(tester, '/bookings');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('confirmRate-${b.id}')), findsNothing);
    expect(find.byKey(Key('closedUnrated-${b.id}')), findsOneWidget);
    expect(find.text('Closed'), findsOneWidget);
  });
}
