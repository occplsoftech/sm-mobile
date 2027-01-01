import 'package:flutter/material.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import '../i18n/texts.dart';
import 'come_first.dart';
import 'deliver_page.dart';
import 'frame.dart';
import 'home_page.dart';
import 'look.dart';
import 'reasons.dart';
import 'services.dart';
import 'trip_page.dart';

class StopPage extends StatelessWidget {
  const StopPage(this.tripId, this.stopId, {super.key});
  final int tripId, stopId;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, trip = s.sync.trips?.trip(tripId), stop = trip?.stop(stopId);
        if (trip == null || stop == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('sNotYours'), Tone.watch)]));
        final view = s.sync.view(stop), out = s.sync.departed(trip), phone = stop.contactPhone;
        final mine = view.unsent?.kind == EntryKind.deliver ? view.unsent!.body : null;
        final given = mine?['givenPads'] ?? stop.givenPads;
        final why = view.reason, photoAt = mine == null ? stop.photoAddress : mine['address'];
        return Scaffold(
            appBar: AppBar(title: Text('${stop.seq}. ${stop.name}')),
            body: Sheet(children: [
              const SendingState(),
              if (view.refused != null)
                Note('${t('whyRefused')}\n${t.answer(view.refused!.error ?? '')}', Tone.bad, icon: Icons.error_outline),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                        Wrap(spacing: 6, runSpacing: 4, children: stopTags(s, view)),
                        Text(stop.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        for (final line in [
                          stop.address, if (stop.expectedAt != null) t('expected', stop.expectedAt),
                          if (stop.opens != null && stop.closes != null) t('hours', stop.opens, stop.closes),
                          if (stop.orderNo != null) t('order', stop.orderNo), stop.contactName,
                        ].nonNulls) Text(line, style: const TextStyle(fontSize: 16)),
                      ]))),
              ...contactButtons(c, s, phone, stop.lat, stop.lng),
              if (view.status == StopStatus.delivered && given != null) Note(t('givenLine', given), Tone.good, icon: Icons.check_circle_outline),
              if (view.status == StopStatus.delivered && photoAt != null) Note(t('photoAt', photoAt), Tone.plain, icon: Icons.place_outlined),
              if (why != null && view.status != StopStatus.delivered) Note(t.reason(why), Tone.watch),
              if (view.open) ...[
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t('toGive'), style: const TextStyle(color: Look.quiet, fontSize: 16)),
                          Text(t('pads', stop.pads), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                          Text([t('packets', stop.packets), ?cartonsText(t, stop.cartons)].join(', '), style: const TextStyle(fontSize: 17)),
                        ]))),
                if (!trip.loaded) Note(t('notLoaded'), Tone.watch)
                else if (s.sync.mustCome) const ComeFirst()
                else if (!out) Note(t('startFirst'), Tone.watch)
                else ...[
                  FilledButton.icon(
                      key: const Key('give'), icon: const Icon(Icons.volunteer_activism), label: Text(t('givePads')),
                      onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => DeliverPage(tripId: trip.id, stopId: stop.id)))),
                  if (view.status == StopStatus.waiting)
                    OutlinedButton(key: const Key('not-served'), onPressed: () async {
                      final entry = await showNotServed(c, s, trip, stop, view.refused?.id);
                      if (entry != null && c.mounted) say(c, t('saved'));
                    }, child: Text(t('markNotServed'))),
                ],
              ],
            ]));
      });
}

/// Asks why a school got no pads, and saves it.
Future<Entry?> showNotServed(BuildContext c, Services s, Trip trip, Stop stop, int? instead) => showReasons(c, s.t('whyNot'), reasons, (reason) async {
      final entry = notServed(s, trip, stop, reason);
      await s.sync.add(entry, instead: instead);
      return entry;
    });

Entry notServed(Services s, Trip trip, Stop stop, String reason) => Entry(
        key: s.newId(), mobile: s.api.person!.mobile, kind: EntryKind.notServed, tripId: trip.id, stopId: stop.id, school: stop.name, madeAt: s.now(), body: {
      'reason': reason, 'tripVersion': trip.version, 'plannedPads': stop.pads, 'takenAt': s.now().toUtc().toIso8601String(),
    });

/// The whole trip: each school that waits, or, while the pads are not loaded, the trip itself.
List<Entry> tripNotDone(Services s, Trip trip, String reason) => trip.loaded
    ? [for (final x in trip.stops) if (s.sync.view(x).status == StopStatus.waiting) notServed(s, trip, x, reason)]
    : [
        Entry(
            key: s.newId(), mobile: s.api.person!.mobile, kind: EntryKind.notStarted, tripId: trip.id, school: trip.routeName ?? trip.hubName, madeAt: s.now(),
            body: {'reason': reason, 'takenAt': s.now().toUtc().toIso8601String()}),
      ];

/// Beside the start of a trip: it cannot be done.
class UnableButton extends StatelessWidget {
  const UnableButton(this.trip, {super.key});
  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return OutlinedButton.icon(
        key: const Key('unable'), icon: const Icon(Icons.block), label: Text(s.t('unable')),
        onPressed: () async {
          final said = ScaffoldMessenger.of(context), text = s.t('saved');
          final done = await showReasons(context, s.t('whyTrip'), [for (final r in tripReasons) if (r != 'rHub' || !trip.loaded) r], (reason) async {
            await s.sync.addAll(tripNotDone(s, trip, reason));
            return true;
          });
          if (done == true) said.showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(text, style: const TextStyle(fontSize: 16))));
        });
  }
}
