import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../logic/photo_check.dart';
import '../models/models.dart';

/// Checks a plant photo (Ask Mashtal, US-25). The app uses [GeminiPhotoChecker];
/// tests replace [photoChecker] with a fake.
abstract interface class PhotoChecker {
  bool get available;

  Future<PhotoCheckResult> check({required Uint8List photo, required Plant plant, required CheckAnswers answers});
}

PhotoChecker photoChecker = GeminiPhotoChecker();

class PhotoCheckFailed implements Exception {
  const PhotoCheckFailed(this.reason, {this.timedOut = false});
  final String reason;

  /// No answer within [GeminiPhotoChecker.maxWait] (US-26 AC-01).
  final bool timedOut;

  @override
  String toString() => 'PhotoCheckFailed($reason)';
}

/// Calls the Gemini API straight from the app: the free Firebase plan has no
/// server code. The key is given at build time
/// (`--dart-define=GEMINI_API_KEY=...`, from the repository secret in
/// deploy.yml), never committed.
class GeminiPhotoChecker implements PhotoChecker {
  GeminiPhotoChecker({http.Client? client, String? apiKey, this.timeout = maxWait})
      : _client = client ?? http.Client(),
        _key = apiKey ?? const String.fromEnvironment('GEMINI_API_KEY');

  final http.Client _client;
  final String _key;

  /// Fast enough to answer within 10 seconds (US-26 AC-01).
  static const model = 'gemini-3.5-flash-lite';
  static const maxWait = Duration(seconds: 10);
  final Duration timeout;

  @override
  bool get available => _key.isNotEmpty;

  static const _schema = {
    'type': 'OBJECT',
    'properties': {
      'photoQuality': {'type': 'STRING', 'enum': ['clear', 'blurry', 'dark', 'notPlant']},
      'cause': {
        'type': 'STRING',
        'enum': ['overwatering', 'underwatering', 'tooMuchSun', 'tooLittleSun', 'pests', 'disease', 'nutrients', 'healthy', 'other'],
      },
      'confidence': {'type': 'NUMBER'},
      'hardToFix': {'type': 'BOOLEAN'},
      'regulated': {'type': 'BOOLEAN'},
      'stepsAr': {'type': 'ARRAY', 'items': {'type': 'STRING'}},
      'stepsEn': {'type': 'ARRAY', 'items': {'type': 'STRING'}},
    },
    'required': ['photoQuality', 'cause', 'confidence', 'hardToFix', 'regulated', 'stepsAr', 'stepsEn'],
  };

  static String prompt(Plant plant, CheckAnswers a) => '''
You check photos of home plants in Saudi Arabia for the Mashtal app.
Plant: ${plantForPrompt(plant)}.
The owner's answers: what they see = ${a.symptom.name}; since = ${a.since.name}; watering lately = ${a.watering.name}.
Return JSON only.
photoQuality: "blurry", "dark" or "notPlant" if you cannot judge the plant from this photo, otherwise "clear".
cause: the single most likely cause category. confidence: 0 to 1.
hardToFix: true if a home owner cannot fix it alone.
regulated: true for red palm weevil or other pests or diseases that must be reported, or that need restricted treatments.
stepsAr and stepsEn: 2 to 4 short, plain steps a home owner can safely do, in Arabic and in English. Never name a pesticide, fungicide or any chemical treatment.''';

  @override
  Future<PhotoCheckResult> check({required Uint8List photo, required Plant plant, required CheckAnswers answers}) async {
    if (!available) throw const PhotoCheckFailed('no-key');
    final mime = photo.length > 3 && photo[0] == 0x89 ? 'image/png' : 'image/jpeg';
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': _key},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt(plant, answers)},
                    {
                      'inline_data': {'mime_type': mime, 'data': base64Encode(photo)},
                    },
                  ],
                },
              ],
              'generationConfig': {'responseMimeType': 'application/json', 'responseSchema': _schema, 'temperature': 0.2},
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const PhotoCheckFailed('timeout', timedOut: true);
    } catch (e) {
      throw PhotoCheckFailed('$e');
    }
    if (res.statusCode != 200) throw PhotoCheckFailed('HTTP ${res.statusCode}');
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final text = body['candidates'][0]['content']['parts'][0]['text'] as String;
      return PhotoCheckResult.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (e) {
      throw PhotoCheckFailed('bad answer: $e');
    }
  }
}
