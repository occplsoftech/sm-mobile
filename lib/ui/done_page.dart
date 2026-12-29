import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import 'collect_page.dart';
import 'look.dart';
import 'scan_page.dart';
import 'services.dart';
import 'stop_page.dart';
import 'work.dart';

/// Says that an entry was saved and what comes next. When the server refuses the entry while the person looks at it, it says that instead.
class DonePage extends StatelessWidget {
  const DonePage({super.key, required this.entry, required this.line});
  final Entry entry;

  /// What was saved, in a few words.
  final String line;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, bin = entry.kind == EntryKind.bin;
        final now = s.sync.entries.where((e) => e.key == entry.key).firstOrNull, refused = now?.state == EntryState.refused;
        final job = bin ? s.sync.waste?.job(entry.tripId) : null, trip = bin ? null : s.sync.trips?.trip(entry.tripId);
        final moreBins = job != null && !s.sync.finished(job), next = todo(s.sync, isoDay(s.now())).firstOrNull;
        final tripDone = trip != null && trip.stops.every((x) => s.sync.view(x).status != StopStatus.waiting);
        final hint = job != null && !moreBins ? t(s.sync.bins(job).any((b) => b.bin.bags > 0) ? 'schoolDone' : 'schoolDoneNoBags') : tripDone ? t('allDone') : null;
        void home() => Navigator.of(c).popUntil((r) => r.isFirst);
        void correct() {
          home();
          unawaited(Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => bin ? CollectPage(entry.tripId) : StopPage(entry.tripId, entry.stopId!))));
        }

        final (back, box) = refused ? (Look.pinkDark, const Color(0xff7a0040)) : (Look.green, Look.greenInk);
        const white = TextStyle(color: Colors.white, fontSize: 18);
        return AnnotatedRegion(
            value: SystemUiOverlayStyle.light,
            child: Scaffold(
                backgroundColor: back,
                body: SafeArea(
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(
                              child: Center(
                                  child: SingleChildScrollView(
                                      child: Column(spacing: 14, children: [
                            Container(
                                width: 150, height: 150,
                                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                child: Icon(refused ? Icons.priority_high : Icons.check, size: 100, color: back)),
                            Semantics(
                                liveRegion: true,
                                child: Text(t(refused ? 'refusedTag' : 'saved'), textAlign: TextAlign.center, style: white.copyWith(fontSize: 34, fontWeight: FontWeight.w700))),
                            Text(line, textAlign: TextAlign.center, style: white),
                            if (refused) Text('${t('whyRefused')}\n${t.answer(now!.error ?? '')}', textAlign: TextAlign.center, style: white)
                            else ...[_Sent(waits: now != null), if (hint != null) Text(hint, textAlign: TextAlign.center, style: white)],
                          ])))),
                          const SizedBox(height: 12),
                          if (!refused && !moreBins && next != null)
                            Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                                decoration: BoxDecoration(color: box, borderRadius: BorderRadius.circular(24)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(t(next.school == null ? 'nextWork' : 'nextSchool'), style: white.copyWith(fontSize: 15)),
                                  Text(next.school ?? t('startTrip'), maxLines: 2, overflow: TextOverflow.ellipsis, style: white.copyWith(fontSize: 20, fontWeight: FontWeight.w700)),
                                ])),
                          FilledButton.icon(
                              key: const Key('go-on'),
                              style: FilledButton.styleFrom(backgroundColor: Look.yellow, foregroundColor: Look.ink),
                              icon: const Icon(Icons.chevron_right, size: 28),
                              onPressed: refused ? correct
                                  : moreBins ? () => Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (_) => ScanPage(job.id)))
                                  : home,
                              label: Text(t(refused ? 'correct' : moreBins ? 'nextBin' : next != null ? 'nextWork' : 'ok'))),
                        ])))));
      });
}

class _Sent extends StatelessWidget {
  const _Sent({required this.waits});
  final bool waits;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), later = waits && !s.sync.busy;
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(color: waits ? Look.yellow : Look.greenSoft, borderRadius: BorderRadius.circular(24)),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
          Icon(later ? Icons.cloud_off_outlined : waits ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined, size: 22, color: waits ? Look.ink : Look.greenInk),
          Flexible(
              child: Text(s.t(later ? 'sendsLater' : waits ? 'sending' : 'sent'),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: waits ? Look.ink : Look.greenInk))),
        ]));
  }
}
