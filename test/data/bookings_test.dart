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

  group('US-30 professional accepts or rejects', () {
    Future<(LocalBackend, Booking)> requestToPr1() async {
      final (b, g) = await customerWithPlant();
      final r = await b.requestProfessional(professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id, day: DateTime(2026, 12, 8), slot: VisitSlot.morning);
      await b.signOut();
      await signIn(b, '0500000004'); // pr1
      return (b, r);
    }

    test('AC-01 accepting needs a price inside the admin range (pruning 150-400)', () async {
      final (b, r) = await requestToPr1();
      await expectLater(b.acceptBooking(r.id, 149), throwsArgumentError);
      await expectLater(b.acceptBooking(r.id, 401), throwsArgumentError);
      now = DateTime(2026, 12, 4, 12);
      await b.acceptBooking(r.id, 250);
      final a = b.bookings.single;
      expect(a.status, BookingStatus.accepted);
      expect(a.price, 250);
      expect(a.acceptedAt, DateTime(2026, 12, 4, 12));
      expect(Booking.fromJson(a.toJson()).price, 250);
    });

    test('AC-01 the customer is notified with that price', () async {
      final (b, r) = await requestToPr1();
      await b.acceptBooking(r.id, 300);
      await b.signOut();
      await signIn(b, '0500000005');
      final n = bookingNotices(b.bookings, now).single;
      expect(n.kind, NoticeKind.bookingAccepted);
      expect(n.booking!.price, 300);
    });

    test('AC-02 rejecting tells the customer, who can choose another professional', () async {
      final (b, r) = await requestToPr1();
      await b.rejectBooking(r.id);
      expect(b.bookings.single.status, BookingStatus.rejected);
      await b.signOut();
      await signIn(b, '0500000005');
      expect(bookingNotices(b.bookings, now).single.kind, NoticeKind.bookingRejected);
    });

    test('only that professional answers, once, and not after 24 hours', () async {
      final (b, r) = await requestToPr1();
      await b.signOut();
      await signIn(b, '0500000005');
      await expectLater(b.acceptBooking(r.id, 200), throwsA(isA<PermissionDenied>()));
      await b.signOut();
      await signIn(b, '0500000004');
      await b.rejectBooking(r.id);
      await expectLater(b.acceptBooking(r.id, 200), throwsStateError, reason: 'already answered');

      final (b2, r2) = await requestToPr1();
      now = DateTime(2026, 12, 5, 10); // 24 hours later
      await expectLater(b2.acceptBooking(r2.id, 200), throwsStateError, reason: 'expired');
    });
  });

  group('US-13 AC-02 accepted bookings keep the agreed price', () {
    test('changing the range later leaves the accepted price as it was', () async {
      final (b, g) = await customerWithPlant();
      final r = await b.requestProfessional(professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id, day: DateTime(2026, 12, 8), slot: VisitSlot.morning);
      await b.signOut();
      await signIn(b, '0500000004');
      await b.acceptBooking(r.id, 380);
      await b.signOut();
      await signIn(b, '0500000001');
      await b.updatePriceRange(ServiceType.pruning, min: 100, max: 200);
      expect(b.bookings.single.price, 380);
      await b.signOut();
      await signIn(b, '0500000005');
      expect(b.bookings.single.price, 380);
    });
  });

  group('US-31 mark the job done with feedback', () {
    Future<(LocalBackend, Booking)> acceptedJob() async {
      final (b, g) = await customerWithPlant();
      final r = await b.requestProfessional(professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id, day: DateTime(2026, 12, 8), slot: VisitSlot.afternoon);
      await b.signOut();
      await signIn(b, '0500000004');
      await b.acceptBooking(r.id, 200);
      return (b, r);
    }

    test('AC-02 not before the visit day', () async {
      final (b, r) = await acceptedJob();
      now = DateTime(2026, 12, 7, 23, 59);
      await expectLater(b.markJobDone(r.id, workDone: 'Pruned'), throwsStateError);
      expect(b.bookings.single.status, BookingStatus.accepted);
    });

    test('AC-01 on the day, the feedback is saved and goes into the plant\'s history', () async {
      final (b, r) = await acceptedJob();
      now = DateTime(2026, 12, 8, 9); // the morning of the visit day
      await expectLater(b.markJobDone(r.id, workDone: '  '), throwsArgumentError, reason: 'what was done is required');
      await b.markJobDone(r.id, workDone: 'Pruned the dead fronds', advice: 'Water deeply once a week');
      final done = b.bookings.single;
      expect(done.status, BookingStatus.done);
      expect(done.doneAt, DateTime(2026, 12, 8, 9));
      expect(Booking.fromJson(done.toJson()).advice, 'Water deeply once a week');

      await b.signOut();
      await signIn(b, '0500000005');
      final h = b.historyOf(r.gardenPlantId).where((e) => e.kind == HistoryKind.proFeedback).single;
      expect(h.text, 'Pruned the dead fronds\nWater deeply once a week');
      expect(h.at, DateTime(2026, 12, 8, 9));
      expect(h.bookingId, r.id);
      // Signing in again does not add it twice.
      await b.signOut();
      await signIn(b, '0500000005');
      expect(b.historyOf(r.gardenPlantId).where((e) => e.kind == HistoryKind.proFeedback), hasLength(1));
    });

    test('only that professional, only an accepted job, only once', () async {
      final (b, r) = await acceptedJob();
      now = DateTime(2026, 12, 8, 9);
      await b.signOut();
      await signIn(b, '0500000005');
      await expectLater(b.markJobDone(r.id, workDone: 'x'), throwsA(isA<PermissionDenied>()));
      await b.signOut();
      await signIn(b, '0500000004');
      await b.markJobDone(r.id, workDone: 'Pruned');
      await expectLater(b.markJobDone(r.id, workDone: 'Again'), throwsStateError);
    });
  });

  group('US-32 confirm and rate the professional', () {
    Future<(LocalBackend, Booking)> doneJob() async {
      final (b, g) = await customerWithPlant();
      final r = await b.requestProfessional(professionalId: 'pr1', service: ServiceType.pruning, gardenPlantId: g.id, day: DateTime(2026, 12, 8), slot: VisitSlot.afternoon);
      await b.signOut();
      await signIn(b, '0500000004');
      await b.acceptBooking(r.id, 200);
      now = DateTime(2026, 12, 8, 15);
      await b.markJobDone(r.id, workDone: 'Pruned');
      await b.signOut();
      await signIn(b, '0500000005');
      return (b, r);
    }

    test('AC-01 the customer confirms and rates 1-5 once; the professional\'s rating updates', () async {
      final (b, r) = await doneJob();
      final before = b.professionals.firstWhere((p) => p.id == 'pr1');
      expect(bookingNotices(b.bookings, now).first.kind, NoticeKind.bookingDone);
      await expectLater(b.confirmJob(r.id, proRating: 0, jobRating: 5), throwsArgumentError);
      await expectLater(b.confirmJob(r.id, proRating: 5, jobRating: 6), throwsArgumentError);
      await b.confirmJob(r.id, proRating: 5, jobRating: 4);
      final c = b.bookings.single;
      expect(c.status, BookingStatus.confirmed);
      expect((c.proRating, c.jobRating), (5, 4));
      expect(Booking.fromJson(c.toJson()).jobRating, 4);
      final after = b.professionals.firstWhere((p) => p.id == 'pr1');
      expect(after.jobsDone, before.jobsDone + 1);
      expect(after.rating, closeTo((before.rating * before.jobsDone + 5) / (before.jobsDone + 1), 1e-9));
      await expectLater(b.confirmJob(r.id, proRating: 1, jobRating: 1), throwsStateError, reason: 'once only');
    });

    test('only the job\'s customer, only after it is done', () async {
      final (b, r) = await doneJob();
      await b.signOut();
      await signIn(b, '0500000004');
      await expectLater(b.confirmJob(r.id, proRating: 5, jobRating: 5), throwsA(isA<PermissionDenied>()));
    });

    test('AC-02 after 72 hours the job closes as done without a rating', () async {
      final (b, r) = await doneJob();
      final done = b.bookings.single;
      expect(done.isClosedUnrated(DateTime(2026, 12, 11, 14, 59)), isFalse);
      now = DateTime(2026, 12, 11, 15);
      expect(b.bookings.single.isClosedUnrated(now), isTrue);
      await expectLater(b.confirmJob(r.id, proRating: 5, jobRating: 5), throwsStateError);
    });
  });
}

