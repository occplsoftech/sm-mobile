import 'dart:async';

import 'package:flutter/material.dart';

import '../api/attend.dart';
import '../i18n/texts.dart';
import 'frame.dart';
import 'look.dart';
import 'services.dart';

const leaveKinds = ['CASUAL', 'SICK', 'OTHER'];

/// 21-12 to 22-12, or one day. The year only when it is another one.
String leaveDays(Texts t, LeaveAsked l, DateTime now) {
  String day(String iso) => iso.startsWith('${now.year}-') ? dayText(iso).substring(0, 5) : dayText(iso);
  return l.first == l.last ? day(l.first) : t('aFromTo', day(l.first), day(l.last));
}

(String, Tone) leaveState(LeaveAsked l) => ('l${l.status}', switch (l.status) { 'YES' => Tone.good, 'NO' => Tone.bad, 'WAITING' => Tone.watch, _ => Tone.plain });

/// Asks the manager for leave, and shows what was asked before. Needs the network.
class LeavePage extends StatefulWidget {
  const LeavePage({super.key});

  @override
  State<LeavePage> createState() => _LeavePageState();
}

class _LeavePageState extends State<LeavePage> with Sending {
  final _reason = TextEditingController();
  DateTime? _first, _last;
  String? _kind, _key;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// What is asked changed, so it is another request than one that got no answer.
  void _set(VoidCallback f) => setState(() {
        f();
        _key = null;
        error = null;
      });

  Future<void> _pick(Services s, {required bool first}) async {
    final now = s.now(), today = DateTime(now.year, now.month, now.day), from = first ? DateTime(today.year, today.month, today.day - 7) : _first ?? today;
    final to = first ? DateTime(today.year, today.month, today.day + 180) : DateTime(from.year, from.month, from.day + 59);
    final d = await showDatePicker(context: context, firstDate: from, lastDate: to, initialDate: (first ? _first : _last) ?? (from.isBefore(today) ? today : from));
    if (d == null || !mounted) return;
    _set(() {
      if (first) {
        _first = d;
        if (_last == null || _last!.isBefore(d) || _days > 60) _last = d;
      } else {
        _last = d;
      }
    });
  }

  int get _days => _first == null || _last == null ? 0 : DateTime.utc(_last!.year, _last!.month, _last!.day).difference(DateTime.utc(_first!.year, _first!.month, _first!.day)).inDays + 1;

  Future<void> _ask(Services s) async {
    FocusScope.of(context).unfocus();
    final nav = Navigator.of(context), key = _key ??= s.newId();
    final done = await send((api) => api.post('/api/smart/leave', {'first': isoDay(_first!), 'last': isoDay(_last!), 'kind': _kind, 'reason': _reason.text.trim()}, key));
    if (done && mounted) unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => OkPage(s.t('lAsked'), s.t('lAskedHelp')))));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, earlier = s.sync.attend?.leaves ?? const <LeaveAsked>[], ready = _days > 0 && _kind != null && _reason.text.trim().length >= 3;
        Widget date(String key, String label, DateTime? d, bool first) => Expanded(
            child: InkWell(
                key: Key(key), onTap: busy ? null : () => _pick(s, first: first), borderRadius: BorderRadius.circular(20),
                child: InputDecorator(
                    isEmpty: d == null, decoration: InputDecoration(labelText: t(label), suffixIcon: d == null ? const Icon(Icons.event_outlined) : null),
                    child: d == null ? null : FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(dayText(isoDay(d)), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))))));
        return WorkPage(title: t('lAsk'), bottom: [
          ...problem,
          FilledButton.icon(
              key: const Key('ask'), onPressed: ready && !busy ? () => _ask(s) : null, icon: const Icon(Icons.chevron_right, size: 28),
              label: Text(_days == 0 ? t('lAsk') : _days == 1 ? t('lAskDay') : t('lAskDays', _days))),
        ], children: [
          Row(spacing: 10, children: [date('first', 'lFirst', _first, true), date('last', 'lLast', _last, false)]),
          Question(t('lWhatFor')),
          IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
            for (final k in leaveKinds)
              Expanded(
                  child: Semantics(
                      selected: _kind == k,
                      child: OutlinedButton(
                          key: Key('kind-$k'), onPressed: busy ? null : () => _set(() => _kind = k),
                          style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 60), backgroundColor: _kind == k ? Look.pinkSoft : Look.tile,
                              foregroundColor: _kind == k ? Look.pinkInk : Look.ink, side: BorderSide(width: 2.5, color: _kind == k ? Look.pink : Look.tile)),
                          child: FittedBox(fit: BoxFit.scaleDown, child: Text(t('l$k')))))),
          ])),
          TextField(
              key: const Key('reason'), controller: _reason, enabled: !busy, onChanged: (_) => _set(() {}), maxLength: 300, minLines: 1, maxLines: 4, style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(labelText: t('lReason'), counterText: '')),
          if (earlier.isNotEmpty) Text(t('lBefore'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.quiet)),
          for (final l in earlier) _asked(s, l),
        ]);
      });

  Widget _asked(Services s, LeaveAsked l) {
    final t = s.t;
    final (state, tone) = leaveState(l);
    return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Look.tile, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
          Row(spacing: 8, children: [
            Expanded(child: Text(leaveDays(t, l, s.now()), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            Tag(t(state), tone),
          ]),
          Text('${t('l${l.kind}')}, ${t.days(l.days)}', style: const TextStyle(fontSize: 15, color: Look.quiet)),
          if (l.note != null) Text(l.note!, style: const TextStyle(fontSize: 16)),
          if (l.status == 'WAITING')
            Align(alignment: Alignment.centerLeft, child: TextButton(key: Key('back-${l.id}'), onPressed: busy ? null : () => send((api) => api.post('/api/smart/leave/${l.id}/back')), child: Text(t('lTakeBack')))),
        ]));
  }
}
