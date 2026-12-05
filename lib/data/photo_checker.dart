import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';

import '../logic/photo_check.dart';
import '../models/models.dart';

/// Checks a plant photo (Ask Mashtal, US-25). The app uses [FirebasePhotoChecker];
/// tests replace [photoChecker] with a fake.
abstract interface class PhotoChecker {
  bool get available;

  Future<PhotoCheckResult> check({required Uint8List photo, required Plant plant, required CheckAnswers answers});
}

PhotoChecker photoChecker = FirebasePhotoChecker();

class PhotoCheckFailed implements Exception {
  const PhotoCheckFailed(this.reason, {this.timedOut = false});
  final String reason;

  /// No answer within [FirebasePhotoChecker.maxWait] (US-26 AC-01).
  final bool timedOut;

  @override
  String toString() => 'PhotoCheckFailed($reason)';
}

/// Sends the photo and answers to the model and returns its JSON answer.
typedef GenerateCheck = Future<String?> Function(String prompt, Uint8List photo, String mimeType);

/// Asks Gemini through Firebase AI Logic. No API key is in the app: the
/// Gemini key stays in Firebase, and Firebase App Check (reCAPTCHA v3 on
/// the web) makes sure requests come from the Mashtal app. Works on the
/// free Spark plan with the Gemini Developer API.
class FirebasePhotoChecker implements PhotoChecker {
  FirebasePhotoChecker({GenerateCheck? generate, this.timeout = maxWait}) : _generate = generate;

  final GenerateCheck? _generate;

  /// Fast enough to answer within 10 seconds (US-26 AC-01).
  static const model = 'gemini-3.5-flash-lite';
  static const maxWait = Duration(seconds: 10);
  final Duration timeout;

  /// Checks need the online app (Firebase); the offline demo has none.
  @override
  bool get available => _generate != null || Firebase.apps.isNotEmpty;

  static final _schema = Schema.object(properties: {
    'photoQuality': Schema.enumString(enumValues: ['clear', 'blurry', 'dark', 'notPlant']),
    'cause': Schema.enumString(
      enumValues: ['overwatering', 'underwatering', 'tooMuchSun', 'tooLittleSun', 'pests', 'disease', 'nutrients', 'healthy', 'other'],
    ),
    'samePlant': Schema.boolean(),
    'confidence': Schema.number(),
    'hardToFix': Schema.boolean(),
    'regulated': Schema.boolean(),
    'stepsAr': Schema.array(items: Schema.string()),
    'stepsEn': Schema.array(items: Schema.string()),
  });

  static Future<String?> _firebase(String prompt, Uint8List photo, String mimeType) async {
    final m = FirebaseAI.googleAI().generativeModel(
      model: model,
      generationConfig: GenerationConfig(responseMimeType: 'application/json', responseSchema: _schema, temperature: 0.2),
    );
    final res = await m.generateContent([
      Content.multi([TextPart(prompt), InlineDataPart(mimeType, photo)]),
    ]);
    return res.text;
  }

  static String prompt(Plant plant, CheckAnswers a) => '''
You check photos of home plants in Saudi Arabia for the Mashtal app.
Plant: ${plantForPrompt(plant)}.
The owner's answers: what they see = ${a.symptom.name}; since = ${a.since.name}; watering lately = ${a.watering.name}.
Return JSON only.
Judge the photo first. The owner's answers are only hints: never report a problem the photo does not show.
photoQuality: "blurry", "dark" or "notPlant" if you cannot judge the plant from this photo, otherwise "clear".
samePlant: false only if the main subject is clearly a different kind of plant from the one named above. A close-up of an insect, a pest, a leaf, the trunk, the soil or damage counts as the same plant: true.
cause: the single most likely cause category, judged from the photo. If the photo shows no sign of a problem, use "healthy" and give light care steps for this plant, even if the owner reported a symptom. Some plants look this way naturally (for example drooping flowers); that is "healthy".
confidence: 0 to 1, how sure you are of the cause from the photo.
hardToFix: true if a home owner cannot fix it alone.
regulated: true for red palm weevil or other pests or diseases that must be reported, or that need restricted treatments.
stepsAr and stepsEn: 2 to 4 short, plain steps a home owner can safely do, in Arabic and in English. Never name a pesticide, fungicide or any chemical treatment.''';

  @override
  Future<PhotoCheckResult> check({required Uint8List photo, required Plant plant, required CheckAnswers answers}) async {
    if (!available) throw const PhotoCheckFailed('unavailable');
    final mime = photo.length > 3 && photo[0] == 0x89 ? 'image/png' : 'image/jpeg';
    final String? text;
    try {
      text = await (_generate ?? _firebase)(prompt(plant, answers), photo, mime).timeout(timeout);
    } on TimeoutException {
      throw const PhotoCheckFailed('timeout', timedOut: true);
    } catch (e) {
      throw PhotoCheckFailed('$e');
    }
    try {
      return PhotoCheckResult.fromJson(jsonDecode(text!) as Map<String, dynamic>);
    } catch (e) {
      throw PhotoCheckFailed('bad answer: $e');
    }
  }
}
