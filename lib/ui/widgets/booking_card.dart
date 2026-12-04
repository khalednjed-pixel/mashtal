import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';

/// One professional request (US-29): who, which plant, which service, when
/// and its status. [title] is the professional for a customer and the
/// customer for a professional.
class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.booking, required this.title, this.subtitle, this.note, this.actions = const []});

  final Booking booking;
  final String title;
  final String? subtitle;

  /// A line under the details, e.g. until when the professional can answer.
  final Widget? note;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final market = context.read<AppState>().backend;
    final lang = context.lang;
    final text = Theme.of(context).textTheme;
    final day = DateFormat('EEEE d MMMM', lang);
    return Card(
      key: Key('booking-${b.id}'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MashtalSpace.radius)),
      child: Padding(
        padding: const EdgeInsets.all(MashtalSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: text.titleMedium)),
                BookingStatusChip(booking: b),
              ],
            ),
            if (subtitle != null)
              Text(subtitle!, style: text.bodySmall?.copyWith(color: MashtalColors.muted), textDirection: TextDirection.ltr, textAlign: TextAlign.start),
            const SizedBox(height: MashtalSpace.sm),
            Text('${context.trEnum(b.service)} · ${market.plantById(b.plantId)?.name(lang) ?? b.plantId}', style: text.bodyMedium),
            Text(
              '${day.format(b.visitAt.toLocal())} · ${context.tr('slot.${b.slot.name}')}',
              key: Key('visit-${b.id}'),
              style: text.bodyMedium,
            ),
            if (note != null) Padding(padding: const EdgeInsets.only(top: MashtalSpace.xs), child: note),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: MashtalSpace.sm),
              Wrap(spacing: MashtalSpace.sm, alignment: WrapAlignment.end, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}

class BookingStatusChip extends StatelessWidget {
  const BookingStatusChip({super.key, required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final expired = booking.isExpired(now);
    final closed = booking.isClosedUnrated(now);
    // The professional sees an open request as new, not as waiting for them.
    final forPro = context.read<AppState>().role == Role.professional;
    final key = expired
        ? 'expired'
        : closed
            ? 'closed'
            : forPro && booking.status == BookingStatus.requested
                ? 'new'
                : booking.status.name;
    final (bg, fg) = switch ((booking.status, expired)) {
      (_, true) || (BookingStatus.rejected, _) => (MashtalColors.errorSoft, MashtalColors.error),
      (BookingStatus.accepted || BookingStatus.done || BookingStatus.confirmed, _) => (MashtalColors.mint, MashtalColors.forestDeep),
      _ => (MashtalColors.ground, MashtalColors.forestDeep),
    };
    return Container(
      key: Key('bookingStatus-${booking.id}'),
      padding: const EdgeInsets.symmetric(horizontal: MashtalSpace.md, vertical: MashtalSpace.xs),
      decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
      child: Text(context.tr('bk.$key'), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg)),
    );
  }
}
