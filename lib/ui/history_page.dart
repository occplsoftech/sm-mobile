import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../data/sync.dart';
import 'counts.dart';
import 'frame.dart';
import 'look.dart';
import 'services.dart';
import 'trip_page.dart';

/// The finished work: what was done on the trips of the day, also what is not sent yet, and the earlier trips from the server.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final List<Trip> _earlier = [];
  int _page = 0;
  bool _asked = false, _busy = false, _more = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    unawaited(_load(Services.of(context)));
  }

  Future<void> _load(Services s) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? why;
    List<Trip>? found;
    var total = 0;
    try {
      final p = await s.api.get('/api/smart/field/history?page=$_page') as Map<String, dynamic>;
      found = [for (final t in p['items'] as List) Trip(t as Map<String, dynamic>)];
      total = p['total'] as int;
    } on TryLater {
      why = s.t('noAnswer');
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      if (e.status != 404) why = s.t.answer(e.reason); // a server without this list
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = why;
      if (found == null) return;
      _page++;
      // a trip that ended meanwhile moves the pages
      _earlier.addAll(found.where((t) => _earlier.every((x) => x.id != t.id)));
      _more = found.isNotEmpty && _page * 20 < total;
    });
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, today = isoDay(s.now());
        final now = [for (final x in s.sync.trips?.all ?? const <Trip>[]) if (x.day.compareTo(today) <= 0 && _answered(s, x).isNotEmpty) x];
        final past = [for (final x in _earlier) if (now.every((n) => n.id != x.id)) x];
        return WorkPage(title: t('workHistory'), children: [
          for (final x in now) TripReport(x),
          Text(t('earlierTrips'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          for (final x in past)
            PickTile(
                key: Key('past-${x.id}'), lead: const Dot(icon: Icons.local_shipping, back: Look.green), title: dayText(x.day),
                sub: [
                  [?x.routeName, x.vehicle ?? t('noVehicle')].join(', '),
                  '${t('schoolsDone', _served(x), x.stops.where((i) => i.status != StopStatus.skipped).length)}, ${t('pads', num3(_given(x)))}',
                ].join('\n'),
                onTap: () => unawaited(open<void>(c, PastTripPage(x)))),
          if (_busy) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
          else if (_error != null) ...[
            Note(_error!, Tone.watch, icon: Icons.cloud_off_outlined),
            OutlinedButton.icon(key: const Key('again'), onPressed: () => _load(s), icon: const Icon(Icons.refresh), label: Text(t('tryAgain'))),
          ] else if (_more) OutlinedButton(key: const Key('more-trips'), onPressed: () => _load(s), child: Text(t('showMore')))
          else if (past.isEmpty) Note(t('noEarlier'), Tone.plain),
        ]);
      });

  static List<Stop> _answered(Services s, Trip x) =>
      [for (final i in x.stops) if (const [StopStatus.delivered, StopStatus.notServed].contains(s.sync.view(i).status)) i];
  static int _served(Trip x) => x.stops.where((i) => i.status == StopStatus.delivered).length;
  static int _given(Trip x) => x.stops.fold(0, (n, i) => n + (i.givenPads ?? 0));
}

/// An earlier trip.
class PastTripPage extends StatelessWidget {
  const PastTripPage(this.trip, {super.key});
  final Trip trip;

  @override
  Widget build(BuildContext context) => WorkPage(title: dayText(trip.day), children: [TripReport(trip)]);
}

/// What was done on a trip: the way, the vehicle, and every school with what it got and when.
class TripReport extends StatelessWidget {
  const TripReport(this.trip, {super.key});
  final Trip trip;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, all = [for (final x in trip.stops) if (x.status != StopStatus.skipped) s.sync.view(x)];
        final given = all.fold<int>(0, (n, v) => n + (_pads(v) ?? 0)), served = all.where((v) => v.status == StopStatus.delivered).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14), decoration: Look.box(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Fact(t('date'), dayText(trip.day)),
                if (trip.routeName != null) Fact(t('routeName'), trip.routeName!),
                Fact(t('vehicle'), trip.vehicle ?? t('noVehicle')),
                if (trip.departedAt != null) Fact(t('startedAt'), timeText(trip.departedAt!)),
                Fact(t('given'), '${t('pads', num3(given))}, ${t('schoolsDone', served, all.length)}'),
              ])),
          Lines([for (final v in all) _line(s, v)]),
        ]);
      });

  static int? _pads(StopView v) => v.unsent?.body['givenPads'] as int? ?? v.stop.givenPads;

  static Widget _line(Services s, StopView v) {
    final t = s.t, x = v.stop, got = v.status == StopStatus.delivered, at = v.unsent?.madeAt ?? x.deliveredAt;
    final why = v.reason;
    return ListLine(
        lead: got ? const Dot(icon: Icons.check, back: Look.green, size: 42) : Dot(icon: v.status == StopStatus.notServed ? Icons.priority_high : Icons.schedule, back: Look.orange, size: 42),
        title: x.name,
        lines: [
          if (got) [t('givenLine', num3(_pads(v) ?? 0)), if (at != null) timeText(at)].join(', ') else if (why != null) t.reason(why),
          if (got && x.deliveryNo != null) x.deliveryNo!,
        ],
        tags: stopTags(s, v));
  }
}
