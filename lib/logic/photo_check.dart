import 'dart:typed_data';

import '../models/models.dart';

/// Ask Mashtal (US-25 to US-28): the customer sends a photo of one of their
/// plants with 2-3 guided answers (no free-text chat) and gets back a likely
/// cause and what to do.

/// Guided question 1: what the customer sees.
enum CheckSymptom { yellowLeaves, brownSpots, wilting, insects, slowGrowth }

/// Guided question 2: since when.
enum CheckSince { days, weeks, months }

/// Guided question 3: watering lately.
enum CheckWatering { more, usual, less }

class CheckAnswers {
  const CheckAnswers({required this.symptom, required this.since, required this.watering});
  final CheckSymptom symptom;
  final CheckSince since;
  final CheckWatering watering;
}

/// How usable the photo was.
/// otherPlant: the photo shows a different plant from the one chosen. The
/// model reports it as samePlant false; the app asks for a new photo.
enum PhotoQuality { clear, blurry, dark, notPlant, otherPlant }

/// One cause category per result (US-26 AC-01).
enum CauseCategory { overwatering, underwatering, tooMuchSun, tooLittleSun, pests, disease, nutrients, healthy, other }

/// What the photo check returned.
class PhotoCheckResult {
  const PhotoCheckResult({
    required this.quality,
    required this.cause,
    required this.confidence,
    required this.hardToFix,
    required this.regulated,
    required this.stepsAr,
    required this.stepsEn,
  });

  final PhotoQuality quality;
  final CauseCategory cause;

  /// 0 to 1, as the model reports it.
  final double confidence;
  final bool hardToFix;

  /// A regulated case, e.g. red palm weevil, or one needing restricted
  /// treatments.
  final bool regulated;
  final List<String> stepsAr;
  final List<String> stepsEn;

  List<String> steps(String lang) => lang == 'ar' ? stepsAr : stepsEn;

  PhotoCheckResult copyWith({bool? regulated, List<String>? stepsAr, List<String>? stepsEn}) => PhotoCheckResult(
        quality: quality,
        cause: cause,
        confidence: confidence,
        hardToFix: hardToFix,
        regulated: regulated ?? this.regulated,
        stepsAr: stepsAr ?? this.stepsAr,
        stepsEn: stepsEn ?? this.stepsEn,
      );

  static T _byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.where((v) => v.name == name).firstOrNull ?? fallback;

  factory PhotoCheckResult.fromJson(Map<String, dynamic> j) => PhotoCheckResult(
        // A clear photo of a different plant from the one chosen gets no
        // cause: the customer is asked for a photo of the right plant. A
        // regulated pest (e.g. red palm weevil) is never turned away: a
        // close-up of the insect may not show the plant at all.
        quality: j['samePlant'] == false && j['photoQuality'] == 'clear' && j['regulated'] != true
            ? PhotoQuality.otherPlant
            : _byName(PhotoQuality.values, j['photoQuality'], PhotoQuality.blurry),
        cause: _byName(CauseCategory.values, j['cause'], CauseCategory.other),
        confidence: ((j['confidence'] as num?)?.toDouble() ?? 0).clamp(0, 1),
        hardToFix: j['hardToFix'] == true,
        regulated: j['regulated'] == true,
        stepsAr: [for (final s in (j['stepsAr'] as List? ?? const [])) '$s'],
        stepsEn: [for (final s in (j['stepsEn'] as List? ?? const [])) '$s'],
      );
}

/// Largest photo accepted (US-25 AC-01).
const maxPhotoBytes = 5 * 1024 * 1024;

/// Why a photo cannot be sent, as a message key, or null when it can: JPEG
/// or PNG only, up to 5 MB (US-25 AC-01).
String? photoProblem(Uint8List bytes) {
  if (bytes.length > maxPhotoBytes) return 'photoTooBig';
  if (!_isJpeg(bytes) && !_isPng(bytes)) return 'photoWrongType';
  return null;
}

bool _isJpeg(Uint8List b) => b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
bool _isPng(Uint8List b) => b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;

/// The photo without its metadata (US-25 AC-02): a JPEG loses its APP1
/// (EXIF, which holds the GPS location) and other application segments; a
/// PNG loses its eXIf and text chunks. The picture itself is unchanged.
Uint8List stripMetadata(Uint8List bytes) {
  if (_isJpeg(bytes)) return _stripJpeg(bytes);
  if (_isPng(bytes)) return _stripPng(bytes);
  return bytes;
}

Uint8List _stripJpeg(Uint8List b) {
  final out = BytesBuilder(copy: false)..add([0xFF, 0xD8]);
  var i = 2;
  while (i + 4 <= b.length && b[i] == 0xFF) {
    final marker = b[i + 1];
    // Start of scan: the image data runs to the end.
    if (marker == 0xDA) break;
    final len = (b[i + 2] << 8) | b[i + 3];
    final end = i + 2 + len;
    if (end > b.length) break;
    // APP1..APP15 (EXIF, XMP, ...) and comments are dropped; APP0 (JFIF)
    // and the image segments are kept.
    final drop = (marker >= 0xE1 && marker <= 0xEF) || marker == 0xFE;
    if (!drop) out.add(Uint8List.sublistView(b, i, end));
    i = end;
  }
  out.add(Uint8List.sublistView(b, i));
  return out.toBytes();
}

Uint8List _stripPng(Uint8List b) {
  const drop = {'eXIf', 'tEXt', 'zTXt', 'iTXt'};
  final out = BytesBuilder(copy: false)..add(Uint8List.sublistView(b, 0, 8));
  var i = 8;
  while (i + 12 <= b.length) {
    final len = (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
    final type = String.fromCharCodes(b.sublist(i + 4, i + 8));
    final end = i + 12 + len;
    if (end > b.length) break;
    if (!drop.contains(type)) out.add(Uint8List.sublistView(b, i, end));
    i = end;
  }
  return out.toBytes();
}

/// Most steps shown (US-26 AC-01: 2 to 4 plain steps).
const maxCheckSteps = 4;

/// Words that name a pesticide or a restricted treatment, in Arabic and
/// English. Steps that mention one are never shown (US-26 AC-02).
const _treatmentWords = [
  'pesticide', 'insecticide', 'fungicide', 'herbicide', 'miticide', 'acaricide', 'nematicide',
  'imidacloprid', 'chlorpyrifos', 'cypermethrin', 'deltamethrin', 'malathion', 'abamectin',
  'copper sulfate', 'copper sulphate', 'neem oil', 'chemical', 'spray poison',
  'مبيد', 'مبيدات', 'كيماوي', 'كيميائي', 'سم ', 'سموم', 'رش بال',
];

/// Whether [text] names a pesticide or restricted treatment.
bool mentionsTreatment(String text) {
  final t = text.toLowerCase();
  return _treatmentWords.any(t.contains);
}

/// The model's answer, checked before it is shown: at most [maxCheckSteps]
/// steps, and any mention of a pesticide or restricted treatment makes the
/// case regulated (US-26 AC-02), so no home steps are given.
PhotoCheckResult reviewCheck(PhotoCheckResult r) {
  final ar = r.stepsAr.where((s) => s.trim().isNotEmpty).take(maxCheckSteps).toList();
  final en = r.stepsEn.where((s) => s.trim().isNotEmpty).take(maxCheckSteps).toList();
  final chemical = [...r.stepsAr, ...r.stepsEn].any(mentionsTreatment);
  return r.copyWith(regulated: r.regulated || chemical, stepsAr: ar, stepsEn: en);
}

/// Why a result goes to a professional instead of home steps (US-28).
enum EscalationReason { regulated, hardToFix, lowConfidence }

/// Below this confidence the cause is too uncertain for home steps (US-28).
const minConfidence = 0.6;

/// Why this result is sent to professionals, or null when home steps are
/// fine (US-28 AC-01): regulated (e.g. palm pests, or steps naming a
/// treatment), hard to fix at home, or low confidence.
EscalationReason? escalationReason(PhotoCheckResult r) {
  if (r.regulated) return EscalationReason.regulated;
  if (r.hardToFix) return EscalationReason.hardToFix;
  if (r.confidence < minConfidence) return EscalationReason.lowConfidence;
  return null;
}

/// Whether the result may show home steps.
bool showsHomeSteps(PhotoCheckResult r) => escalationReason(r) == null;

/// The text a check leaves in the plant's history, at most 280 characters.
/// An escalated case records why it went to a professional (US-28 AC-02).
String checkHistoryText(PhotoCheckResult r, String Function(String key) tr, String lang) {
  final why = escalationReason(r);
  final t = [
    '${tr('likelyCause')}: ${tr('cause.${r.cause.name}')}',
    if (why == null) ...r.steps(lang) else '${tr('needsPro')}: ${tr('escalated.${why.name}')}',
  ].join('\n');
  return t.length <= 280 ? t : '${t.substring(0, 279)}…';
}

/// The plant being checked, for the prompt.
String plantForPrompt(Plant p) => '${p.nameEn} (${p.scientificName})';
