import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/data/repositories.dart';
import 'package:mashtal/models/models.dart';
import 'package:mashtal/state/app_state.dart';

import 'app_harness.dart';

/// US-22 AC-02: once a job is accepted, its professional opens the plant's
/// history, read only.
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

  /// A pruning request for the customer's date palm, with a note in its
  /// history, signed in as the professional afterwards.
  Future<(AppState, Booking)> requested(WidgetTester tester) async {
    final app = await pumpMashtal(tester);
    await signInAs(tester, app, '0500000005');
    late Booking b;
    await tester.runAsync(() async {
      final g = await app.backend.addToGarden('p04');
      await app.backend.addNote(g.id, 'Leaves turned yellow last week');
      b = await app.backend.requestProfessional(
        professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id,
        day: DateTime.now().add(const Duration(days: 3)), slot: VisitSlot.evening,
      );
    });
    await signInAs(tester, app, '0500000004');
    return (app, b);
  }

  testWidgets('no history button while the request is open', (tester) async {
    final (app, b) = await requested(tester);
    go(tester, '/pro/jobs');
    await tester.pumpAndSettle();
    expect(find.byKey(Key('plantHistory-${b.id}')), findsNothing);
    await expectLater(app.backend.plantHistoryForJob(b.id), throwsStateError);
  });

  testWidgets('after accepting, the professional reads the plant history', (tester) async {
    final (app, b) = await requested(tester);
    await tester.runAsync(() => app.backend.acceptBooking(b.id, 200));
    go(tester, '/pro/jobs');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('plantHistory-${b.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('proPlantHistory')), findsOneWidget);
    expect(find.text('Leaves turned yellow last week'), findsOneWidget);
    expect(find.textContaining('Customer ·'), findsWidgets);
    expect(find.textContaining('You ·'), findsNothing);
  });

  testWidgets('only the job\'s professional can open it', (tester) async {
    final (app, b) = await requested(tester);
    await tester.runAsync(() => app.backend.acceptBooking(b.id, 200));
    await signInAs(tester, app, '0500000005');
    await expectLater(app.backend.plantHistoryForJob(b.id), throwsA(isA<PermissionDenied>()));
  });
}
