import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../l10n/strings.dart';
import '../../logic/history.dart';
import '../../models/models.dart';
import '../theme.dart';
import 'plant_photo.dart' show decodePhoto;

/// One entry on the history stem: a leaf node with the kind's icon, then
/// what happened, when and from whom.
class StoryEntry extends StatelessWidget {
  const StoryEntry({super.key, required this.item, required this.last, this.ownerLabel});
  final HistoryItem item;
  final bool last;

  /// How the plant's owner is named; "You" by default. A professional sees
  /// "Customer" (US-22 AC-02).
  final String? ownerLabel;

  static IconData _icon(HistoryKind k) => switch (k) {
    HistoryKind.added => Icons.add_circle_outline,
    HistoryKind.pickedUp => Icons.storefront_outlined,
    HistoryKind.watered => Icons.water_drop_outlined,
    HistoryKind.note => Icons.edit_note,
    HistoryKind.photo => Icons.photo_camera_back_outlined,
    HistoryKind.check => Icons.photo_camera_outlined,
    HistoryKind.proFeedback => Icons.handyman_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lang = context.lang;
    final date = DateFormat('d MMMM y', lang).format(item.at.toLocal());
    final source = item.sourceName ??
        (item.source == HistorySource.you && ownerLabel != null ? ownerLabel! : context.tr('src.${item.source.name}'));
    final strong = item.kind == HistoryKind.check || item.kind == HistoryKind.proFeedback;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: strong ? MashtalColors.forest : MashtalColors.mint, shape: BoxShape.circle),
                  child: Icon(_icon(item.kind), size: 20, color: strong ? MashtalColors.lime : MashtalColors.forest),
                ),
                if (!last) Expanded(child: Container(width: 2, color: MashtalColors.mint)),
              ],
            ),
          ),
          const SizedBox(width: MashtalSpace.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: MashtalSpace.lg, top: MashtalSpace.xs),
              child: Column(
                key: Key('story-${item.kind.name}-${item.at.microsecondsSinceEpoch}'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('h.${item.kind.name}'), style: text.titleMedium),
                  Text('$source · $date', style: text.bodySmall),
                  if (item.text != null) ...[const SizedBox(height: MashtalSpace.xs), Text(item.text!, style: text.bodyMedium)],
                  if (item.photo != null) ...[
                    const SizedBox(height: MashtalSpace.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(MashtalSpace.radius),
                      child: Image.memory(decodePhoto(item.photo!), width: 120, height: 120, fit: BoxFit.cover),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
