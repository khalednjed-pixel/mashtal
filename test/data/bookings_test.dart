import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/data/local_backend.dart';
import 'package:mashtal/data/repositories.dart';
import 'package:mashtal/logic/notices.dart';
import 'package:mashtal/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> signIn(LocalBackend b, String phone) async {
  final otp = await b.sendCode(phone);
  await b.verifyCode(phone, otp.demoCode!);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Thursday 4 Dec 2026, 10:00 local.
  var now = DateTime(2026, 12, 4, 10);
  DateTime clock() => now;

  Future<(LocalBackend, GardenPlant)> customerWithPlant() async {
    now = DateTime(2026, 12, 4, 10);
    final b = await LocalBackend.open(random: Random(2), clock: clock);
    await signIn(b, '0500000005');
    final g = await b.addToGarden('p01');
    return (b, g);
  }

  group('US-29 request a professional', () {
    test('AC-01 a request for a plant, service, day and slot is sent as requested', () async {
      final (b, g) = await customerWithPlant();
      final r = await b.requestProfessional(
        professionalId: 'pr1', service: ServiceType.planting, gardenPlantId: g.id,
        day: DateTime(2026, 12, 6), slot: VisitSlot.morning,
      );
      expect(r.status, BookingStatus.requested);
      expect(r.plantId, 'p01');
      expect(r.visitAt, DateTime(2026, 12, 6, 8));
      expect(r.customerPhone, '0500000005');
      expect(b.bookings.single.id, r.id);
      expect(Booking.fromJson(r.toJson()).visitAt, r.visitAt.toUtc());
    });

    test('AC-01 the visit must be at least 24 hours ahead', () async {
      final (b, g) = await customerWithPlant();
      Future<Booking> at(DateTime day, VisitSlot slot) => b.requestProfessional(
            professionalId: 'pr1', service: ServiceType.planting, gardenPlantId: g.id, day: day, slot: slot);
      // Tomorrow 8:00 is 22 hours away; tomorrow 12:00 is 26 hours away.
      await expectLater(at(DateTime(2026, 12, 5), VisitSlot.morning), throwsArgumentError);
      expect((await at(DateTime(2026, 12, 5), VisitSlot.afternoon)).slot, VisitSlot.afternoon);
    });

    test('only a verified professional who offers the service, only for my own plant', () async {
      final (b, g) = await customerWithPlant();
      final day = DateTime(2026, 12, 8);
      // pr5 is still pending verification.
      await expectLater(
        b.requestProfessional(professionalId: 'pr5', service: ServiceType.planting, gardenPlantId: g.id, day: day, slot: VisitSlot.morning),
        throwsArgumentError,
      );
      // pr1 does not offer treatment.
      await expectLater(
        b.requestProfessional(professionalId: 'pr1', service: ServiceType.treatment, gardenPlantId: g.id, day: day, slot: VisitSlot.morning),
        throwsArgumentError,
      );
      await expectLater(
        b.requestProfessional(professionalId: 'pr1', service: ServiceType.planting, gardenPlantId: 'nope', day: day, slot: VisitSlot.morning),
        throwsArgumentError,
      );
    });

    test('only customers request; each side sees only its own', () async {
      final (b, g) = await customerWithPlant();
      await b.requestProfessional(professionalId: 'pr1', service: ServiceType.planting, gardenPlantId: g.id, day: DateTime(2026, 12, 8), slot: VisitSlot.evening);
      await b.signOut();
      await signIn(b, '0500000004'); // pr1
      expect(b.bookings, hasLength(1), reason: 'the professional sees requests sent to them');
      await expectLater(
        b.requestProfessional(professionalId: 'pr1', service: ServiceType.planting, gardenPlantId: g.id, day: DateTime(2026, 12, 8), slot: VisitSlot.evening),
        throwsA(isA<PermissionDenied>()),
      );
      await b.signOut();
      await signIn(b, '0500000002'); // a nursery
      expect(b.bookings, isEmpty);
    });

    test('AC-02 an unanswered request expires after 24 hours and the customer is told', () async {
      final (b, g) = await customerWithPlant();
      final r = await b.requestProfessional(professionalId: 'pr1', service: ServiceType.planting, gardenPlantId: g.id, day: DateTime(2026, 12, 8), slot: VisitSlot.morning);
      expect(r.isExpired(DateTime(2026, 12, 5, 9, 59)), isFalse);
      expect(bookingNotices([r], DateTime(2026, 12, 5, 9, 59)), isEmpty);
      expect(r.isExpired(DateTime(2026, 12, 5, 10)), isTrue);
      final n = bookingNotices([r], DateTime(2026, 12, 5, 11)).single;
      expect(n.kind, NoticeKind.bookingExpired);
      expect(n.at, r.respondBy);
    });
  });
}
