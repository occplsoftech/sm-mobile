import 'dart:async';

import 'package:flutter/material.dart';

import '../api/models.dart';
import '../api/waste.dart';
import '../data/local_db.dart';
import '../device/place.dart';
import '../i18n/texts.dart';
import 'attend_page.dart';
import 'collect_page.dart';
import 'frame.dart';
import 'look.dart';
import 'reasons.dart';
import 'safe_page.dart';
import 'services.dart';
import 'stop_page.dart';

/// Something that was to be done by the end of the day: a school, a dustbin, or a trip whose pads are not loaded.
class Pending {
  const Pending(this.key, this.title, this.line, this.icon, this.reasons, this.entries);
  final String key, title, line;
  final IconData icon;
  final List<String> reasons;
  final List<Entry> Function(String reason, DateTime at, Fix? fix, Map<String, dynamic> worn) entries;
}

/// All that is left up to [day]. Waste that is due later is no work of the day.
List<Pending> pendingWork(Services s, String day) {
  final t = s.t, sync = s.sync;
  return [
    for (final trip in sync.hasTrips ? sync.trips?.all ?? const <Trip>[] : const <Trip>[])
      if (trip.day.compareTo(day) <= 0 && trip.stops.any((x) => sync.view(x).status == StopStatus.waiting))
        if (!trip.loaded)
          Pending('trip-${trip.id}', '${t('trip')}, ${dayText(trip.day)}', [t('notLoadedTrip'), ?trip.routeName].join(', '), Icons.local_shipping, tripReasons,
              (reason, _, _, _) => tripNotDone(s, trip, reason))
        else
          for (final x in trip.stops)
            if (sync.view(x).status == StopStatus.waiting)
              Pending('stop-${x.id}', x.name, t('pads', num3(x.pads)), Icons.school, reasons, (reason, _, _, _) => [notServed(s, trip, x, reason)]),
    for (final job in sync.hasWaste ? sync.waste?.jobs ?? const <WasteJob>[] : const <WasteJob>[])
      if (job.dueOn.compareTo(day) <= 0 && !sync.finished(job))
        for (final b in sync.bins(job))
          if (!b.done)
            Pending('bin-${b.bin.id}', '${t('bin', b.bin.no)}, ${b.bin.washroom}', job.school, Icons.delete_outline, wasteReasons,
                (reason, at, fix, worn) => [missedEntry(s, job, b.bin, reason, at, fix, worn)]),
  ];
}

/// Before the end of the day: a reason for everything that is left. They are saved together with the end, which is sent last.
class EndPage extends StatefulWidget {
  const EndPage(this.day, {super.key});
  final String day;

  @override
  State<EndPage> createState() => _EndPageState();
}

class _EndPageState extends State<EndPage> {
  final _why = <String, String>{};
  bool _saving = false;

  Future<void> _ask(Services s, Iterable<Pending> of, List<String> choices) async {
    final reason = await showReasons<String>(context, s.t('giveReason'), choices, (r) async => r);
    if (reason != null && mounted) setState(() => _why.addAll({for (final p in of) p.key: reason}));
  }

  Future<void> _end(Services s, List<Pending> left) async {
    setState(() => _saving = true);
    final at = s.now(), nav = Navigator.of(context), wear = await worn(s), fix = await soon(s.place.find(), placeWait);
    final end = attendEntry(s, EntryKind.leave, at, fix);
    await s.sync.addAll([for (final p in left) ...p.entries(_why[p.key]!, at, fix, wear), end]);
    if (mounted) unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => AttendDonePage(end))));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, left = pendingWork(s, widget.day), ready = left.every((p) => _why.containsKey(p.key));
        return WorkPage(title: t('aEnd'), bottom: [
          FilledButton.icon(
              key: const Key('end-yes'), onPressed: ready && !_saving ? () => _end(s, left) : null,
              icon: _saving ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3)) : const Icon(Icons.home_outlined, size: 28),
              label: Text(t(_saving ? 'aEnding' : 'aEnd'))),
        ], children: [
          if (left.isNotEmpty) Question(t('endLeft')),
          if (left.length > 1)
            OutlinedButton.icon(
                key: const Key('why-all'), onPressed: _saving ? null : () => _ask(s, left, const ['rTime', 'rBreakdown', 'rRoad']),
                icon: const Icon(Icons.done_all), label: Text(t('reasonAll'))),
          for (final p in left)
            PickTile(
                key: Key('why-${p.key}'), lead: Dot(icon: p.icon, back: _why[p.key] == null ? Look.orange : Look.green), title: p.title,
                sub: '${p.line}\n${_why[p.key] == null ? t('giveReason') : t.reason(_why[p.key]!)}', onTap: _saving ? null : () => _ask(s, [p], p.reasons)),
        ]);
      });
}
