import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/desk.dart';
import '../i18n/texts.dart';
import 'frame.dart';
import 'look.dart';
import 'manager_attend.dart';
import 'manager_page.dart';
import 'services.dart';

class TeamPage extends StatelessWidget {
  const TeamPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), team = desk?.team ?? const <Member>[], day = desk?.attend, leave = desk?.leaveWaiting.length ?? 0;
        return WorkPage(title: t('team'), children: [
          const DeskState(),
          if (day != null)
            PickTile(
                key: const Key('attend'), lead: const Dot(icon: Icons.how_to_reg_outlined, back: Look.green), title: t('tToday'), onTap: () => unawaited(open<void>(c, const TeamDayPage())),
                sub: [t('tCame', day.count('here'), day.people.length), if (leave > 0) '${t('tLeaves')}: $leave'].join(', ')),
          if (team.isEmpty) Note(t('noTeam'), Tone.plain),
          for (final m in team)
            PickTile(
                key: Key('member-${m.id}'), lead: Dot.of(m.name), title: m.name, onTap: () => unawaited(open<void>(c, MemberPage(m.id))),
                sub: [t(roleTexts[m.role] ?? 'maitrin'), if (!m.active) t('notActive'), ?m.phone].join(', ')),
        ]);
      });
}

/// One person of the team: a new PIN, a call, and another phone.
class MemberPage extends StatefulWidget {
  const MemberPage(this.id, {super.key});
  final int id;

  @override
  State<MemberPage> createState() => _MemberPageState();
}

class _MemberPageState extends State<MemberPage> with Sending {
  final _pin = TextEditingController();
  bool _saved = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _savePin() async {
    FocusScope.of(context).unfocus();
    final done = await send((api) => api.post('/api/smart/team/${widget.id}/pin', {'pin': _pin.text}));
    if (done && mounted) {
      setState(() {
        _saved = true;
        _pin.clear();
      });
    }
  }

  Future<void> _release(Texts t, Member m) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(scrollable: true, content: Text(t('releaseAsk', m.name), style: const TextStyle(fontSize: 18)), actions: [
              TextButton(key: const Key('no'), onPressed: () => Navigator.of(c).pop(false), child: Text(t('cancel'))),
              TextButton(key: const Key('yes'), onPressed: () => Navigator.of(c).pop(true), child: Text(t('release'))),
            ]));
    if (yes != true || !mounted) return;
    if (await send((api) => api.post('/api/smart/team/${m.id}/phone/release')) && mounted) say(context, t('released'));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, m = hubDesk(s)?.member(widget.id), ready = _pin.text.length == 6;
        if (m == null) return WorkPage(title: t('team'), children: [Note(t('personGone'), Tone.plain)]);
        return WorkPage(title: m.name, bottom: [
          ...problem,
          FilledButton.icon(key: const Key('save-pin'), onPressed: ready && !busy ? _savePin : null, icon: const Icon(Icons.check, size: 28), label: Text(t('savePin'))),
        ], children: [
          Text([t(roleTexts[m.role] ?? 'maitrin'), ?m.mobile].join(', '), style: const TextStyle(fontSize: 17, color: Look.quiet)),
          if (_saved) Note('${t('pinSaved')}\n${t('tellPin', m.name)}', Tone.good, icon: Icons.check_circle_outline),
          Question(t('newPin')),
          TextField(
              key: const Key('new-pin'), controller: _pin, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center, autocorrect: false, enableSuggestions: false,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
              decoration: InputDecoration(labelText: t('pin'), counterText: ''),
              onChanged: (_) => setState(() {
                    _saved = false;
                    error = null;
                  })),
          Text(t('newPinHelp'), style: const TextStyle(fontSize: 16, color: Look.quiet)),
          if (m.mobile != null)
            OutlinedButton.icon(key: const Key('call'), onPressed: () => openLink(c, s, Uri(scheme: 'tel', path: m.mobile)), icon: const Icon(Icons.call), label: Text(t('call'))),
          if (m.phone != null) ...[
            Text(t('usesPhone', m.phone), style: const TextStyle(fontSize: 16, color: Look.quiet)),
            OutlinedButton.icon(key: const Key('release'), onPressed: busy ? null : () => _release(t, m), icon: const Icon(Icons.phonelink_erase), label: Text(t('releasePhone'))),
          ],
        ]);
      });
}

/// What is wrong at the hub's schools and trips.
class HubProblemsPage extends StatelessWidget {
  const HubProblemsPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), all = desk?.problems ?? const <HubProblem>[];
        return WorkPage(title: t('problems'), children: [
          const DeskState(),
          if (all.isEmpty) Note(t('noneOpen'), Tone.good, icon: Icons.check_circle_outline),
          for (final p in all)
            Container(
                padding: const EdgeInsets.all(16),
                decoration: Look.box(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Tag(texts.containsKey(p.type) ? t(p.type) : p.typeLabel, Tone.bad), Text(whenText(p.at), style: const TextStyle(fontSize: 14, color: Look.quiet)),
                  ]),
                  if (p.school != null) Text(p.school!, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  Text(t.problem(p.details), style: const TextStyle(fontSize: 16)),
                  if (p.closable)
                    OutlinedButton.icon(key: Key('close-${p.id}'), onPressed: () => unawaited(open<void>(c, CloseProblemPage(p))), icon: const Icon(Icons.check), label: Text(t('solved')))
                  else
                    Text(t('settleOnWeb'), style: const TextStyle(fontSize: 15, color: Look.quiet)),
                ])),
          if (all.isNotEmpty && desk!.openProblems > all.length) Text(t('moreOnWeb', desk.openProblems - all.length), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Look.quiet)),
        ]);
      });
}

/// What was done about a problem. The school reads it.
class CloseProblemPage extends StatefulWidget {
  const CloseProblemPage(this.problem, {super.key});
  final HubProblem problem;

  @override
  State<CloseProblemPage> createState() => _CloseProblemPageState();
}

class _CloseProblemPageState extends State<CloseProblemPage> with Sending {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save(Services s) async {
    final now = hubDesk(s)?.problems.where((p) => p.id == widget.problem.id).firstOrNull ?? widget.problem;
    final done = await send((api) => api.post('/api/smart/problems/${now.id}/close', {'note': _note.text.trim(), 'version': now.version}));
    if (!done || !mounted) return;
    say(context, s.t('saved'));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t;
    return WorkPage(title: widget.problem.school ?? t('problems'), bottom: [
      ...problem,
      FilledButton.icon(key: const Key('save'), onPressed: busy || _note.text.trim().length < 3 ? null : () => _save(s), icon: const Icon(Icons.check, size: 28), label: Text(t('save'))),
    ], children: [
      Text(t.problem(widget.problem.details), style: const TextStyle(fontSize: 17)),
      Question(t('whatWasDone')),
      TextField(
          key: const Key('note'), controller: _note, minLines: 3, maxLines: 6, maxLength: 500, style: const TextStyle(fontSize: 18), onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: t('writeShort'), alignLabelWithHint: true)),
      if (widget.problem.type == 'SCHOOL_REPORT') Text(t('schoolReads'), style: const TextStyle(fontSize: 16, color: Look.quiet)),
    ]);
  }
}
