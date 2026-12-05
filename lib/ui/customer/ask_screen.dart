import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../data/photo_checker.dart';
import '../../l10n/strings.dart';
import '../../logic/photo_check.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Picks the photo to check; tests replace it.
Future<Uint8List?> Function(BuildContext) pickCheckPhoto = _pickCheckPhoto;

Future<Uint8List?> _pickCheckPhoto(BuildContext context) async {
  var source = ImageSource.gallery;
  if (!kIsWeb) {
    final chosen = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera), title: Text(c.tr('camera')), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library), title: Text(c.tr('gallery')), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (chosen == null) return null;
    source = chosen;
  }
  final file = await ImagePicker().pickImage(source: source, maxWidth: 800, maxHeight: 800, imageQuality: 75);
  return file?.readAsBytes();
}

/// Ask Mashtal (US-25): choose a garden plant, take or pick a photo and
/// answer three guided questions (no free text); the photo is then checked.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, this.gardenPlantId});
  final String? gardenPlantId;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  String? _plant;
  Uint8List? _photo;
  CheckSymptom? _symptom;
  CheckSince? _since;
  CheckWatering? _watering;
  bool _checking = false;
  PhotoCheckResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _plant = widget.gardenPlantId;
  }

  Future<void> _pick() async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await pickCheckPhoto(context);
    if (picked == null || !mounted) return;
    final problem = photoProblem(picked);
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(context.tr(problem))));
      return;
    }
    // US-25 AC-02: the location (EXIF GPS) never leaves the phone.
    setState(() => _photo = stripMetadata(picked));
  }

  Future<void> _send(AppState app) async {
    final g = app.backend.garden.where((g) => g.id == _plant).firstOrNull;
    final plant = g == null ? null : app.backend.plantById(g.plantId);
    if (plant == null || _photo == null || _symptom == null || _since == null || _watering == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('checkMissing'))));
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final tr = context.tr;
    final lang = context.lang;
    try {
      final r = reviewCheck(await photoChecker.check(
        photo: _photo!,
        plant: plant,
        answers: CheckAnswers(symptom: _symptom!, since: _since!, watering: _watering!),
      ));
      // US-27: an unclear photo gives no cause, so nothing is saved.
      if (r.quality == PhotoQuality.clear) {
        await app.backend.addCheck(g!.id, text: checkHistoryText(r, tr, lang), photo: base64Encode(_photo!));
      }
      // US-28: an escalated case shows its cause and why, with no home
      // steps, and a button to the treatment professionals.
      if (mounted) setState(() => _result = r);
    } catch (e) {
      debugPrint('Photo check failed: $e');
      final key = !photoChecker.available
          ? 'checkUnavailable'
          : e is PhotoCheckFailed && e.timedOut
              ? 'checkTimeout'
              : 'checkFailed';
      if (mounted) setState(() => _error = tr(key));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Widget _choices<T extends Enum>(String question, List<T> values, T? value, ValueChanged<T> onPick) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: MashtalSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(question), style: text.titleMedium),
          const SizedBox(height: MashtalSpace.xs),
          Wrap(
            spacing: MashtalSpace.sm,
            runSpacing: MashtalSpace.sm,
            children: [
              for (final v in values)
                ChoiceChip(
                  key: Key('check-${v.name}'),
                  label: Text(context.tr('check.a.${v.name}')),
                  selected: v == value,
                  onSelected: (_) => setState(() => onPick(v)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final market = app.backend;
    final lang = context.lang;
    final text = Theme.of(context).textTheme;
    final garden = market.garden;
    if (_plant != null && !garden.any((g) => g.id == _plant)) _plant = null;

    final Widget body;
    if (_result != null && _result!.quality != PhotoQuality.clear) {
      // US-27: keep the plant and answers, take a new photo.
      final g = garden.where((g) => g.id == _plant).firstOrNull;
      body = _RetakeView(
        quality: _result!.quality,
        plantName: g == null ? '' : market.plantById(g.plantId)?.name(lang) ?? '',
        onRetake: () => setState(() {
          _result = null;
          _photo = null;
        }),
      );
    } else if (_result != null) {
      body = _ResultView(
        result: _result!,
        onAgain: () => setState(() => _result = null),
        onFindPro: () => context.go('/garden/care?service=${ServiceType.treatment.name}&plant=$_plant'),
      );
    } else {
      body = ListView(
        padding: clearNav(context, const EdgeInsets.fromLTRB(MashtalSpace.screen, MashtalSpace.xs, MashtalSpace.screen, MashtalSpace.xl)),
        children: [
          Text(context.tr('askIntro'), style: text.bodyMedium),
          const SizedBox(height: MashtalSpace.lg),
          Text(context.tr('bookPlant'), style: text.titleMedium),
          const SizedBox(height: MashtalSpace.xs),
          DropdownButtonFormField<String>(
            key: const Key('checkPlant'),
            initialValue: _plant,
            isExpanded: true,
            hint: Text(context.tr('bookPlant')),
            items: [
              for (final g in garden) DropdownMenuItem(value: g.id, child: Text(market.plantById(g.plantId)?.name(lang) ?? g.plantId)),
            ],
            onChanged: (v) => setState(() => _plant = v),
          ),
          const SizedBox(height: MashtalSpace.lg),
          Text(context.tr('askPhoto'), style: text.titleMedium),
          const SizedBox(height: MashtalSpace.xs),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(MashtalSpace.radius),
                child: Container(
                  width: 96,
                  height: 96,
                  color: MashtalColors.ground,
                  child: _photo == null
                      ? const Icon(Icons.add_a_photo_outlined, color: MashtalColors.leaf)
                      : Image.memory(_photo!, key: const Key('checkPhotoPreview'), fit: BoxFit.cover),
                ),
              ),
              const SizedBox(width: MashtalSpace.md),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('checkPickPhoto'),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(context.tr('takePhoto')),
                  onPressed: _checking ? null : _pick,
                ),
              ),
            ],
          ),
          const SizedBox(height: MashtalSpace.xs),
          Text(context.tr('askPhotoHint'), style: text.bodySmall),
          const SizedBox(height: MashtalSpace.lg),
          _choices('check.q.symptom', CheckSymptom.values, _symptom, (v) => _symptom = v),
          _choices('check.q.since', CheckSince.values, _since, (v) => _since = v),
          _choices('check.q.watering', CheckWatering.values, _watering, (v) => _watering = v),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: MashtalSpace.md),
              child: Text(_error!, key: const Key('checkError'), style: text.bodyMedium?.copyWith(color: MashtalColors.error)),
            ),
          FilledButton.icon(
            key: const Key('sendCheck'),
            icon: _checking
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send_outlined),
            label: Text(context.tr(_checking ? 'checking' : 'sendCheck')),
            onPressed: _checking ? null : () => _send(app),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('askMashtal')), actions: const [LanguageButton()]),
      body: Constrained(child: body),
    );
  }
}

/// The check's answer: the cause and the steps.
class _ResultView extends StatelessWidget {
  const _ResultView({required this.result, required this.onAgain, required this.onFindPro});
  final PhotoCheckResult result;
  final VoidCallback onAgain;
  final VoidCallback onFindPro;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final steps = result.steps(context.lang);
    return ListView(
      key: const Key('checkResult'),
      padding: clearNav(context, const EdgeInsets.all(MashtalSpace.screen)),
      children: [
        // US-26 AC-01: labelled "likely cause", one cause category.
        Text(context.tr('likelyCause'), style: text.labelLarge?.copyWith(color: MashtalColors.leaf)),
        Text(context.tr('cause.${result.cause.name}'), key: const Key('checkCause'), style: text.headlineSmall),
        const SizedBox(height: MashtalSpace.md),
        // US-28 AC-01: why it needs a professional, and the way to one.
        if (escalationReason(result) case final why?) ...[
          Container(
            key: const Key('escalated'),
            padding: const EdgeInsets.all(MashtalSpace.md),
            decoration: BoxDecoration(color: MashtalColors.mint, borderRadius: BorderRadius.circular(MashtalSpace.radius)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('needsPro'), style: text.titleMedium),
                const SizedBox(height: MashtalSpace.xs),
                Text(context.tr('escalated.${why.name}'), key: const Key('escalatedWhy'), style: text.bodyLarge),
                const SizedBox(height: MashtalSpace.xs),
                Text(context.tr('needsProHint'), style: text.bodySmall),
              ],
            ),
          ),
          const SizedBox(height: MashtalSpace.md),
          FilledButton.icon(
            key: const Key('findTreatmentPro'),
            icon: const Icon(Icons.handyman_outlined),
            label: Text(context.tr('findTreatmentPro')),
            onPressed: onFindPro,
          ),
        ],
        if (escalationReason(result) == null) ...[
          Text(context.tr('whatToDo'), style: text.titleMedium),
          const SizedBox(height: MashtalSpace.xs),
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: MashtalSpace.xs),
              child: Text('${i + 1}. $s', style: text.bodyLarge),
            ),
        ],
        const SizedBox(height: MashtalSpace.lg),
        OutlinedButton(key: const Key('checkAgain'), onPressed: onAgain, child: Text(context.tr('checkAgain'))),
      ],
    );
  }
}

/// US-27: the photo was too blurry, too dark, not of a plant or of a
/// different plant from the one chosen. No cause is given; the customer is
/// asked for a new photo, with tips.
class _RetakeView extends StatelessWidget {
  const _RetakeView({required this.quality, required this.plantName, required this.onRetake});
  final PhotoQuality quality;
  final String plantName;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      key: const Key('checkRetake'),
      padding: clearNav(context, const EdgeInsets.all(MashtalSpace.screen)),
      children: [
        const Icon(Icons.photo_camera_outlined, size: 40, color: MashtalColors.leaf),
        const SizedBox(height: MashtalSpace.sm),
        Text(context.tr(quality == PhotoQuality.otherPlant ? 'retakeTitleOtherPlant' : 'retakeTitle'), style: text.headlineSmall),
        const SizedBox(height: MashtalSpace.xs),
        Text(context.tr('retake.${quality.name}').replaceAll('{plant}', plantName), key: const Key('retakeWhy'), style: text.bodyLarge),
        const SizedBox(height: MashtalSpace.lg),
        Text(context.tr('retakeTips'), style: text.titleMedium),
        const SizedBox(height: MashtalSpace.xs),
        for (final tip in ['retakeTip1', 'retakeTip2', 'retakeTip3', 'retakeTip4'])
          Padding(
            padding: const EdgeInsets.only(bottom: MashtalSpace.xs),
            child: Text('• ${context.tr(tip)}', style: text.bodyLarge),
          ),
        const SizedBox(height: MashtalSpace.lg),
        FilledButton.icon(
          key: const Key('retakePhoto'),
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(context.tr('retakePhoto')),
          onPressed: onRetake,
        ),
      ],
    );
  }
}
