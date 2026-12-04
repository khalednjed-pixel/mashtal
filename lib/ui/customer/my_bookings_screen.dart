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

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final list = app.backend.bookings;
    final lang = context.lang;
    final now = DateTime.now();
    final text = Theme.of(context).textTheme;
    final when = DateFormat('d MMM, HH:mm', lang);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('myBookings')), actions: const [LanguageButton()]),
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
                            BookingStatus.done => Text(
                                '${context.tr('feedbackFrom')}: ${b.feedbackText}',
                                key: Key('feedback-${b.id}'),
                                style: text.bodyMedium?.copyWith(color: MashtalColors.forestDeep),
                              ),
                            BookingStatus.rejected => Text(context.tr('bkRejectedBody').replaceAll('{pro}', pro), key: Key('rejectedNote-${b.id}'), style: bad),
                            _ => null,
                          },
                          actions: [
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
