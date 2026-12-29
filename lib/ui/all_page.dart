import 'package:flutter/material.dart';

import '../api/models.dart';
import '../api/waste.dart';
import 'collect_page.dart';
import 'home_page.dart';
import 'look.dart';
import 'services.dart';
import 'trip_page.dart';

/// Every trip and every waste request, also what is done and what comes later.
class AllPage extends StatelessWidget {
  const AllPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, sync = s.sync, trips = sync.trips?.all ?? const <Trip>[], jobs = sync.waste?.jobs ?? const <WasteJob>[];
        const head = TextStyle(fontSize: 22, fontWeight: FontWeight.w700);
        return Scaffold(
            appBar: AppBar(title: Text(t('allWork'))),
            body: RefreshIndicator(
                onRefresh: sync.run,
                child: Sheet(children: [
                  const SendingState(),
                  if (sync.hasTrips) ...[
                    Text(t('myTrips'), style: head),
                    if (trips.isEmpty) Note(t(sync.trips == null ? 'noTripsYet' : 'noTrips'), Tone.plain),
                    for (final trip in trips) _TripCard(trip),
                  ],
                  // a driver without waste work need not read about it
                  if (sync.hasWaste && (!sync.hasTrips || jobs.isNotEmpty)) ...[
                    Text(t('myWaste'), style: head),
                    if (jobs.isEmpty) Note(t(sync.waste == null ? 'noWasteYet' : 'noWork'), Tone.plain),
                    for (final j in jobs) _WasteCard(j),
                  ],
                  UpdateRow(s),
                ])));
      });
}

/// When the trips were last loaded, and the button to do it now.
class UpdateRow extends StatelessWidget {
  const UpdateRow(this.s, {super.key});
  final Services s;

  @override
  Widget build(BuildContext context) => Wrap(
          alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        Text(s.sync.fetchedAt == null ? '' : s.t('updated', whenText(s.sync.fetchedAt!)), style: const TextStyle(color: Look.quiet, fontSize: 15)),
        TextButton.icon(
            key: const Key('update'), onPressed: s.sync.busy ? null : s.sync.run, icon: const Icon(Icons.refresh), label: Text(s.t('update'))),
      ]);
}

class _TripCard extends StatelessWidget {
  const _TripCard(this.trip);
  final Trip trip;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, today = isoDay(s.now()), order = trip.day.compareTo(today);
        final due = trip.stops.where((x) => x.status != StopStatus.skipped).toList();
        final done = due.where((x) => s.sync.view(x).status != StopStatus.waiting).length;
        return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                key: Key('trip-${trip.id}'),
                onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => TripPage(trip.id))),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(dayText(trip.day), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                          order == 0 ? Tag(t('today'), Tone.good) : order < 0 ? Tag(t('late'), Tone.bad) : Tag(t('next'), Tone.plain),
                        ]),
                        Text('${trip.vehicle ?? t('noVehicle')}, ${t('pads', trip.totalPads)}', style: const TextStyle(fontSize: 16)),
                        Text(t('schoolsDone', done, due.length), style: const TextStyle(fontSize: 16, color: Look.quiet)),
                      ])),
                      const Icon(Icons.chevron_right, color: Look.pink),
                    ]))));
      });
}

class _WasteCard extends StatelessWidget {
  const _WasteCard(this.job);
  final WasteJob job;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, bins = s.sync.bins(job), order = job.dueOn.compareTo(isoDay(s.now()));
        return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                key: Key('job-${job.id}'),
                onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => CollectPage(job.id))),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(dayText(job.dueOn), style: const TextStyle(fontSize: 16)),
                          if (s.sync.finished(job)) Tag(t('finishedTag'), Tone.good)
                          else order == 0 ? Tag(t('today'), Tone.good) : order < 0 ? Tag(t('late'), Tone.bad) : Tag(t('next'), Tone.plain),
                        ]),
                        Text(job.school, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                        if (job.address != null) Text(job.address!, style: const TextStyle(fontSize: 16)),
                        Text(t('binsDone', bins.where((b) => b.done).length, bins.length), style: const TextStyle(fontSize: 16, color: Look.quiet)),
                      ])),
                      const Icon(Icons.chevron_right, color: Look.pink),
                    ]))));
      });
}
