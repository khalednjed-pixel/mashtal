import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../logic/history.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/not_found.dart';
import '../widgets/story_entry.dart';

/// US-22 AC-02: the professional of an accepted job reads the history of
/// the customer's plant before the visit. Read only.
class ProPlantHistoryScreen extends StatefulWidget {
  const ProPlantHistoryScreen({super.key, required this.bookingId});
  final String bookingId;

  @override
  State<ProPlantHistoryScreen> createState() => _ProPlantHistoryScreenState();
}

class _ProPlantHistoryScreenState extends State<ProPlantHistoryScreen> {
  Future<(GardenPlant, List<HistoryEntry>)?>? _load;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final backend = context.read<AppState>().backend;
    final b = backend.bookings.where((b) => b.id == widget.bookingId).firstOrNull;
    if (_load == null && b != null && Booking.showsPlantHistory.contains(b.status)) {
      _load = backend.plantHistoryForJob(b.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final market = app.backend;
    final lang = context.lang;
    final text = Theme.of(context).textTheme;
    final b = market.bookings.where((b) => b.id == widget.bookingId).firstOrNull;
    if (b == null || _load == null) return const NotFoundScreen();
    final plant = market.plantById(b.plantId);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/pro/jobs')),
        title: Text(plant?.name(lang) ?? context.tr('plantStory')),
        actions: const [LanguageButton()],
      ),
      body: FutureBuilder(
        future: _load,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final found = snap.data;
          if (found == null) {
            return EmptyState(icon: Icons.history_toggle_off, title: context.tr('plantHistoryUnavailable'));
          }
          final (g, entries) = found;
          final nursery = g.nurseryId == null ? null : market.nurseryById(g.nurseryId!);
          final story = plantStory(g, entries, nursery: nursery, lang: lang);
          return Constrained(
            child: ListView(
              key: const Key('proPlantHistory'),
              padding: clearNav(context, const EdgeInsets.all(MashtalSpace.screen)),
              children: [
                Text(context.tr('plantStory'), style: text.titleLarge),
                Text('${b.customerName} · ${context.trEnum(b.service)}', style: text.bodyMedium),
                const SizedBox(height: MashtalSpace.xs),
                Text(context.tr('plantHistoryReadOnly'), style: text.bodySmall?.copyWith(color: MashtalColors.muted)),
                const SizedBox(height: MashtalSpace.lg),
                for (final (i, item) in story.indexed)
                  StoryEntry(item: item, last: i == story.length - 1, ownerLabel: context.tr('src.customer')),
              ],
            ),
          );
        },
      ),
    );
  }
}
