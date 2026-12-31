import 'package:flutter/material.dart';

import '../api/models.dart';
import '../api/waste.dart';
import 'collect_page.dart';
import 'counts.dart';
import 'frame.dart';
import 'history_page.dart';
import 'home_page.dart';
import 'look.dart';
import 'services.dart';
import 'trip_page.dart';
import 'work.dart';

const _all = 'show-all', _done = 'show-done', _left = 'show-left';
String _part(String? show) => switch (show) { 'done' => _done, 'left' => _left, _ => _all };

/// The schools of the day: all, those that are done, or those that are left. Under them the trips themselves, also the next one.
class SchoolsPage extends StatefulWidget {
  const SchoolsPage({super.key, this.show});
  final String? show;

  @override
  State<SchoolsPage> createState() => _SchoolsPageState();
}

class _SchoolsPageState extends State<SchoolsPage> {
  late String _shown = _part(widget.show);

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, sync = s.sync, today = isoDay(s.now()), n = countSchools(sync, today), trips = sync.trips?.all ?? const <Trip>[];
        final day = daySchools(sync, today), next = day.where((x) => sync.view(x.$2).status == StopStatus.waiting).firstOrNull?.$2.id;
        final list = [for (final x in day) if (_shown == _all || (sync.view(x.$2).status == StopStatus.waiting) == (_shown == _left)) x];
        final (name, count) = switch (_shown) { _done => ('cSchoolsDone', n.done), _left => ('cSchoolsLeft', n.left), _ => ('schoolsTab', day.length) };
        final of = [for (final trip in trips) if (list.any((x) => x.$1.id == trip.id)) trip];
        return WorkPage(over: t('today'), title: '${t(name)}: $count', bottom: [
          if (day.isNotEmpty) OutlinedButton.icon(key: const Key('see-map'), onPressed: () => s.go('map'), icon: const Icon(Icons.map_outlined), label: Text(t('seeMap'))),
        ], children: [
          const SendingState(),
          Parts([(_all, t('all'), day.length), (_done, t('tabDone'), n.done), (_left, t('left'), n.left)], _shown, (k) => setState(() => _shown = k)),
          if (list.isEmpty)
            Note(t(sync.trips == null ? 'noTripsYet' : day.isEmpty ? 'noTrips' : _shown == _done ? 'noneDoneYet' : 'noneLeftNow'), Tone.plain),
          for (final trip in of) ...[
            if (of.length > 1) Text('${t('trip')}, ${dayText(trip.day)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.quiet)),
            Lines([for (final x in list) if (x.$1.id == trip.id) StopLine(trip, sync.view(x.$2), next: x.$2.id == next)]),
          ],
          if (_shown != _done && n.left > 0) Total(t('totalLeft'), t('pads', num3(n.pads))),
          for (final trip in trips) _TripTile(trip),
          PickTile(
              key: const Key('history'), lead: const Dot(icon: Icons.history, back: Look.soft, ink: Look.main), title: t('workHistory'), sub: t('earlierTrips'),
              onTap: () => open<void>(c, const HistoryPage())),
          UpdateRow(s),
        ]);
      });
}

/// A whole trip: its vehicle, its people, and the way through all schools.
class _TripTile extends StatelessWidget {
  _TripTile(this.trip) : super(key: Key('trip-${trip.id}'));
  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t, order = trip.day.compareTo(isoDay(s.now()));
    final due = trip.stops.where((x) => x.status != StopStatus.skipped), done = due.where((x) => s.sync.view(x).status != StopStatus.waiting).length;
    return PickTile(
        lead: Dot(icon: Icons.local_shipping, back: order < 0 ? Look.orange : Look.main),
        title: order == 0 ? t('todaysTrip') : '${t(order < 0 ? 'late' : 'next')}, ${dayText(trip.day)}',
        sub: '${trip.vehicle ?? t('noVehicle')}, ${t('pads', num3(trip.totalPads))}\n${t('schoolsDone', done, due.length)}',
        onTap: () => open<void>(context, TripPage(trip.id)));
  }
}

/// The schools whose waste is collected, in the same way. A tab for a cleaner, a page behind the count for a driver.
class BinsPage extends StatefulWidget {
  const BinsPage({super.key, this.show});
  final String? show;

  @override
  State<BinsPage> createState() => _BinsPageState();
}

class _BinsPageState extends State<BinsPage> {
  late String _shown = _part(widget.show);

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, sync = s.sync, n = countBins(sync), jobs = sync.waste?.jobs ?? const <WasteJob>[];
        final list = [for (final j in jobs) if (switch (_shown) { _done => sync.bins(j).any((b) => b.done), _left => !sync.finished(j), _ => true }) j];
        final (name, count) = switch (_shown) { _done => ('cBinsDone', n.done), _left => ('cBinsLeft', n.left), _ => ('binsTab', n.done + n.left) };
        return WorkPage(over: t('today'), title: '${t(name)}: $count', children: [
          const SendingState(),
          Parts([(_all, t('all'), n.done + n.left), (_done, t('tabDone'), n.done), (_left, t('left'), n.left)], _shown, (k) => setState(() => _shown = k)),
          if (list.isEmpty) Note(t(sync.waste == null ? 'noWasteYet' : jobs.isEmpty ? 'noWork' : _shown == _done ? 'noneDoneYet' : 'noneLeftNow'), Tone.plain),
          if (list.isNotEmpty) Lines([for (final j in list) _JobLine(j)]),
          if (_shown != _left && n.bags > 0) Total(t('totalTaken'), bagsText(t, n.bags, n.grams)),
          UpdateRow(s),
        ]);
      });
}

class _JobLine extends StatelessWidget {
  _JobLine(this.job) : super(key: Key('job-${job.id}'));
  final WasteJob job;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t, bins = s.sync.bins(job), finished = s.sync.finished(job), order = job.dueOn.compareTo(isoDay(s.now()));
    return ListLine(
        lead: ExcludeSemantics(child: Image.asset(finished ? 'assets/bin_done.png' : 'assets/bin_todo.png', width: 42, height: 48)),
        title: job.school,
        lines: [?job.address, t('binsDone', bins.where((b) => b.done).length, bins.length)],
        tags: [
          finished ? Tag(t('finishedTag'), Tone.good) : order < 0 ? Tag('${t('late')}, ${dayText(job.dueOn)}', Tone.bad) : Tag(order == 0 ? t('today') : dayText(job.dueOn), Tone.watch),
        ],
        onTap: () => open<void>(context, CollectPage(job.id)));
  }
}

/// When the work was last loaded, and the button to do it now.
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
