import 'dart:async';

import 'package:flutter/material.dart';

import '../api/desk.dart';
import 'frame.dart';
import 'look.dart';
import 'manager_page.dart';
import 'services.dart';

enum _Tab { give, given, done }

/// The waste requests of the hub: several can be given to one person at once, also those that someone already has.
class HubWastePage extends StatefulWidget {
  const HubWastePage({super.key});

  @override
  State<HubWastePage> createState() => _HubWastePageState();
}

class _HubWastePageState extends State<HubWastePage> {
  var _tab = _Tab.give;
  final _chosen = <int>{};

  Future<void> _choose(List<int> ids) async {
    final done = await open<bool>(context, CollectorPage(ids));
    if (done == true && mounted) setState(_chosen.clear);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), done = _tab == _Tab.done;
        final list = switch (_tab) { _Tab.give => desk?.toGive, _Tab.given => desk?.given, _Tab.done => desk?.collected } ?? const <HubRequest>[];
        final ids = [for (final r in list) if (_chosen.contains(r.id)) r.id];
        return WorkPage(title: t('wasteWork'), bottom: [
          if (!done && ids.isNotEmpty)
            FilledButton.icon(key: const Key('choose'), onPressed: () => _choose(ids), icon: const Icon(Icons.chevron_right, size: 28),
                label: Text(ids.length == 1 ? t('giveWorkOne') : t('giveWork', ids.length))),
        ], children: [
          const DeskState(),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (tab, key, text, n) in [
              (_Tab.give, 'tab-give', 'tabGive', desk?.toGive.length ?? 0), (_Tab.given, 'tab-given', 'tabGiven', desk?.given.length ?? 0),
              (_Tab.done, 'tab-done', 'tabDone', desk?.collectedTotal ?? 0),
            ])
              ChoiceChip(
                  key: Key(key), label: Text('${t(text)} $n'), selected: _tab == tab, showCheckmark: false, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                  side: BorderSide.none, shape: const StadiumBorder(), backgroundColor: Look.tile, selectedColor: Look.pink,
                  labelStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _tab == tab ? Colors.white : Look.ink),
                  onSelected: (_) => setState(() {
                        _tab = tab;
                        _chosen.clear();
                      })),
          ]),
          if (list.isEmpty) Note(t(done ? 'noneDone' : _tab == _Tab.give ? 'nothingToGive' : 'noneGiven'), Tone.plain),
          for (final r in list)
            if (done)
              PickTile(
                  lead: const Dot(icon: Icons.check, back: Look.green), title: r.school,
                  sub: [dayText(r.finishedAt == null ? r.dueOn : isoDay(r.finishedAt!.toLocal())), r.bags == 0 ? t('noBags') : bagsText(t, r.bags, r.grams)].join(', '))
            else
              PickTile(
                  key: Key('request-${r.id}'), on: ids.contains(r.id), title: r.school,
                  lead: r.collector == null ? const Dot(icon: Icons.delete_outline, back: Look.pinkSoft, ink: Look.pinkInk) : Dot.of(r.collector!),
                  sub: [if (r.late) t('late'), dayText(r.dueOn), binsText(t, r.bins), if (r.given) r.collector].join(', '),
                  onTap: () => setState(() => _chosen.contains(r.id) ? _chosen.remove(r.id) : _chosen.add(r.id))),
        ]);
      });
}

/// Who goes for the waste of the chosen schools. Ends with true when it was given.
class CollectorPage extends StatefulWidget {
  const CollectorPage(this.requests, {super.key});
  final List<int> requests;

  @override
  State<CollectorPage> createState() => _CollectorPageState();
}

class _CollectorPageState extends State<CollectorPage> with Sending {
  int? _who;

  Future<void> _assign(Member m) async {
    final nav = Navigator.of(context), s = Services.of(context);
    final done = await send((api) => api.post('/api/smart/collect/requests/assign', {'ids': widget.requests, 'collectorId': m.id}));
    if (!done || !mounted) return;
    say(context, s.t('workGiven', m.name));
    nav.pop(true);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), all = desk?.collectors ?? const <Member>[], who = all.where((m) => m.id == _who).firstOrNull;
        return WorkPage(title: t('whoCollects'), bottom: [
          ...problem,
          FilledButton.icon(key: const Key('assign'), onPressed: who == null || busy ? null : () => _assign(who), icon: const Icon(Icons.check, size: 28),
              label: Text(who == null ? t('chooseSomeone') : t('giveTo', who.name))),
        ], children: [
          if (all.isEmpty) Note(t('noCollectors'), Tone.watch),
          for (final m in all)
            PickTile(
                key: Key('person-${m.id}'), lead: Dot.of(m.name), title: m.name, on: _who == m.id, onTap: busy ? null : () => setState(() => _who = m.id),
                sub: '${t(roleTexts[m.role]!)}, ${desk!.openJobs(m) == 0 ? t('noOpenWork') : t('openWork', desk.openJobs(m))}'),
        ]);
      });
}
