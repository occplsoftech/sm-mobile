import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/attend.dart';
import '../i18n/texts.dart';
import 'attend_home.dart';
import 'attend_page.dart';
import 'frame.dart';
import 'leave_page.dart';
import 'look.dart';
import 'manager_page.dart';
import 'services.dart';

/// In a few words: who is missing, who is on leave.
String teamLine(Texts t, TeamDay d) => [
      for (final (name, key) in const [('notYet', 'tNotYet'), ('absent', 'tAbsent'), ('leave', 'tOnLeave')])
        if (d.count(name) > 0) t(key, d.count(name)),
    ].join(', ');

String farText(Texts t, AttendMark m) {
  final far = m.metres!, from = m.place ?? t('hub');
  return far < 1000 ? t('tMetres', far, from) : t('tKm', (far / 1000).toStringAsFixed(1), from);
}

/// The team on one day: first those the manager should look at.
class TeamDayPage extends StatefulWidget {
  const TeamDayPage({super.key});

  @override
  State<TeamDayPage> createState() => _TeamDayPageState();
}

class _TeamDayPageState extends State<TeamDayPage> {
  /// An earlier day; null is today, which the phone keeps.
  String? _day, _why;
  TeamDay? _other;

  Future<void> _go(Services s, String? day) async {
    setState(() {
      if (day != _day) _other = null;
      _day = day;
      _why = null;
    });
    if (day == null) return;
    TeamDay? got;
    String? why;
    try {
      got = TeamDay(await s.api.get('/api/smart/attendance/day?day=$day') as Map<String, dynamic>);
    } on TryLater {
      why = s.t('noAnswer');
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      why = s.t.answer(e.reason);
    }
    if (!mounted || _day != day) return;
    setState(() {
      _other = got ?? _other;
      _why = why;
    });
  }

  Future<void> _person(Services s, String day, PersonDay p) async {
    await open<void>(context, PersonDayPage(day, p));
    if (mounted) await _go(s, _day);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), today = desk?.attend, d = _day == null ? today : _other;
        if (today == null) return WorkPage(title: t('tAttend'), children: [Note(t('noDeskYet'), Tone.watch)]);
        final shown = _day ?? today.day, waiting = desk!.leaveWaiting.length;
        final look = [for (final p in d?.people ?? const <PersonDay>[]) if (p.toLook || p.day.late) p], rest = [for (final p in d?.people ?? const <PersonDay>[]) if (!look.contains(p)) p];
        Widget turn(String key, IconData icon, String? to, bool on) => IconButton(key: Key(key), iconSize: 32, onPressed: on ? () => _go(s, to) : null, icon: Icon(icon));
        Widget head(String text) => Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.quiet));
        final next = dayAfter(shown);
        return WorkPage(title: t(_day == null ? 'tToday' : 'tAttend'), bottom: [
          PickTile(
              key: const Key('leaves'), lead: const Dot(icon: Icons.event_outlined, back: Look.pinkSoft, ink: Look.pinkInk), title: t('tLeaves'),
              sub: waiting == 0 ? t('tNoneNew') : t('tNew', waiting), onTap: () => unawaited(open<void>(c, const TeamLeavePage()))),
        ], children: [
          if (_day == null) const DeskState(),
          Row(children: [
            turn('day-back', Icons.chevron_left, dayAfter(shown, -1), true),
            Expanded(child: Text(t.longDay(shown), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            turn('day-on', Icons.chevron_right, next == today.day ? null : next, _day != null),
          ]),
          if (_why != null) Note(_why!, Tone.bad, icon: Icons.error_outline),
          if (d == null && _why == null) const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
          if (d != null) ...[
            PinkCard(chips: [if (d.holiday != null) (d.holiday!, false)], title: t('tCame', d.count('here'), d.people.length), lines: [if (teamLine(t, d).isNotEmpty) teamLine(t, d)]),
            if (d.people.isEmpty) Note(t('tNoTeam'), Tone.plain),
            if (look.isNotEmpty) head(t('tLook')),
            for (final p in look) _line(s, d.day, p),
            if (rest.isNotEmpty) head(t('tEveryone')),
            for (final p in rest) _line(s, d.day, p),
          ],
        ]);
      });

  Widget _line(Services s, String day, PersonDay p) {
    final t = s.t, d = p.day, start = d.start, end = d.end, far = d.looks.contains('FAR') && start?.near == false && start?.metres != null;
    final (text, tone) = far
        ? ('tFarTag', Tone.watch)
        : p.onTrip
            ? ('tOnTripTag', Tone.watch)
            : p.toLook
                ? ('tLookTag', Tone.watch)
                : d.late
                    ? ('tLate', Tone.watch)
                    : switch (d.state) {
                        'WAITING' => ('aWaiting', Tone.bad), 'ABSENT' => ('aAbsentTag', Tone.bad), 'LEAVE' => ('aLeave', Tone.plain), 'OFF' => ('aOff', Tone.plain),
                        'NONE' => ('aNothing', Tone.plain), _ => (stateLook(d.state).$1, Tone.good),
                      };
    final times = [if (start != null) timeText(start.at), if (end != null) timeText(end.at)].join(' - ');
    return PickTile(
        key: Key('person-${p.id}'), lead: Face(d.photo, p.name), title: p.name, onTap: () => unawaited(_person(s, day, p)), trailing: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 104), child: Tag(t(text), tone)),
        sub: [times.isEmpty ? t(roleTexts[p.role] ?? 'maitrin') : times, if (far) farText(t, start!)].join(', '));
  }
}

/// One person's day: what was marked, what to look at, and putting it right.
class PersonDayPage extends StatefulWidget {
  const PersonDayPage(this.day, this.person, {super.key});
  final String day;
  final PersonDay person;

  @override
  State<PersonDayPage> createState() => _PersonDayPageState();
}

class _PersonDayPageState extends State<PersonDayPage> with Sending {
  final _reason = TextEditingController();
  late PersonDay _p = widget.person;
  late String? _in = _text(_p.day.start), _out = _text(_p.day.end);

  static String? _text(AttendMark? m) => m == null ? null : timeText(m.at);
  bool get _changed => _in != _text(_p.day.start) || _out != _text(_p.day.end);
  String get _at => '/api/smart/attendance/people/${_p.id}/${widget.day}';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _show(Object? detail) => _p = PersonDay((detail as Map)['person'] as Map<String, dynamic>);

  Future<void> _pick({required bool start}) async {
    final now = start ? _in : _out, p = (now ?? (start ? '09:00' : '17:00')).split(':').map(int.parse).toList();
    final got = await showTimePicker(
        context: context, initialTime: TimeOfDay(hour: p[0], minute: p[1]), builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!));
    if (got == null || !mounted) return;
    final text = '${two(got.hour)}:${two(got.minute)}';
    setState(() {
      start ? _in = text : _out = text;
      error = null;
    });
  }

  Future<void> _save(Services s, String? start, String? end) async {
    FocusScope.of(context).unfocus();
    final done = await send((api) async => _show(await api.put(_at, {'in': start, 'out': end, 'reason': _reason.text.trim(), 'version': _p.day.version})));
    if (!mounted) return;
    if (done) {
      say(context, s.t('saved'));
      return Navigator.of(context).pop();
    }
    await _again(s);
  }

  /// After a refusal: how the day is now, so that the next try has the right version.
  Future<void> _again(Services s) async {
    try {
      final now = await s.api.get(_at);
      if (mounted) setState(() => _show(now));
    } on Exception {
      // what went wrong is on the page already
    }
  }

  Future<void> _absent(Services s) async {
    final t = s.t;
    if (_reason.text.trim().length < 3) return setState(() => error = t('tReasonFirst'));
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(scrollable: true, content: Text(t('tAbsentAsk', _p.name, dayText(widget.day)), style: const TextStyle(fontSize: 18)), actions: [
              TextButton(onPressed: () => Navigator.of(c).pop(false), child: Text(t('cancel'))),
              TextButton(key: const Key('absent-yes'), onPressed: () => Navigator.of(c).pop(true), child: Text(t('aAbsentTag'))),
            ]));
    if (yes == true && mounted) await _save(s, null, null);
  }

  Future<void> _fine(Services s) async {
    final done = await send((api) => api.post('/api/smart/attendance/checked', {'day': widget.day, 'people': [_p.id]}));
    if (!done || !mounted) return;
    say(context, s.t('saved'));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, d = _p.day, start = d.start, end = d.end, nothing = start == null && end == null;
        Widget time(String key, String label, String? at, bool first) => Expanded(
            child: InkWell(
                key: Key(key), onTap: busy ? null : () => _pick(start: first), borderRadius: BorderRadius.circular(20),
                child: InputDecorator(
                    decoration: InputDecoration(labelText: t(label), suffixIcon: const Icon(Icons.schedule)), child: Text(at ?? '--:--', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)))));
        String mark(String key, AttendMark m) => [t(key, timeText(m.at)), if (m.byHand) t('tByHand')].join(', ');
        return WorkPage(title: _p.name, bottom: [
          ...problem,
          FilledButton.icon(
              key: const Key('save'), onPressed: busy || !_changed || _reason.text.trim().length < 3 ? null : () => _save(s, _in, _out), icon: const Icon(Icons.edit_outlined), label: Text(t('tSaveChange'))),
          if (d.state != 'ABSENT') TextButton(key: const Key('absent'), onPressed: busy ? null : () => _absent(s), child: Text(t('tWasAbsent'))),
        ], children: [
          Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Look.tile, borderRadius: BorderRadius.circular(26)),
              child: Row(spacing: 16, children: [
                Face(d.photo, _p.name, size: 104),
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                  Text(t.longDay(widget.day), style: const TextStyle(fontSize: 15, color: Look.quiet)),
                  if (start != null) Text(mark('tCameAt', start), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  if (end != null) Text('${t('aEnd')} ${timeText(end.at)}${end.byHand ? ', ${t('tByHand')}' : ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  if (nothing) Text(d.holiday ?? t(stateLook(d.state).$1), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  if (start?.metres != null) Text(farText(t, start!), style: const TextStyle(fontSize: 15, color: Look.quiet)),
                  if (d.minutes != null) Text(t.hours(d.minutes!), style: const TextStyle(fontSize: 15, color: Look.quiet)),
                ])),
              ])),
          if (_p.onTrip) Note(t('tOnTrip'), Tone.watch, icon: Icons.warning_amber_rounded),
          for (final l in d.looks) Note(texts.containsKey('t$l') ? t('t$l') : l, Tone.watch, icon: Icons.warning_amber_rounded),
          if (d.looks.isNotEmpty) OutlinedButton.icon(key: const Key('fine'), onPressed: busy ? null : () => _fine(s), icon: const Icon(Icons.check), label: Text(t('tFine'))),
          if (nothing && _p.mobile != null)
            OutlinedButton.icon(key: const Key('call'), onPressed: () => openLink(c, s, Uri(scheme: 'tel', path: _p.mobile)), icon: const Icon(Icons.call), label: Text(t('call'))),
          Text(t('tChange'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Row(spacing: 10, children: [time('in', 'tIn', _in, true), time('out', 'tOut', _out, false)]),
          TextField(
              key: const Key('reason'), controller: _reason, enabled: !busy, maxLength: 300, minLines: 1, maxLines: 4, style: const TextStyle(fontSize: 18), onChanged: (_) => setState(() => error = null),
              decoration: InputDecoration(labelText: t('tReason'), counterText: '')),
        ]);
      });
}

/// What the team asks for, and what was answered.
class TeamLeavePage extends StatefulWidget {
  const TeamLeavePage({super.key});

  @override
  State<TeamLeavePage> createState() => _TeamLeavePageState();
}

class _TeamLeavePageState extends State<TeamLeavePage> with Sending {
  Future<void> _answer(Services s, TeamLeave l, bool yes) async {
    String? note;
    if (!yes) {
      note = await showDialog<String>(context: context, builder: (_) => _WhyNot(s.t, l.name));
      if (note == null || !mounted) return;
    }
    final done = await send((api) => api.post('/api/smart/leave/${l.leave.id}/answer', {'yes': yes, 'note': note, 'version': l.leave.version}));
    if (done && mounted) say(context, s.t('saved'));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), waiting = desk?.leaveWaiting ?? const <TeamLeave>[], done = desk?.leaveDone ?? const <TeamLeave>[];
        Widget card(List<Widget> children) => Container(
            padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Look.tile, borderRadius: BorderRadius.circular(26)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: children));
        String line(LeaveAsked l) => '${leaveDays(t, l, s.now())}, ${t.days(l.days)}, ${t('l${l.kind}')}';
        return WorkPage(title: t('tLeaves'), children: [
          const DeskState(),
          ...problem,
          if (waiting.isEmpty) Note(t('lNoneWaiting'), Tone.good, icon: Icons.check_circle_outline),
          for (final l in waiting)
            card([
              Text(l.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              Text(line(l.leave), style: const TextStyle(fontSize: 16, color: Look.quiet)),
              Text(l.leave.reason, style: const TextStyle(fontSize: 17)),
              Row(spacing: 10, children: [
                Expanded(
                    child: FilledButton.icon(
                        key: Key('yes-${l.leave.id}'), style: Look.green52.copyWith(minimumSize: const WidgetStatePropertyAll(Size.fromHeight(54)), textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                        onPressed: busy ? null : () => _answer(s, l, true), icon: const Icon(Icons.check), label: Text(t('lYesDo')))),
                Expanded(child: OutlinedButton.icon(key: Key('no-${l.leave.id}'), onPressed: busy ? null : () => _answer(s, l, false), icon: const Icon(Icons.close), label: Text(t('lNoDo')))),
              ]),
            ]),
          if (done.isNotEmpty) Text(t('lAnswered'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.quiet)),
          for (final l in done)
            card([
              Row(spacing: 8, children: [
                Expanded(child: Text(l.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                Tag(t(leaveState(l.leave).$1), leaveState(l.leave).$2),
              ]),
              Text(line(l.leave), style: const TextStyle(fontSize: 15, color: Look.quiet)),
            ]),
        ]);
      });
}

/// Ends with what the manager wrote, or null.
class _WhyNot extends StatefulWidget {
  const _WhyNot(this.t, this.name);
  final Texts t;
  final String name;

  @override
  State<_WhyNot> createState() => _WhyNotState();
}

class _WhyNotState extends State<_WhyNot> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t, ready = _note.text.trim().length >= 3;
    return AlertDialog(
        scrollable: true, title: Text(widget.name),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          Text(t('lWhyNo'), style: const TextStyle(fontSize: 17)),
          TextField(key: const Key('why-no'), controller: _note, autofocus: true, maxLength: 300, maxLines: 3, minLines: 1, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: t('tReason'), counterText: '')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
          TextButton(key: const Key('why-no-send'), onPressed: ready ? () => Navigator.of(context).pop(_note.text.trim()) : null, child: Text(t('lNO'))),
        ]);
  }
}
