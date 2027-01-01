import 'dart:async';

import 'package:flutter/material.dart';

import '../api/waste.dart';
import '../data/local_db.dart';
import '../data/sync.dart';
import '../device/place.dart';
import '../i18n/texts.dart';
import 'come_first.dart';
import 'home_page.dart';
import 'look.dart';
import 'reasons.dart';
import 'safe_page.dart';
import 'scan_page.dart';
import 'services.dart';

/// "2 bags, 1.25 kg", "No waste" or "Could not collect".
String resultText(Texts t, WasteBin b) => switch (b.result) {
      BinResult.noWaste => t('noWaste'),
      BinResult.notCollected => t('couldNot'),
      _ => [b.bags == 1 ? t('bagLine') : t('bagsLine', b.bags), if (b.grams != null) t('kgLine', kgText(b.grams!))].join(', '),
    };

/// What every entry of a dustbin says of when and where.
Map<String, dynamic> spot(Services s, Fix? fix) => {
      'takenAt': s.now().toUtc().toIso8601String(),
      if (fix != null) ...{'lat': fix.lat, 'lng': fix.lng, 'accuracy': fix.accuracy, 'mocked': fix.mocked, 'locationAt': fix.at.toUtc().toIso8601String()},
    };

/// Asks why the waste of a dustbin was not collected, and saves it.
Future<Entry?> missBin(BuildContext c, Services s, WasteJob job, BinView v) {
  final finding = soon(s.place.find());
  return showReasons(c, s.t('whyMissed'), wasteReasons, (reason) async {
    final at = s.now(), entry = missedEntry(s, job, v.bin, reason, at, await finding, await worn(s));
    await s.sync.add(entry, instead: v.refused?.id);
    return entry;
  });
}

Entry missedEntry(Services s, WasteJob job, WasteBin bin, String reason, DateTime at, Fix? fix, Map<String, dynamic> worn) => Entry(
    key: s.newId(), mobile: s.api.person!.mobile, kind: EntryKind.bin, tripId: job.id, stopId: bin.id, school: '${job.school}, ${s.t('bin', bin.no)}', madeAt: at,
    body: {...spot(s, fix), 'takenAt': at.toUtc().toIso8601String(), 'result': 'NOT_COLLECTED', 'binId': bin.id, 'reason': reason, ...worn});

/// A dustbin with its number, green when it is done.
class BinPicture extends StatelessWidget {
  const BinPicture(this.no, {super.key, required this.done, this.width = 48});
  final int no;
  final bool done;
  final double width;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: SizedBox(
          width: width, height: width * 1.15,
          child: Stack(children: [
            Image.asset(done ? 'assets/bin_done.png' : 'assets/bin_todo.png', width: width, height: width * 1.15),
            Positioned(
                left: width * .3, top: width * .467, width: width * .4, height: width * .4,
                child: FittedBox(child: Text('$no', style: TextStyle(fontWeight: FontWeight.w700, color: done ? Look.greenInk : Look.main)))),
          ])));
}

/// One waste request: the school and its dustbins.
class CollectPage extends StatelessWidget {
  const CollectPage(this.jobId, {super.key});
  final int jobId;

  Future<void> _missed(BuildContext c, Services s, WasteJob job, BinView v) async {
    final entry = await missBin(c, s, job, v);
    if (entry != null && c.mounted) say(c, s.t('saved'));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, job = s.sync.waste?.job(jobId);
        if (job == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [const SendingState(), Note(t('jobNotYours'), Tone.watch)]));
        final bins = s.sync.bins(job), done = bins.where((b) => b.done).length, finished = s.sync.finished(job), must = s.sync.mustCome;
        void scan({bool typed = false}) =>
            Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => ScanPage(jobId, typed: typed)));
        return Scaffold(
            appBar: AppBar(title: Text(job.school)),
            body: Sheet(children: [
              const SendingState(),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                        Text(job.school, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        for (final line in [
                          job.address, '${job.requestNo}, ${dayText(job.dueOn)}',
                          if (job.opens != null && job.closes != null) t('hours', job.opens, job.closes), job.contactName,
                        ].nonNulls) Text(line, style: const TextStyle(fontSize: 16)),
                        Text(t('binsDone', done, bins.length), style: const TextStyle(fontSize: 16, color: Look.quiet)),
                        ExcludeSemantics(
                            child: LinearProgressIndicator(
                                value: bins.isEmpty ? 0 : done / bins.length, minHeight: 8, color: Look.green, borderRadius: BorderRadius.circular(4))),
                      ]))),
              if (finished) Note(t(bins.any((b) => b.bin.bags > 0) ? 'schoolDone' : 'schoolDoneNoBags'), Tone.good, icon: Icons.check_circle_outline)
              else if (must) const ComeFirst()
              else ...[
                FilledButton.icon(
                    key: const Key('scan'), onPressed: scan, icon: const Icon(Icons.qr_code_scanner, size: 28), label: Text(t('scan'))),
                OutlinedButton(key: const Key('type'), onPressed: () => scan(typed: true), child: Text(t('typeCode'))),
              ],
              for (final v in bins) _bin(c, s, job, v),
              if (!finished) ...contactButtons(c, s, job.contactPhone, job.lat, job.lng),
            ]));
      });

  Widget _bin(BuildContext c, Services s, WasteJob job, BinView v) {
    final t = s.t, b = v.bin;
    return Card(
        key: Key('bin-${b.id}'),
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: [
              BinPicture(b.no, done: v.done && b.result != BinResult.notCollected),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
              Text('${t('bin', b.no)}, ${b.washroom}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (!v.done) Tag(t('waiting'), Tone.watch)
                else Tag(resultText(t, b), b.result == BinResult.notCollected ? Tone.bad : Tone.good),
                if (v.unsent != null) Tag(t('unsentTag'), Tone.watch),
                if (v.refused != null) Tag(t('refusedTag'), Tone.bad),
              ]),
              if (b.reason != null) Text(t.reason(b.reason!), style: const TextStyle(fontSize: 16)),
              if (v.refused != null) Note('${t('whyRefused')}\n${t.answer(v.refused!.error ?? '')}', Tone.bad),
              if (!v.done && job.waiting && !s.sync.mustCome)
                Align(alignment: Alignment.centerLeft,
                    child: TextButton(key: Key('missed-${b.id}'), onPressed: () => unawaited(_missed(c, s, job, v)), child: Text(t('couldNot')))),
              ])),
            ])));
  }
}
