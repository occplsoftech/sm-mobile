import 'package:flutter/material.dart';

import '../data/local_db.dart';
import 'collect_page.dart';
import 'look.dart';
import 'services.dart';
import 'stop_page.dart';

/// What was saved on the phone and is not at the server yet.
class EntriesPage extends StatelessWidget {
  const EntriesPage({super.key});

  Future<void> _remove(BuildContext c, Services s, Entry e) async {
    final yes = await showDialog<bool>(
        context: c,
        builder: (d) => AlertDialog(content: Text(s.t('removeAsk'), style: const TextStyle(fontSize: 17)), actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.t('cancel'))),
              TextButton(key: const Key('remove-yes'), onPressed: () => Navigator.pop(d, true), child: Text(s.t('remove'))),
            ]));
    if (yes == true) await s.sync.remove(e);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, sync = s.sync;
        return Scaffold(
            appBar: AppBar(title: Text(t('entries'))),
            body: Sheet(children: [
              if (sync.offline) Note(t('offline'), Tone.watch, icon: Icons.cloud_off_outlined),
              if (sync.entries.isEmpty) Note(t('noEntries'), Tone.good, icon: Icons.check_circle_outline),
              for (final e in sync.entries) _card(c, s, e),
              if (sync.unsent > 0)
                FilledButton.icon(
                    key: const Key('send-now'), onPressed: sync.busy ? null : sync.run, icon: const Icon(Icons.send),
                    label: Text(t(sync.busy ? 'sending' : 'sendNow'))),
            ]));
      });

  Widget _card(BuildContext c, Services s, Entry e) {
    final t = s.t, no = e.state == EntryState.refused, stop = e.stopId;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
              Text(t(switch (e.kind) { EntryKind.start => 'kStart', EntryKind.notStarted => 'kNotStarted', EntryKind.deliver => 'kDeliver', EntryKind.notServed => 'kNotServed',
                    EntryKind.come => 'aMarked', EntryKind.leave => 'aEnd',
                    EntryKind.bin => switch (e.body['result']) { 'COLLECTED' => 'kBags', 'NO_WASTE' => 'kNoWaste', _ => 'kMissed' } }),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              if (e.school != null) Text(e.school!, style: const TextStyle(fontSize: 16)),
              Text(whenText(e.madeAt), style: const TextStyle(color: Look.quiet)),
              if (!no) Align(alignment: Alignment.centerLeft, child: Tag(t('unsentTag'), Tone.watch)),
              if (no) ...[
                Note('${t('whyRefused')}\n${t.answer(e.error ?? '')}', Tone.bad),
                Row(spacing: 8, children: [
                  if (stop != null)
                    Expanded(child: FilledButton(onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => e.kind == EntryKind.bin ? CollectPage(e.tripId) : StopPage(e.tripId, stop))), child: Text(t('correct')))),
                  Expanded(child: OutlinedButton(key: Key('remove-${e.id}'), onPressed: () => _remove(c, s, e), child: Text(t('remove')))),
                ]),
              ],
            ])));
  }
}
