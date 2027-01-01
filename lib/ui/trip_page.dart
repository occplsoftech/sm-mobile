import 'package:flutter/material.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import '../data/sync.dart';
import 'come_first.dart';
import 'counts.dart';
import 'frame.dart';
import 'lists.dart';
import 'home_page.dart';
import 'look.dart';
import 'map_page.dart';
import 'services.dart';
import 'stop_page.dart';

class TripPage extends StatelessWidget {
  const TripPage(this.tripId, {super.key});
  final int tripId;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, trip = s.sync.trips?.trip(tripId);
        if (trip == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('sNotYours'), Tone.watch)]));
        final left = trip.stops.where((x) => s.sync.view(x).status == StopStatus.waiting).length, out = s.sync.departed(trip), must = s.sync.mustCome, due = trip.day.compareTo(isoDay(s.now())) <= 0;
        return Scaffold(
            appBar: AppBar(title: Text(dayText(trip.day))),
            body: RefreshIndicator(
                onRefresh: s.sync.run,
                child: Sheet(children: [
                  const SendingState(),
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                            Text(t('pads', trip.totalPads), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                            if (cartonsText(t, trip.cartons) case final cartons?) Text(cartons, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                            if (trip.routeName != null) _Line(t('routeName'), trip.routeName!),
                            _Line(t('hub'), trip.hubName),
                            _Line(t('vehicle'), trip.vehicle ?? t('noVehicle')),
                            if (trip.driver != null) _Line(t('driver'), trip.driver!),
                            if (trip.staff != null) _Line(t('maitrin'), trip.staff!),
                          ]))),
                  if (s.sync.notDone(trip) case final why?) Note(t('tripNotDone', t.reason(why)), Tone.watch, icon: Icons.block)
                  else if (!trip.loaded) Note(t('notLoaded'), Tone.watch, icon: Icons.inventory_2_outlined),
                  if (must && left > 0 && due) const ComeFirst(),
                  if (!must && trip.loaded && !out && left > 0)
                    FilledButton.icon(
                        key: const Key('start'), icon: const Icon(Icons.play_arrow), label: Text(t('startTrip')),
                        onPressed: () => startTrip(s, trip)),
                  if (!must && !out && left > 0 && due) UnableButton(trip),
                  if (out && left > 0) Tag(t('started'), Tone.good),
                  if (trip.loaded && left == 0) Note(t('allDone'), Tone.good, icon: Icons.check_circle_outline),
                  mapButton(c, s, trip),
                  if (trip.loaded) ...routeButton(c, s, trip),
                  Lines([for (final stop in trip.stops) StopLine(trip, s.sync.view(stop))]),
                  UpdateRow(s),
                ])));
      });
}

Future<void> startTrip(Services s, Trip trip) => s.sync.add(Entry(
    key: s.newId(), mobile: s.api.person!.mobile, kind: EntryKind.start, tripId: trip.id, madeAt: s.now(), body: {'takenAt': s.now().toUtc().toIso8601String()}));

class _Line extends StatelessWidget {
  const _Line(this.name, this.value);
  final String name, value;

  @override
  Widget build(BuildContext context) =>
      Text.rich(TextSpan(children: [TextSpan(text: '$name: ', style: const TextStyle(color: Look.quiet)), TextSpan(text: value)]),
          style: const TextStyle(fontSize: 16));
}

/// How the school stands, in words and colour.
List<Widget> stopTags(Services s, StopView v) => [
      switch (v.status) {
        StopStatus.waiting => Tag(s.t('waiting'), Tone.watch),
        StopStatus.delivered => Tag(s.t('delivered'), Tone.good),
        StopStatus.notServed => Tag(s.t('notServed'), Tone.bad),
        StopStatus.skipped => Tag(s.t('skipped'), Tone.plain),
      },
      if (v.unsent != null) Tag(s.t('unsentTag'), Tone.watch),
      if (v.refused != null) Tag(s.t('refusedTag'), Tone.bad),
    ];

/// One school of a trip in a list. [next]: it is the first that waits.
class StopLine extends StatelessWidget {
  StopLine(this.trip, this.view, {this.next = false}) : super(key: Key('stop-${view.stop.id}'));
  final Trip trip;
  final StopView view;
  final bool next;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), stop = view.stop, waits = view.status == StopStatus.waiting;
    return ListLine(
        lead: waits || view.status == StopStatus.skipped
            ? Dot(text: '${stop.seq}', back: Look.soft, ink: Look.main, size: 42)
            : view.status == StopStatus.delivered
                ? const Dot(icon: Icons.check, back: Look.green, size: 42)
                : const Dot(icon: Icons.priority_high, back: Look.orange, size: 42),
        title: stop.name,
        lines: [[if (stop.pads > 0) s.t('pads', num3(stop.pads)), ?stop.expectedAt].join(', ')],
        tags: next && waits ? [Tag(s.t('next'), Tone.plain), ...stopTags(s, view).skip(1)] : stopTags(s, view),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StopPage(trip.id, stop.id))));
  }
}
