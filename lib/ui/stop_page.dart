import 'package:flutter/material.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import '../i18n/texts.dart';
import 'deliver_page.dart';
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
        final given = mine?['givenPads'] ?? stop.givenPads, left = mine?['leftPads'] ?? stop.leftPads;
        final why = view.unsent?.kind == EntryKind.notServed ? view.unsent!.body['reason'] as String : stop.reason;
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
              if (view.status == StopStatus.delivered && given != null) Note(t('givenLine', given, left), Tone.good, icon: Icons.check_circle_outline),
              if (why != null && view.status != StopStatus.delivered) Note(t.reason(why), Tone.watch),
              if (view.open) ...[
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t('toGive'), style: const TextStyle(color: Look.quiet, fontSize: 16)),
                          Text(t('pads', stop.pads), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                          Text(t('packets', stop.packets), style: const TextStyle(fontSize: 17)),
                        ]))),
                if (!trip.loaded) Note(t('notLoaded'), Tone.watch)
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
      final entry = Entry(
          key: s.newId(), mobile: s.api.person!.mobile, kind: EntryKind.notServed, tripId: trip.id, stopId: stop.id, school: stop.name, madeAt: s.now(), body: {
        'reason': reason, 'tripVersion': trip.version, 'plannedPads': stop.pads, 'takenAt': s.now().toUtc().toIso8601String(),
      });
      await s.sync.add(entry, instead: instead);
      return entry;
    });
