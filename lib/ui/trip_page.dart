import 'package:flutter/material.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import '../data/sync.dart';
import 'all_page.dart';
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
        final left = trip.stops.where((x) => s.sync.view(x).status == StopStatus.waiting).length, out = s.sync.departed(trip);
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
                            _Line(t('hub'), trip.hubName),
                            _Line(t('vehicle'), trip.vehicle ?? t('noVehicle')),
                            if (trip.driver != null) _Line(t('driver'), trip.driver!),
                            if (trip.staff != null) _Line(t('maitrin'), trip.staff!),
                          ]))),
                  if (!trip.loaded) Note(t('notLoaded'), Tone.watch, icon: Icons.inventory_2_outlined),
                  if (trip.loaded && !out)
                    FilledButton.icon(
                        key: const Key('start'), style: Look.green52, icon: const Icon(Icons.play_arrow), label: Text(t('startTrip')),
                        onPressed: () => startTrip(s, trip)),
                  if (out && left > 0) Tag(t('started'), Tone.good),
                  if (out && left == 0) Note(t('allDone'), Tone.good, icon: Icons.check_circle_outline),
                  mapButton(c, s, trip),
                  if (trip.loaded) ...routeButton(c, s, trip),
                  for (final stop in trip.stops) _StopRow(trip, s.sync.view(stop)),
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
        StopStatus.waiting => Tag(s.t('waiting'), Tone.plain),
        StopStatus.delivered => Tag(s.t('delivered'), Tone.good),
        StopStatus.notServed => Tag(s.t('notServed'), Tone.watch),
        StopStatus.skipped => Tag(s.t('skipped'), Tone.plain),
      },
      if (v.unsent != null) Tag(s.t('unsentTag'), Tone.watch),
      if (v.refused != null) Tag(s.t('refusedTag'), Tone.bad),
    ];

class _StopRow extends StatelessWidget {
  const _StopRow(this.trip, this.view);
  final Trip trip;
  final StopView view;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), stop = view.stop;
    return Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            key: Key('stop-${stop.id}'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StopPage(trip.id, stop.id))),
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CircleAvatar(radius: 17, backgroundColor: Look.pinkSoft, child: Text('${stop.seq}', style: const TextStyle(color: Look.pinkInk, fontWeight: FontWeight.w700))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                    Text(stop.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    Text([if (stop.pads > 0) '${s.t('pads', stop.pads)}, ${s.t('packets', stop.packets)}', ?stop.expectedAt].join('. '),
                        style: const TextStyle(fontSize: 15, color: Look.quiet)),
                    Wrap(spacing: 6, runSpacing: 4, children: stopTags(s, view)),
                  ])),
                  const Icon(Icons.chevron_right, color: Look.pink),
                ]))));
  }
}
