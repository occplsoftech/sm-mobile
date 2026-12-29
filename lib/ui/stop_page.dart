import 'package:flutter/material.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import '../i18n/texts.dart';
import 'deliver_page.dart';
import 'home_page.dart';
import 'look.dart';
import 'services.dart';
import 'trip_page.dart';

class StopPage extends StatelessWidget {
  const StopPage(this.tripId, this.stopId, {super.key});
  final int tripId, stopId;

  Future<void> _open(BuildContext c, Services s, Uri link) async {
    final done = await s.openLink(link);
    if (!done && c.mounted) say(c, s.t('cannotOpen'));
  }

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
              if (phone != null)
                OutlinedButton.icon(key: const Key('call'), onPressed: () => _open(c, s, Uri(scheme: 'tel', path: phone)),
                    icon: const Icon(Icons.call), label: Text('${t('call')} $phone')),
              if (stop.lat != null && stop.lng != null)
                OutlinedButton.icon(key: const Key('directions'),
                    onPressed: () => _open(c, s, Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${stop.lat},${stop.lng}')),
                    icon: const Icon(Icons.directions), label: Text(t('directions'))),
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
                    OutlinedButton(key: const Key('not-served'), onPressed: () => showNotServed(c, s, trip, stop, view.refused?.id), child: Text(t('markNotServed'))),
                ],
              ],
            ]));
      });
}

Future<void> showNotServed(BuildContext c, Services s, Trip trip, Stop stop, int? instead) => showModalBottomSheet<void>(
    context: c, isScrollControlled: true, useSafeArea: true, showDragHandle: true, builder: (_) => _NotServed(trip, stop, instead));

class _NotServed extends StatefulWidget {
  const _NotServed(this.trip, this.stop, this.instead);
  final Trip trip;
  final Stop stop;
  final int? instead;

  @override
  State<_NotServed> createState() => _NotServedState();
}

class _NotServedState extends State<_NotServed> {
  final _other = TextEditingController();
  bool _writes = false, _short = false, _saved = false;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  Future<void> _save(Services s, String reason) async {
    if (_saved) return;
    _saved = true;
    final nav = Navigator.of(context), page = context, text = s.t('saved');
    await s.sync.add(
        Entry(
            key: s.newId(), mobile: s.api.person!.mobile, kind: EntryKind.notServed, tripId: widget.trip.id, stopId: widget.stop.id,
            school: widget.stop.name, madeAt: s.now(), body: {
              'reason': reason, 'tripVersion': widget.trip.version, 'plannedPads': widget.stop.pads, 'takenAt': s.now().toUtc().toIso8601String(),
            }),
        instead: widget.instead);
    if (page.mounted) say(page, text);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t;
    return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Sheet(children: [
          Text(t('whyNot'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          for (final r in reasonsShown)
            OutlinedButton(key: Key(r), onPressed: () => _save(s, englishReason(r)), child: Text(t(r))),
          if (!_writes) OutlinedButton(key: const Key('rOther'), onPressed: () => setState(() => _writes = true), child: Text(t('rOther'))),
          if (_writes) ...[
            TextField(
                key: const Key('reason'), controller: _other, autofocus: true, maxLength: 300, minLines: 2, maxLines: 4, style: const TextStyle(fontSize: 18),
                decoration: InputDecoration(labelText: t('rOther'), errorText: _short ? t('reasonShort') : null)),
            FilledButton(
                key: const Key('save-reason'),
                onPressed: () => _other.text.trim().length < 3 ? setState(() => _short = true) : _save(s, _other.text.trim()), child: Text(t('save'))),
          ],
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
        ]));
  }
}
