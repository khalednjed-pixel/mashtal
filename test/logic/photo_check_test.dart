import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mashtal/data/photo_checker.dart';
import 'package:mashtal/data/seed/plants_seed.dart';
import 'package:mashtal/logic/photo_check.dart';

Uint8List _seg(int marker, List<int> data) {
  final len = data.length + 2;
  return Uint8List.fromList([0xFF, marker, len >> 8, len & 0xFF, ...data]);
}

/// A small JPEG-shaped file: JFIF, EXIF with a fake GPS block, a comment,
/// a quantization table, then the scan.
Uint8List _jpegWithExif() => Uint8List.fromList([
      0xFF, 0xD8,
      ..._seg(0xE0, ascii.encode('JFIF\x00')),
      ..._seg(0xE1, ascii.encode('Exif\x00\x00GPS 24.7136N 46.6753E')),
      ..._seg(0xFE, ascii.encode('taken at home')),
      ..._seg(0xDB, List.filled(8, 1)),
      0xFF, 0xDA, 0x00, 0x04, 0x01, 0x02, 9, 9, 9, // scan
      0xFF, 0xD9,
    ]);

Uint8List _chunk(String type, List<int> data) => Uint8List.fromList([
      data.length >> 24, (data.length >> 16) & 0xFF, (data.length >> 8) & 0xFF, data.length & 0xFF,
      ...ascii.encode(type), ...data, 0, 0, 0, 0,
    ]);

Uint8List _pngWithText() => Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      ..._chunk('IHDR', List.filled(13, 0)),
      ..._chunk('eXIf', ascii.encode('GPS 24.7N')),
      ..._chunk('tEXt', ascii.encode('Location\x00Riyadh')),
      ..._chunk('IDAT', [1, 2, 3]),
      ..._chunk('IEND', []),
    ]);

bool _contains(Uint8List hay, String needle) => latin1.decode(hay).contains(needle);

void main() {
  group('US-25 AC-01 only JPEG or PNG up to 5 MB', () {
    test('JPEG and PNG pass', () {
      expect(photoProblem(_jpegWithExif()), isNull);
      expect(photoProblem(_pngWithText()), isNull);
    });
    test('other types are refused', () {
      expect(photoProblem(Uint8List.fromList(ascii.encode('GIF89a......'))), 'photoWrongType');
    });
    test('over 5 MB is refused', () {
      final big = Uint8List(maxPhotoBytes + 1)..setAll(0, [0xFF, 0xD8, 0xFF]);
      expect(photoProblem(big), 'photoTooBig');
    });
  });

  group('US-25 AC-02 the location never leaves the phone', () {
    test('a JPEG loses EXIF and comments but keeps the picture', () {
      final out = stripMetadata(_jpegWithExif());
      expect(_contains(out, 'GPS'), isFalse);
      expect(_contains(out, 'taken at home'), isFalse);
      expect(_contains(out, 'JFIF'), isTrue);
      expect(out.sublist(out.length - 6), [0x02, 9, 9, 9, 0xFF, 0xD9]);
      expect(photoProblem(out), isNull);
    });
    test('a PNG loses eXIf and text chunks but keeps the picture', () {
      final out = stripMetadata(_pngWithText());
      expect(_contains(out, 'GPS'), isFalse);
      expect(_contains(out, 'Riyadh'), isFalse);
      expect(_contains(out, 'IHDR'), isTrue);
      expect(_contains(out, 'IDAT'), isTrue);
      expect(_contains(out, 'IEND'), isTrue);
    });
  });

  group('Gemini answer', () {
    final plant = seedPlants.firstWhere((p) => p.id == 'p04');
    const answers = CheckAnswers(symptom: CheckSymptom.yellowLeaves, since: CheckSince.weeks, watering: CheckWatering.more);

    test('the reply is read into a result', () async {
      late String sentPrompt;
      late String sentMime;
      final c = FirebasePhotoChecker(generate: (prompt, photo, mime) async {
        sentPrompt = prompt;
        sentMime = mime;
        return jsonEncode({
          'photoQuality': 'clear', 'cause': 'overwatering', 'confidence': 0.8, 'hardToFix': false, 'regulated': false,
          'stepsAr': ['قلل الري'], 'stepsEn': ['Water less'],
        });
      });
      final r = await c.check(photo: _jpegWithExif(), plant: plant, answers: answers);
      expect(r.cause, CauseCategory.overwatering);
      expect(r.steps('ar'), ['قلل الري']);
      expect(sentMime, 'image/jpeg');
      expect(sentPrompt, contains('yellowLeaves'));
      expect(sentPrompt, contains('Phoenix dactylifera'));
    });

    test('the photo comes first: the prompt asks for healthy when the photo shows no problem', () async {
      late String sentPrompt;
      final c = FirebasePhotoChecker(generate: (prompt, _, _) async {
        sentPrompt = prompt;
        return jsonEncode({'photoQuality': 'clear', 'samePlant': true, 'cause': 'healthy', 'confidence': 0.9, 'stepsAr': ['اسقها'], 'stepsEn': ['Water it']});
      });
      final r = await c.check(photo: _jpegWithExif(), plant: plant, answers: answers);
      expect(sentPrompt, contains('Judge the photo first'));
      expect(sentPrompt, contains('"healthy"'));
      expect(sentPrompt, contains('samePlant'));
      expect(r.cause, CauseCategory.healthy);
      expect(showsHomeSteps(r), isTrue);
    });

    test('a photo of a different plant asks for a photo of the right plant', () async {
      final c = FirebasePhotoChecker(generate: (_, _, _) async => jsonEncode({
            'photoQuality': 'clear', 'samePlant': false, 'cause': 'underwatering', 'confidence': 0.9,
            'stepsAr': ['اسقها'], 'stepsEn': ['Water it'],
          }));
      final r = await c.check(photo: _jpegWithExif(), plant: plant, answers: answers);
      expect(r.quality, PhotoQuality.otherPlant);
      // A blurry photo stays blurry even if the model also says another plant.
      final blurry = PhotoCheckResult.fromJson({'photoQuality': 'blurry', 'samePlant': false, 'cause': 'other', 'confidence': 0.2});
      expect(blurry.quality, PhotoQuality.blurry);
      // A close-up of a regulated pest (red palm weevil) still goes to a professional.
      final weevil = PhotoCheckResult.fromJson({'photoQuality': 'clear', 'samePlant': false, 'cause': 'pests', 'confidence': 0.9, 'regulated': true});
      expect(weevil.quality, PhotoQuality.clear);
      expect(escalationReason(weevil), EscalationReason.regulated);
    });

    test('without Firebase (offline demo) nothing is sent', () async {
      final c = FirebasePhotoChecker();
      expect(c.available, isFalse);
      expect(c.check(photo: _jpegWithExif(), plant: plant, answers: answers), throwsA(isA<PhotoCheckFailed>()));
    });

    test('an error or a broken answer fails the check', () async {
      final failing = FirebasePhotoChecker(generate: (_, _, _) async => throw Exception('quota'));
      expect(failing.check(photo: _jpegWithExif(), plant: plant, answers: answers), throwsA(isA<PhotoCheckFailed>()));
      final broken = FirebasePhotoChecker(generate: (_, _, _) async => 'not json');
      expect(broken.check(photo: _jpegWithExif(), plant: plant, answers: answers), throwsA(isA<PhotoCheckFailed>()));
    });
  });

  group('US-26 likely cause and what to do', () {
    test('AC-01 at most 4 steps are kept, empty ones dropped', () {
      final r = reviewCheck(_result(ar: List.filled(6, 'خطوة'), en: ['1', '', '2', '3', '4', '5']));
      expect(r.stepsAr, hasLength(4));
      expect(r.stepsEn, ['1', '2', '3', '4']);
      expect(showsHomeSteps(r), isTrue);
    });

    test('AC-02 a step naming a pesticide makes the case regulated, in either language', () {
      expect(showsHomeSteps(reviewCheck(_result(en: ['Spray an insecticide on the leaves', 'Water less']))), isFalse);
      expect(showsHomeSteps(reviewCheck(_result(ar: ['رش مبيد حشري على الأوراق', 'قلل الري']))), isFalse);
      expect(showsHomeSteps(reviewCheck(_result(en: ['Use Imidacloprid']))), isFalse);
      expect(showsHomeSteps(reviewCheck(_result(en: ['Wipe the leaves with a damp cloth', 'Move it to shade']))), isTrue);
    });

    test('the history says "likely cause" and leaves out steps when regulated', () {
      String tr(String k) => k;
      expect(checkHistoryText(reviewCheck(_result()), tr, 'en'), 'likelyCause: cause.pests\na\nb');
      expect(checkHistoryText(reviewCheck(_result(en: ['use a fungicide'])), tr, 'en'), 'likelyCause: cause.pests\nneedsPro: escalated.regulated');
    });

    test('AC-01 no answer in time fails as a timeout (10 seconds in the app)', () async {
      expect(FirebasePhotoChecker.maxWait, const Duration(seconds: 10));
      expect(FirebasePhotoChecker().timeout, FirebasePhotoChecker.maxWait);
      final plant = seedPlants.firstWhere((p) => p.id == 'p04');
      final never = Completer<String?>();
      final c = FirebasePhotoChecker(generate: (_, _, _) => never.future, timeout: const Duration(milliseconds: 50));
      await expectLater(
        c.check(photo: _jpegWithExif(), plant: plant, answers: const CheckAnswers(symptom: CheckSymptom.wilting, since: CheckSince.days, watering: CheckWatering.less)),
        throwsA(isA<PhotoCheckFailed>().having((e) => e.timedOut, 'timedOut', isTrue)),
      );
    });
  });

  group('US-28 go to professionals when needed', () {
    PhotoCheckResult r({double confidence = 0.9, bool hard = false, bool regulated = false}) => PhotoCheckResult(
          quality: PhotoQuality.clear, cause: CauseCategory.pests, confidence: confidence, hardToFix: hard, regulated: regulated,
          stepsAr: const ['أ', 'ب'], stepsEn: const ['a', 'b'],
        );

    test('AC-01 hard, uncertain or regulated cases get no home steps', () {
      expect(escalationReason(r()), isNull);
      expect(escalationReason(r(confidence: minConfidence)), isNull);
      expect(escalationReason(r(confidence: 0.59)), EscalationReason.lowConfidence);
      expect(escalationReason(r(hard: true)), EscalationReason.hardToFix);
      expect(escalationReason(r(regulated: true, hard: true)), EscalationReason.regulated);
      expect(showsHomeSteps(r(hard: true)), isFalse);
    });

    test('AC-02 the history records the reason', () {
      String tr(String k) => k;
      expect(checkHistoryText(r(confidence: 0.3), tr, 'en'), 'likelyCause: cause.pests\nneedsPro: escalated.lowConfidence');
      expect(checkHistoryText(r(hard: true), tr, 'ar'), 'likelyCause: cause.pests\nneedsPro: escalated.hardToFix');
    });
  });

  test('the history text stays within 280 characters', () {
    final r = PhotoCheckResult(
      quality: PhotoQuality.clear, cause: CauseCategory.pests, confidence: 0.9, hardToFix: false, regulated: false,
      stepsAr: const [], stepsEn: List.filled(10, 'x' * 60),
    );
    expect(checkHistoryText(r, (k) => k, 'en').length, 280);
  });
}

PhotoCheckResult _result({List<String> ar = const ['أ', 'ب'], List<String> en = const ['a', 'b'], bool regulated = false}) =>
    PhotoCheckResult(
      quality: PhotoQuality.clear, cause: CauseCategory.pests, confidence: 0.9, hardToFix: false, regulated: regulated,
      stepsAr: ar, stepsEn: en,
    );
