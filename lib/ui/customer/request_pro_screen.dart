import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'care_screen.dart' show PriceBand;

/// US-29: the customer asks a professional to visit one of their garden
/// plants: the plant, the service, a day and a time slot at least 24 hours
/// ahead. The request is sent with status "requested".
class RequestProScreen extends StatefulWidget {
  const RequestProScreen({super.key, required this.professionalId, this.service, this.gardenPlantId});

  final String professionalId;
  final ServiceType? service;
  final String? gardenPlantId;

  @override
  State<RequestProScreen> createState() => _RequestProScreenState();
}

/// The first day with a slot at least [Booking.minLeadTime] after [now].
DateTime firstBookableDay(DateTime now) {
  final earliest = now.add(Booking.minLeadTime);
  final day = DateTime(earliest.year, earliest.month, earliest.day);
  return slotsOn(day, now).isEmpty ? DateTime(day.year, day.month, day.day + 1) : day;
}

/// The slots on [day] that start at least [Booking.minLeadTime] after [now].
List<VisitSlot> slotsOn(DateTime day, DateTime now) => [
      for (final s in VisitSlot.values)
        if (!DateTime(day.year, day.month, day.day, s.startHour).isBefore(now.add(Booking.minLeadTime))) s,
    ];

class _RequestProScreenState extends State<RequestProScreen> {
  String? _plant;
  ServiceType? _service;
  DateTime? _day;
  VisitSlot? _slot;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _plant = widget.gardenPlantId;
    _service = widget.service;
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final first = firstBookableDay(now);
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: first.add(const Duration(days: 60)),
      initialDate: _day ?? first,
    );
    if (picked == null) return;
    setState(() {
      _day = picked;
      if (_slot != null && !slotsOn(picked, now).contains(_slot)) _slot = null;
    });
  }

  Future<void> _send(AppState app) async {
    if (_plant == null || _service == null || _day == null || _slot == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('requestMissing'))));
      return;
    }
    setState(() => _busy = true);
    final router = GoRouter.of(context);
    final ok = await trySave(
      context,
      () => app.backend.requestProfessional(
        professionalId: widget.professionalId,
        service: _service!,
        gardenPlantId: _plant!,
        day: _day!,
        slot: _slot!,
      ),
      done: context.tr('requestSent'),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) router.go('/bookings');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final market = app.backend;
    final lang = context.lang;
    final text = Theme.of(context).textTheme;
    final pro = market.professionals.where((p) => p.id == widget.professionalId).firstOrNull;
    final garden = market.garden;
    final now = DateTime.now();

    Widget body;
    if (pro == null) {
      body = EmptyState(icon: Icons.engineering_outlined, title: context.tr('noProsInArea'));
    } else if (garden.isEmpty) {
      body = EmptyState(
        key: const Key('bookNoPlants'),
        icon: Icons.yard_outlined,
        title: context.tr('bookNoPlants'),
        body: context.tr('bookNoPlantsBody'),
        actions: [OutlinedButton(onPressed: () => context.go('/garden/add'), child: Text(context.tr('addPlant')))],
      );
    } else {
      final services = [for (final s in ServiceType.values) if (pro.services.contains(s)) s];
      if (_service != null && !services.contains(_service)) _service = null;
      if (_plant != null && !garden.any((g) => g.id == _plant)) _plant = null;
      final range = market.priceRanges.where((r) => r.service == _service).firstOrNull;
      final open = _day == null ? const <VisitSlot>[] : slotsOn(_day!, now);
      body = Constrained(
        child: ListView(
          padding: clearNav(context, const EdgeInsets.fromLTRB(MashtalSpace.screen, MashtalSpace.xs, MashtalSpace.screen, MashtalSpace.xl)),
          children: [
            Text(pro.name(lang), style: text.titleLarge),
            Row(children: [RatingLabel(rating: pro.rating), Text(' · ${pro.jobsDone} ${context.tr('jobsDone')}', style: text.bodyMedium)]),
            const SizedBox(height: MashtalSpace.lg),
            Text(context.tr('bookPlant'), style: text.titleMedium),
            const SizedBox(height: MashtalSpace.xs),
            DropdownButtonFormField<String>(
              key: const Key('bookPlant'),
              initialValue: _plant,
              isExpanded: true,
              hint: Text(context.tr('bookPlant')),
              items: [
                for (final g in garden)
                  DropdownMenuItem(value: g.id, child: Text(market.plantById(g.plantId)?.name(lang) ?? g.plantId)),
              ],
              onChanged: (v) => setState(() => _plant = v),
            ),
            const SizedBox(height: MashtalSpace.lg),
            Text(context.tr('bookService'), style: text.titleMedium),
            const SizedBox(height: MashtalSpace.xs),
            Wrap(
              spacing: MashtalSpace.sm,
              runSpacing: MashtalSpace.sm,
              children: [
                for (final s in services)
                  ChoiceChip(
                    key: Key('bookService-${s.name}'),
                    label: Text(context.trEnum(s)),
                    selected: s == _service,
                    onSelected: (_) => setState(() => _service = s),
                  ),
              ],
            ),
            if (range != null) ...[
              const SizedBox(height: MashtalSpace.sm),
              PriceBand(service: _service!, range: range),
            ],
            const SizedBox(height: MashtalSpace.lg),
            Text(context.tr('bookDay'), style: text.titleMedium),
            const SizedBox(height: MashtalSpace.xs),
            OutlinedButton.icon(
              key: const Key('bookDay'),
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(_day == null ? context.tr('bookPickDay') : DateFormat('EEEE d MMMM', lang).format(_day!)),
              onPressed: _pickDay,
            ),
            const SizedBox(height: MashtalSpace.xs),
            Text(context.tr('bookLeadTime'), style: text.bodySmall),
            const SizedBox(height: MashtalSpace.lg),
            Text(context.tr('bookSlot'), style: text.titleMedium),
            const SizedBox(height: MashtalSpace.xs),
            Wrap(
              spacing: MashtalSpace.sm,
              runSpacing: MashtalSpace.sm,
              children: [
                for (final s in VisitSlot.values)
                  ChoiceChip(
                    key: Key('slot-${s.name}'),
                    label: Text(context.tr('slot.${s.name}')),
                    selected: s == _slot,
                    onSelected: open.contains(s) ? (_) => setState(() => _slot = s) : null,
                  ),
              ],
            ),
            const SizedBox(height: MashtalSpace.xl),
            FilledButton(
              key: const Key('sendRequest'),
              onPressed: _busy ? null : () => _send(app),
              child: Text(context.tr('sendRequest')),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('requestTitle')), actions: const [LanguageButton()]),
      body: body,
    );
  }
}
