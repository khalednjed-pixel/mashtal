import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/data/photo_checker.dart';
import 'package:mashtal/logic/photo_check.dart';
import 'package:mashtal/models/models.dart';
import 'package:mashtal/ui/customer/ask_screen.dart';

import 'app_harness.dart';

/// A 1x1 PNG with a text chunk holding a location.
final _photo = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAACXRFWHRHUFMAMjQuN06K1sSIAAAADElEQVR4nGMwmGAAAAHkAPEEKDMFAAAAAElFTkSuQmCC');

class _FakeChecker implements PhotoChecker {
  _FakeChecker(this.result);
  final PhotoCheckResult? result;
  @override
  bool get available => true;
  Uint8List? sentPhoto;
  CheckAnswers? sentAnswers;
  Plant? sentPlant;

  @override
  Future<PhotoCheckResult> check({required Uint8List photo, required Plant plant, required CheckAnswers answers}) async {
    sentPhoto = photo;
    sentPlant = plant;
    sentAnswers = answers;
    if (result == null) throw const PhotoCheckFailed('test');
    return result!;
  }
}

const _overwatered = PhotoCheckResult(
  quality: PhotoQuality.clear,
  cause: CauseCategory.overwatering,
  confidence: 0.85,
  hardToFix: false,
  regulated: false,
  stepsAr: ['قلل الري إلى مرة في الأسبوع', 'تأكد أن الأصيص يصرف الماء'],
  stepsEn: ['Water once a week', 'Make sure the pot drains'],
);

/// US-25: Ask Mashtal, photo plus guided questions.
void main() {
  late PhotoChecker saved;
  setUp(() {
    saved = photoChecker;
    pickCheckPhoto = (_) async => Uint8List.fromList(_photo);
  });
  tearDown(() => photoChecker = saved);

  Future<String> signInWithPlant(WidgetTester tester, dynamic app) async {
    go(tester, '/login');
    await tester.pumpAndSettle();
    await signInWithPhone(tester, '0500000005');
    await tester.runAsync(() => app.backend.addToGarden('p04'));
    return app.backend.garden.single.id as String;
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('AC-01 from a garden plant: photo and three guided answers, then the result is saved in its history', (tester) async {
    final fake = _FakeChecker(_overwatered);
    photoChecker = fake;
    final app = await pumpMashtal(tester);
    final id = await signInWithPlant(tester, app);
    go(tester, '/garden/plant/$id');
    await tester.pumpAndSettle();
    await tapKey(tester, 'askMashtalPlant');
    expect(location(tester), '/garden/ask?plant=$id');
    expect(find.text('Date palm'), findsOneWidget, reason: 'the plant comes chosen');
    expect(find.byType(TextField), findsNothing, reason: 'guided questions only, no free text');

    // Nothing is sent until everything is answered.
    await tapKey(tester, 'sendCheck');
    expect(find.text('Choose the plant and photo, and answer the questions'), findsOneWidget);
    expect(fake.sentPhoto, isNull);

    await tapKey(tester, 'checkPickPhoto');
    expect(find.byKey(const Key('checkPhotoPreview')), findsOneWidget);
    await tapKey(tester, 'check-yellowLeaves');
    await tapKey(tester, 'check-weeks');
    await tapKey(tester, 'check-more');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('sendCheck')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(fake.sentPlant!.id, 'p04');
    expect(fake.sentAnswers!.symptom, CheckSymptom.yellowLeaves);
    expect(fake.sentAnswers!.since, CheckSince.weeks);
    expect(fake.sentAnswers!.watering, CheckWatering.more);
    // AC-02: the location text was removed before sending.
    expect(latin1.decode(fake.sentPhoto!).contains('GPS'), isFalse);

    expect(find.byKey(const Key('checkResult')), findsOneWidget);
    // US-26 AC-01: labelled "likely cause", one category, the steps.
    expect(find.text('Likely cause'), findsOneWidget);
    expect(find.text('Too much water'), findsOneWidget);
    expect(find.text('1. Water once a week'), findsOneWidget);
    final h = app.backend.historyOf(id).firstWhere((e) => e.kind == HistoryKind.check);
    expect(h.text, contains('Water once a week'));
    expect(h.photo, isNotNull);
  });

  Future<String> sendFor(WidgetTester tester, dynamic app, PhotoCheckResult result) async {
    photoChecker = _FakeChecker(result);
    final id = await signInWithPlant(tester, app);
    go(tester, '/garden/ask?plant=$id');
    await tester.pumpAndSettle();
    await tapKey(tester, 'checkPickPhoto');
    await tapKey(tester, 'check-insects');
    await tapKey(tester, 'check-weeks');
    await tapKey(tester, 'check-usual');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('sendCheck')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    return id;
  }

  testWidgets('US-26 AC-02 steps naming a pesticide are treated as regulated (US-28)', (tester) async {
    final app = await pumpMashtal(tester);
    final id = await sendFor(tester, app, _overwatered.copyWith(
      stepsEn: ['Spray a pesticide every week', 'Water less'],
      stepsAr: ['رش مبيد كل أسبوع', 'قلل الري'],
    ));
    expect(find.byKey(const Key('escalated')), findsOneWidget);
    expect(find.textContaining('pesticide'), findsNothing);
    final h = app.backend.historyOf(id).firstWhere((e) => e.kind == HistoryKind.check);
    expect(h.text, isNot(contains('pesticide')));
    expect(h.text, contains('regulated treatment'));
  });

  final cases = {
    'hard to fix': (const PhotoCheckResult(
      quality: PhotoQuality.clear, cause: CauseCategory.disease, confidence: 0.9, hardToFix: true, regulated: false,
      stepsAr: ['اقطع الجزء المصاب'], stepsEn: ['Cut off the infected part'],
    ), 'It is hard to fix at home.'),
    'low confidence': (const PhotoCheckResult(
      quality: PhotoQuality.clear, cause: CauseCategory.nutrients, confidence: 0.4, hardToFix: false, regulated: false,
      stepsAr: ['سمّد النبتة'], stepsEn: ['Feed the plant'],
    ), 'The cause is not certain from the photo.'),
    'regulated (palm pest)': (const PhotoCheckResult(
      quality: PhotoQuality.clear, cause: CauseCategory.pests, confidence: 0.9, hardToFix: false, regulated: true,
      stepsAr: ['افحص الجذع'], stepsEn: ['Check the trunk'],
    ), 'This case needs a regulated treatment or must be reported.'),
  };
  for (final MapEntry(key: name, value: (result, why)) in cases.entries) {
    testWidgets('US-28 $name: the result says why with no home steps, a button opens the treatment professionals, history says why', (tester) async {
      final app = await pumpMashtal(tester);
      final id = await sendFor(tester, app, result);
      // AC-01: the result first, with the cause and why.
      expect(location(tester), startsWith('/garden/ask'));
      expect(find.byKey(const Key('checkCause')), findsOneWidget);
      expect(find.text(why), findsOneWidget);
      expect(find.text('This needs a professional'), findsOneWidget);
      expect(find.textContaining(result.stepsEn.first), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('findTreatmentPro')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('findTreatmentPro')));
      await tester.pumpAndSettle();
      expect(location(tester), '/garden/care?service=treatment&plant=$id');
      // AC-02
      final h = app.backend.historyOf(id).firstWhere((e) => e.kind == HistoryKind.check);
      expect(h.text, contains(why));
      expect(h.text, isNot(contains(result.stepsEn.first)));
    });
  }

  for (final q in [PhotoQuality.blurry, PhotoQuality.dark, PhotoQuality.notPlant, PhotoQuality.otherPlant]) {
    testWidgets('US-27 AC-01 a ${q.name} photo gets a retake request with tips and no cause', (tester) async {
      photoChecker = _FakeChecker(PhotoCheckResult(
        quality: q, cause: CauseCategory.overwatering, confidence: 0.2, hardToFix: false, regulated: false,
        stepsAr: const ['قلل الري'], stepsEn: const ['Water less'],
      ));
      final app = await pumpMashtal(tester);
      final id = await signInWithPlant(tester, app);
      go(tester, '/garden/ask?plant=$id');
      await tester.pumpAndSettle();
      await tapKey(tester, 'checkPickPhoto');
      await tapKey(tester, 'check-brownSpots');
      await tapKey(tester, 'check-days');
      await tapKey(tester, 'check-usual');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('sendCheck')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('checkRetake')), findsOneWidget);
      expect(find.text('Tips for the photo'), findsOneWidget);
      if (q == PhotoQuality.otherPlant) {
        expect(find.text('Is this your plant?'), findsOneWidget);
        expect(find.text('This photo does not look like your Date palm. Take a photo of the plant you chose.'), findsOneWidget);
        expect(find.byKey(const Key('findTreatmentPro')), findsNothing);
      }
      expect(find.text('• Take it in daylight, without the flash.'), findsOneWidget);
      expect(find.text('Likely cause'), findsNothing);
      expect(find.text('Too much water'), findsNothing);
      expect(find.textContaining('Water less'), findsNothing);
      expect(app.backend.historyOf(id).where((e) => e.kind == HistoryKind.check), isEmpty);

      // A new photo is asked for; the plant and answers stay.
      await tapKey(tester, 'retakePhoto');
      expect(find.byKey(const Key('checkPhotoPreview')), findsNothing);
      expect(tester.widget<ChoiceChip>(find.byKey(const Key('check-brownSpots'))).selected, isTrue);
      expect(find.text('Date palm'), findsOneWidget);
    });
  }

  testWidgets('a photo of the wrong type is refused', (tester) async {
    photoChecker = _FakeChecker(_overwatered);
    pickCheckPhoto = (_) async => Uint8List.fromList(ascii.encode('GIF89a.........'));
    final app = await pumpMashtal(tester);
    await signInWithPlant(tester, app);
    go(tester, '/garden/ask');
    await tester.pumpAndSettle();
    await tapKey(tester, 'checkPickPhoto');
    expect(find.text('The photo must be JPEG or PNG'), findsOneWidget);
    expect(find.byKey(const Key('checkPhotoPreview')), findsNothing);
  });

  testWidgets('a failed check says so and saves nothing', (tester) async {
    photoChecker = _FakeChecker(null);
    final app = await pumpMashtal(tester);
    final id = await signInWithPlant(tester, app);
    go(tester, '/garden/ask?plant=$id');
    await tester.pumpAndSettle();
    await tapKey(tester, 'checkPickPhoto');
    await tapKey(tester, 'check-wilting');
    await tapKey(tester, 'check-days');
    await tapKey(tester, 'check-less');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('sendCheck')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkError')), findsOneWidget);
    expect(app.backend.historyOf(id).where((e) => e.kind == HistoryKind.check), isEmpty);
  });
}
