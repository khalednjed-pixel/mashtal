import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/booking_card.dart';
import '../widgets/common.dart';

/// The customer's requests to professionals and where each stands (US-29).
/// An accepted one shows the agreed price (US-30). After a rejection, or no
/// answer within 24 hours (US-29 AC-02, OD-07), the customer is offered the
/// other professionals.
class MyBookingsScreen extends StatelessWidget {
  const MyBookingsScreen({super.key});

  /// The professionals list for the same plant and service, without [b]'s
  /// professional.
  static String othersLink(Booking b) => Uri(path: '/garden/care', queryParameters: {
        'service': b.service.name,
        'plant': b.gardenPlantId,
        'except': b.professionalId,
      }).toString();

  Future<void> _confirm(BuildContext context, AppState app, Booking b) async {
    final ratings = await showDialog<(int, int)>(context: context, builder: (_) => const _RateDialog());
    if (ratings != null && context.mounted) {
      await trySave(context, () => app.backend.confirmJob(b.id, proRating: ratings.$1, jobRating: ratings.$2));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final list = app.backend.bookings;
    final lang = context.lang;
    final now = DateTime.now();
    final text = Theme.of(context).textTheme;
    final when = DateFormat('d MMM, HH:mm', lang);
    return Scaffold(
      appBar: AppBar(leading: const AccountBackButton(), title: Text(context.tr('myBookings')), actions: const [LanguageButton()]),
      body: list.isEmpty
          ? EmptyState(
              icon: Icons.handyman_outlined,
              title: context.tr('noBookings'),
              actions: [OutlinedButton(onPressed: () => context.go('/garden/care'), child: Text(context.tr('plantCare')))],
            )
          : Constrained(
              child: ListView(
                padding: clearNav(context, const EdgeInsets.all(MashtalSpace.screen)),
                children: [
                  for (final b in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: MashtalSpace.md),
                      child: () {
                        final pro = app.backend.professionals.where((p) => p.id == b.professionalId).firstOrNull?.name(lang) ?? '';
                        final expired = b.isExpired(now);
                        final rejected = b.status == BookingStatus.rejected;
                        final bad = text.bodyMedium?.copyWith(color: MashtalColors.error);
                        return BookingCard(
                          booking: b,
                          title: pro,
                          note: switch (b.status) {
                            _ when expired => Text(context.tr('bkExpiredBody').replaceAll('{pro}', pro), key: Key('expiredNote-${b.id}'), style: bad),
                            BookingStatus.requested =>
                              Text(context.tr('bkAnswerBy').replaceAll('{time}', when.format(b.respondBy.toLocal())), style: text.bodySmall?.copyWith(color: MashtalColors.muted)),
                            // US-30: the price the professional set when accepting.
                            BookingStatus.accepted when b.price != null => Text(
                                '${context.tr('agreedPrice')}: ${formatPrice(context, b.price!)}',
                                key: Key('agreedPrice-${b.id}'),
                                style: text.titleMedium?.copyWith(color: MashtalColors.forestDeep),
                              ),
                            // US-31: what the professional did and their advice.
                            BookingStatus.done || BookingStatus.confirmed => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // US-13: the agreed price stays visible after the job.
                                  if (b.price != null)
                                    Text(
                                      '${context.tr('agreedPrice')}: ${formatPrice(context, b.price!)}',
                                      key: Key('agreedPrice-${b.id}'),
                                      style: text.titleSmall,
                                    ),
                                  Text(
                                    '${context.tr('feedbackFrom')}: ${b.feedbackText}',
                                    key: Key('feedback-${b.id}'),
                                    style: text.bodyMedium?.copyWith(color: MashtalColors.forestDeep),
                                  ),
                                  // US-32: the rating once given, the deadline before, or why it closed.
                                  if (b.status == BookingStatus.confirmed)
                                    Text(
                                      context.tr('yourRating').replaceAll('{pro}', '${b.proRating}').replaceAll('{job}', '${b.jobRating}'),
                                      key: Key('yourRating-${b.id}'),
                                      style: text.titleSmall,
                                    )
                                  else if (b.isClosedUnrated(now))
                                    Text(context.tr('closedUnrated'), key: Key('closedUnrated-${b.id}'), style: text.bodySmall?.copyWith(color: MashtalColors.muted))
                                  else
                                    Text(
                                      context.tr('rateConfirmBy').replaceAll('{time}', when.format(b.doneAt!.add(Booking.confirmWithin).toLocal())),
                                      style: text.bodySmall?.copyWith(color: MashtalColors.muted),
                                    ),
                                ],
                              ),
                            BookingStatus.rejected => Text(context.tr('bkRejectedBody').replaceAll('{pro}', pro), key: Key('rejectedNote-${b.id}'), style: bad),
                            _ => null,
                          },
                          actions: [
                            if (b.canConfirm(now))
                              FilledButton.icon(
                                key: Key('confirmRate-${b.id}'),
                                style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
                                icon: const Icon(Icons.star_rounded),
                                label: Text(context.tr('confirmRate')),
                                onPressed: () => _confirm(context, app, b),
                              ),
                            if (expired || rejected)
                              FilledButton.icon(
                                key: Key('chooseAnother-${b.id}'),
                                style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
                                icon: const Icon(Icons.engineering_outlined),
                                label: Text(context.tr('chooseAnother')),
                                onPressed: () => context.go(othersLink(b)),
                              ),
                          ],
                        );
                      }(),
                    ),
                ],
              ),
            ),
    );
  }
}

/// US-32: 1–5 stars for the professional and for the job, given once.
class _RateDialog extends StatefulWidget {
  const _RateDialog();

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  int _pro = 0;
  int _job = 0;
  bool _missing = false;

  // Each star is named for screen readers, e.g. "The professional: 3 of 5
  // stars", and says whether it is chosen.
  Widget _stars(String key, int value, ValueChanged<int> onPick) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
              key: Key('$key-$i'),
              tooltip: context.tr('starOf').replaceAll('{what}', context.tr(key)).replaceAll('{n}', '$i'),
              isSelected: i <= value,
              visualDensity: VisualDensity.compact,
              icon: Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded, color: MashtalColors.leaf, size: 32),
              onPressed: () => setState(() => onPick(i)),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(context.tr('confirmRateTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('ratePro'), style: text.titleSmall),
          _stars('ratePro', _pro, (v) => _pro = v),
          const SizedBox(height: MashtalSpace.sm),
          Text(context.tr('rateJob'), style: text.titleSmall),
          _stars('rateJob', _job, (v) => _job = v),
          const SizedBox(height: MashtalSpace.sm),
          Text(
            context.tr(_missing ? 'rateBoth' : 'rateOnce'),
            style: text.bodySmall?.copyWith(color: _missing ? MashtalColors.error : MashtalColors.muted),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
        FilledButton(
          key: const Key('sendRating'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
          onPressed: () {
            if (_pro == 0 || _job == 0) {
              setState(() => _missing = true);
              return;
            }
            Navigator.pop(context, (_pro, _job));
          },
          child: Text(context.tr('confirmRate')),
        ),
      ],
    );
  }
}
