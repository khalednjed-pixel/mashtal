import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/booking_card.dart';
import '../widgets/common.dart';

/// The professional's requests (US-30): accept an open one with a price
/// inside the admin's range for its service, or reject it. The customer is
/// told either way. An accepted job is marked done with feedback from its
/// visit day on (US-31).
class ProJobsScreen extends StatelessWidget {
  const ProJobsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final list = app.backend.bookings;
    final now = DateTime.now();
    final text = Theme.of(context).textTheme;
    final when = DateFormat('d MMM, HH:mm', context.lang);
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, title: Text(context.tr('jobs')), actions: const [LanguageButton()]),
      body: list.isEmpty
          ? EmptyState(icon: Icons.assignment_outlined, title: context.tr('noJobs'))
          : Constrained(
              child: ListView(
                padding: clearNav(context, const EdgeInsets.all(MashtalSpace.screen)),
                children: [
                  for (final b in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: MashtalSpace.md),
                      child: BookingCard(
                        booking: b,
                        title: b.customerName,
                        subtitle: b.customerPhone,
                        note: switch (b.status) {
                          BookingStatus.requested when b.isOpen(now) =>
                            Text(context.tr('answerBy').replaceAll('{time}', when.format(b.respondBy.toLocal())), style: text.bodySmall?.copyWith(color: MashtalColors.muted)),
                          BookingStatus.accepted when b.price != null => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${context.tr('agreedPrice')}: ${formatPrice(context, b.price!)}',
                                  key: Key('agreedPrice-${b.id}'),
                                  style: text.titleMedium?.copyWith(color: MashtalColors.forestDeep),
                                ),
                                // US-31 AC-02: not before the visit day.
                                if (!b.canMarkDone(now))
                                  Text(
                                    context.tr('markDoneFrom').replaceAll('{date}', DateFormat('EEEE d MMMM', context.lang).format(b.doneFrom)),
                                    key: Key('doneFrom-${b.id}'),
                                    style: text.bodySmall?.copyWith(color: MashtalColors.muted),
                                  ),
                              ],
                            ),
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
                                if (b.status == BookingStatus.done)
                                  Text(b.feedbackText, key: Key('feedback-${b.id}'), style: text.bodyMedium)
                                else
                                  // US-32: what the customer gave.
                                  Text(
                                    context.tr('customerRating').replaceAll('{pro}', '${b.proRating}').replaceAll('{job}', '${b.jobRating}'),
                                    key: Key('customerRating-${b.id}'),
                                    style: text.titleSmall,
                                  ),
                              ],
                            ),
                          _ => null,
                        },
                        actions: [
                          // US-22 AC-02: the plant's history, once accepted.
                          if (Booking.showsPlantHistory.contains(b.status))
                            OutlinedButton.icon(
                              key: Key('plantHistory-${b.id}'),
                              style: OutlinedButton.styleFrom(minimumSize: const Size(88, 40)),
                              icon: const Icon(Icons.history),
                              label: Text(context.tr('viewPlantHistory')),
                              onPressed: () => context.go('/pro/jobs/history/${b.id}'),
                            ),
                          if (b.status == BookingStatus.accepted)
                            FilledButton.icon(
                              key: Key('markDone-${b.id}'),
                              style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
                              icon: const Icon(Icons.task_alt),
                              label: Text(context.tr('markDone')),
                              onPressed: b.canMarkDone(now) ? () => _markDone(context, app, b) : null,
                            ),
                          if (b.isOpen(now)) ...[
                            OutlinedButton(
                              key: Key('rejectJob-${b.id}'),
                              style: OutlinedButton.styleFrom(minimumSize: const Size(88, 40)),
                              onPressed: () => _reject(context, app, b),
                              child: Text(context.tr('reject')),
                            ),
                            FilledButton(
                              key: Key('acceptJob-${b.id}'),
                              style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
                              onPressed: () => _accept(context, app, b),
                              child: Text(context.tr('accept')),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Future<void> _accept(BuildContext context, AppState app, Booking b) async {
    final range = app.backend.priceRanges.where((r) => r.service == b.service).firstOrNull;
    if (range == null) return;
    final price = await showDialog<double>(context: context, builder: (_) => _PriceDialog(service: b.service, range: range));
    if (price != null && context.mounted) await trySave(context, () => app.backend.acceptBooking(b.id, price));
  }

  Future<void> _markDone(BuildContext context, AppState app, Booking b) async {
    final feedback = await showDialog<(String, String)>(context: context, builder: (_) => const _FeedbackDialog());
    if (feedback != null && context.mounted) {
      await trySave(context, () => app.backend.markJobDone(b.id, workDone: feedback.$1, advice: feedback.$2));
    }
  }

  Future<void> _reject(BuildContext context, AppState app, Booking b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('rejectRequestTitle')),
        content: Text(c.tr('rejectRequestBody').replaceAll('{name}', b.customerName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('cancel'))),
          FilledButton(
            key: const Key('confirmRejectJob'),
            style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
            onPressed: () => Navigator.pop(c, true),
            child: Text(c.tr('reject')),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) await trySave(context, () => app.backend.rejectBooking(b.id));
  }
}

/// US-31: what was done (required) and advice (optional).
class _FeedbackDialog extends StatefulWidget {
  const _FeedbackDialog();

  @override
  State<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<_FeedbackDialog> {
  final _done = TextEditingController();
  final _advice = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _done.dispose();
    _advice.dispose();
    super.dispose();
  }

  void _save() {
    if (_done.text.trim().isEmpty) {
      setState(() => _error = context.tr('workDoneNeeded'));
      return;
    }
    Navigator.pop(context, (_done.text.trim(), _advice.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr('markDoneTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('markDoneBody')),
            const SizedBox(height: MashtalSpace.md),
            TextField(
              key: const Key('workDone'),
              controller: _done,
              maxLength: Booking.maxFeedback,
              maxLines: 2,
              decoration: InputDecoration(labelText: context.tr('workDone'), errorText: _error),
            ),
            TextField(
              key: const Key('advice'),
              controller: _advice,
              maxLength: Booking.maxFeedback,
              maxLines: 2,
              decoration: InputDecoration(labelText: context.tr('advice')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
          FilledButton(
            key: const Key('confirmMarkDone'),
            style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
            onPressed: _save,
            child: Text(context.tr('markDone')),
          ),
        ],
      );
}

/// Asks for the price, which must be inside the admin's range (OD-08).
class _PriceDialog extends StatefulWidget {
  const _PriceDialog({required this.service, required this.range});
  final ServiceType service;
  final PriceRange range;

  @override
  State<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<_PriceDialog> {
  final _price = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  String _fill(String key) => context
      .tr(key)
      .replaceAll('{min}', formatPrice(context, widget.range.min))
      .replaceAll('{max}', formatPrice(context, widget.range.max))
      .replaceAll('{service}', context.trEnum(widget.service));

  void _done() {
    final v = double.tryParse(_price.text.trim());
    if (v == null || v < widget.range.min || v > widget.range.max) {
      setState(() => _error = _fill('priceOutOfRange'));
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr('acceptTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_fill('acceptBody')),
            const SizedBox(height: MashtalSpace.md),
            TextField(
              key: const Key('jobPrice'),
              controller: _price,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: InputDecoration(labelText: context.tr('priceSar'), errorText: _error),
              onSubmitted: (_) => _done(),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
          FilledButton(
            key: const Key('confirmAcceptJob'),
            style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
            onPressed: _done,
            child: Text(context.tr('accept')),
          ),
        ],
      );
}
