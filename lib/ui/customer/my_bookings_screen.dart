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
/// A request the professional did not answer within 24 hours has expired,
/// and the customer is offered the other professionals (AC-02, OD-07).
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
                        return BookingCard(
                          booking: b,
                          title: pro,
                          note: expired
                              ? Text(context.tr('bkExpiredBody').replaceAll('{pro}', pro), key: Key('expiredNote-${b.id}'), style: text.bodyMedium?.copyWith(color: MashtalColors.error))
                              : b.status == BookingStatus.requested
                                  ? Text(context.tr('bkAnswerBy').replaceAll('{time}', when.format(b.respondBy.toLocal())), style: text.bodySmall?.copyWith(color: MashtalColors.muted))
                                  : null,
                          actions: [
                            if (expired)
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
