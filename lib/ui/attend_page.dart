import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/attend.dart';
import '../data/local_db.dart';
import '../data/sync.dart';
import '../device/place.dart';
import '../device/selfie.dart';
import 'attend_home.dart';
import 'frame.dart';
import 'leave_page.dart';
import 'look.dart';
import 'services.dart';
import 'work.dart';

/// How long the person waits for the location after the press. Without one the day counts too.
const placeWait = Duration(seconds: 15);

Entry attendEntry(Services s, EntryKind kind, DateTime at, Fix? fix, [String? photo]) => Entry(
    key: s.newId(), mobile: s.api.person!.mobile, kind: kind, tripId: 0, madeAt: at, photos: {'photo': ?photo},
    body: {'takenAt': at.toUtc().toIso8601String(), if (fix != null) ...{'lat': fix.lat, 'lng': fix.lng, 'accuracy': fix.accuracy, 'mocked': fix.mocked}});

/// The start of the day: the person sees the own face, the location is found meanwhile, and one press does it.
class ComePage extends StatefulWidget {
  const ComePage({super.key});

  @override
  State<ComePage> createState() => _ComePageState();
}

class _ComePageState extends State<ComePage> {
  late Services s;
  late final bool _selfie = s.sync.attend?.selfie ?? true;
  TakeSelfie? _take;
  Future<Fix>? _finding;
  Fix? _fix;
  PlaceProblem? _problem;
  bool _noCamera = false, _saving = false, _begun = false, _failed = false;

  bool get _photo => _selfie && !_noCamera;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    s = Services.of(context);
    if (!_selfie) _find();
  }

  /// Only when the camera has answered: Android asks for one permission at a time.
  void _find() {
    final finding = s.place.find();
    setState(() {
      _finding = finding;
      _problem = null;
    });
    finding.then((f) {
      if (mounted) setState(() => _fix = f);
    }, onError: (Object e) {
      if (mounted && _finding == finding) setState(() => _problem = e is PlaceUnknown ? e.problem : PlaceProblem.notFound);
    });
  }

  void _cameraFails() => setState(() {
        _noCamera = true;
        _take = null;
        if (_finding == null) _find();
      });

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    final at = s.now(), nav = Navigator.of(context), photo = _photo ? await _take?.call() : null;
    if (!mounted) return;
    if (_photo && photo == null) {
      return setState(() {
        _saving = false;
        _failed = true;
      });
    }
    final fix = _fix ?? (_finding == null ? null : await soon(_finding!, placeWait)), entry = attendEntry(s, EntryKind.come, at, fix, photo);
    await s.sync.add(entry);
    if (mounted) unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => AttendDonePage(entry))));
  }

  Widget _place() {
    final t = s.t, p = _problem;
    if (_fix != null) return Note(t('found'), Tone.good, icon: Icons.place_outlined);
    if (p == null) return Note(t('finding'), Tone.plain, icon: Icons.my_location);
    final set = p == PlaceProblem.off || p == PlaceProblem.deniedForever;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Note('${t(switch (p) { PlaceProblem.off => 'placeOff', PlaceProblem.notFound => 'placeNotFound', _ => 'placeDenied' })} ${t('aWithoutPlace')}', Tone.watch,
          icon: Icons.location_off_outlined, action: set ? t('openSettings') : null, onAction: () => s.place.openSettings(p)),
      TextButton(key: const Key('find'), onPressed: _saving ? null : _find, child: Text(t('tryAgain'))),
    ]);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t;
        return WorkPage(title: t(_photo ? 'aSelfie' : 'aMark'), bottom: [
          if (_failed && _photo) Note(t('aPhotoFailed'), Tone.bad, icon: Icons.error_outline),
          if (_saving) ...[const LinearProgressIndicator(), if (_fix == null && _problem == null) Text(t('aEnding'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Look.quiet))],
          FilledButton.icon(
              key: const Key('mark'), onPressed: _saving || (_photo && _take == null) ? null : _save,
              icon: Icon(_photo ? Icons.photo_camera_outlined : Icons.check), label: Text(t(_photo ? 'takePhoto' : _selfie ? 'aWithoutPhoto' : 'aMark'))),
          if (_photo) TextButton(key: const Key('no-camera'), onPressed: _saving ? null : _cameraFails, child: Text(t('aNoCamera'))),
        ], children: [
          if (_photo)
            AspectRatio(
                aspectRatio: 3 / 4,
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: ColoredBox(
                        color: Look.tile,
                        child: Stack(fit: StackFit.expand, children: [
                          s.selfie(
                              onReady: (take) => setState(() {
                                    _take = take;
                                    if (_finding == null) _find();
                                  }),
                              onFailed: _cameraFails),
                          const IgnorePointer(child: CustomPaint(painter: _FacePainter())),
                        ]))))
          else if (_selfie) Note(t('aWithoutPhotoHelp'), Tone.watch, icon: Icons.no_photography_outlined),
          _place(),
        ]);
      });
}

/// Where the face should be.
class _FacePainter extends CustomPainter {
  const _FacePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final face = Rect.fromCenter(center: size.center(Offset(0, -size.height * .04)), width: size.width * .62, height: size.height * .66);
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    for (final part in (Path()..addOval(face)).computeMetrics()) {
      for (var at = 0.0; at < part.length; at += 20) {
        canvas.drawPath(part.extractPath(at, at + 11), line);
      }
    }
  }

  @override
  bool shouldRepaint(_FacePainter old) => false;
}

/// The time that was marked, large. When the server refuses it while the person looks, it says that instead.
class AttendDonePage extends StatelessWidget {
  const AttendDonePage(this.entry, {super.key});
  final Entry entry;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, came = entry.kind == EntryKind.come, now = s.sync.entries.where((e) => e.key == entry.key).firstOrNull;
        final refused = now?.state == EntryState.refused, work = s.sync.workDay();
        final told = came ? work?.start : work?.end, minutes = came || work?.start == null || work?.end == null ? null : work!.end!.difference(work.start!).inMinutes;
        const white = TextStyle(color: Colors.white, fontSize: 19);
        return AnnotatedRegion(
            value: SystemUiOverlayStyle.dark,
            child: Scaffold(
                body: SafeArea(
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                          Expanded(
                              child: SingleChildScrollView(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                            Container(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
                                decoration: BoxDecoration(color: refused ? Look.red : Look.green, borderRadius: BorderRadius.circular(20)),
                                child: Column(spacing: 10, children: [
                                  CircleAvatar(radius: 58, backgroundColor: Colors.white, child: Icon(refused ? Icons.priority_high : Icons.check, size: 80, color: refused ? Look.red : Look.green)),
                                  Semantics(liveRegion: true, child: Text(t(refused ? 'refusedTag' : came ? 'aMarked' : 'aEnded'), textAlign: TextAlign.center, style: white.copyWith(fontSize: 30, fontWeight: FontWeight.w700))),
                                  if (refused)
                                    Text('${t('whyRefused')}\n${t.answer(now!.error ?? '')}', textAlign: TextAlign.center, style: white)
                                  else ...[
                                    FittedBox(child: Text(timeText(told ?? entry.madeAt), key: const Key('time'), style: white.copyWith(fontSize: 64, height: 1.1, fontWeight: FontWeight.w700))),
                                    Text(t.longDay(work?.day ?? dayOf(entry.madeAt)), textAlign: TextAlign.center, style: white),
                                    if (minutes != null && minutes >= 0) Text(t.hours(minutes), textAlign: TextAlign.center, style: white),
                                  ],
                                ])),
                            if (!refused && now != null) s.sync.busy ? Note(t('sending'), Tone.plain, icon: Icons.cloud_upload_outlined) : Note(t('aSaved'), Tone.watch, icon: Icons.schedule),
                          ]))),
                          FilledButton.icon(
                              key: const Key('go-on'), icon: const Icon(Icons.chevron_right, size: 28),
                              onPressed: () => goHome(c), label: Text(t(came && !refused ? 'aBegin' : 'ok'))),
                        ])))));
      });
}

/// What a day counts as: its name and its colours.
(String, Color, Color) stateLook(String state) => switch (state) {
      'PRESENT' => ('aPresent', const Color(0xffc6e6cc), Look.greenInk),
      'EXTRA' => ('aExtra', const Color(0xffc6e6cc), Look.greenInk),
      'WORKING' => ('aWorking', Colors.white, Look.greenInk),
      'HALF' => ('aHalf', const Color(0xffffdf8a), Look.yellowInk),
      'SHORT' || 'NO_START' || 'NO_END' => ('aUnclear', Look.yellowSoft, Look.yellowInk),
      'ABSENT' => ('aAbsentTag', Look.red, Colors.white),
      'LEAVE' => ('aLeave', const Color(0xffd3d9e6), Look.ink),
      'OFF' => ('aOff', const Color(0xffeceef3), Look.quiet),
      'WAITING' => ('aWaiting', Colors.white, Look.ink),
      _ => ('aNothing', Colors.white, Look.quiet),
    };

/// The own attendance: today, then the month, every day by its colour, and the sums.
class MyMonthPage extends StatefulWidget {
  const MyMonthPage({super.key});

  @override
  State<MyMonthPage> createState() => _MyMonthPageState();
}

class _MyMonthPageState extends State<MyMonthPage> {
  String? _month, _day, _why;
  Mine? _other;
  bool _loading = false;

  Future<void> _go(Services s, String month) async {
    setState(() {
      _month = month;
      _day = _why = null;
      _other = null;
    });
    if (s.sync.attend?.month == month) return;
    setState(() => _loading = true);
    Mine? got;
    String? why;
    try {
      got = Mine(await s.api.get('/api/smart/attendance/mine?month=$month') as Map<String, dynamic>);
    } on TryLater {
      why = s.t('aMonthNet');
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      why = s.t.answer(e.reason);
    }
    if (!mounted || _month != month) return;
    setState(() {
      _loading = false;
      _other = got;
      _why = why;
    });
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, own = s.sync.attend, now = isoDay(s.now()).substring(0, 7), month = _month ?? own?.month ?? now;
        final mine = own?.month == month ? own : _other, work = s.sync.workDay();
        final (y, m) = (int.parse(month.substring(0, 4)), int.parse(month.substring(5, 7)));
        String by(int n) => isoDay(DateTime(y, m + n)).substring(0, 7);
        Widget turn(String key, IconData icon, bool on, int n) => IconButton(key: Key(key), iconSize: 32, onPressed: on && !_loading ? () => _go(s, by(n)) : null, icon: Icon(icon));
        return WorkPage(title: t('aMine'), bottom: [
          OutlinedButton.icon(key: const Key('ask-leave'), onPressed: () => unawaited(open<void>(c, const LeavePage())), icon: const Icon(Icons.event_outlined), label: Text(t('lAsk'))),
        ], children: [
          if (work != null) ...[
            if (work.absent) Note(t('aAbsent'), Tone.bad, icon: Icons.event_busy_outlined)
            else if (work.start == null && work.end == null) AttendAsk(work)
            else ...[AttendStrip(work), EndButton(work, big: todo(s.sync, isoDay(s.now())).isEmpty)],
          ],
          if (s.sync.forgotten != null) Note(t('aForgot', dayText(s.sync.forgotten!)), Tone.watch, icon: Icons.history_toggle_off),
          Row(children: [
            turn('month-back', Icons.chevron_left, true, -1),
            Expanded(child: Text(t.month(month), textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700))),
            turn('month-on', Icons.chevron_right, month.compareTo(now) < 0, 1),
          ]),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
          if (_why != null) Note(_why!, Tone.watch, icon: Icons.cloud_off_outlined),
          if (mine != null) ...[
            _Calendar(mine, work, _day, (d) => setState(() => _day = _day == d ? null : d)),
            if (_day != null) _oneDay(s, mine.day(_day!)!, work),
            Row(spacing: 8, children: [
              for (final (name, key, tone) in const [('present', 'aPresent', Tone.good), ('half', 'aHalf', Tone.watch), ('absent', 'aAbsentTag', Tone.bad), ('leave', 'aLeave', Tone.plain)])
                Expanded(child: _Sum(mine.sum(name), t(key), tone)),
            ]),
            Column(children: [
              Fact(t('aTotalHours'), '${mine.sum('minutes') ~/ 60}'),
              Fact(t('aLateDays'), t.days(mine.sum('late'))),
              if (mine.sum('extra') > 0) Fact(t('aExtra'), t.days(mine.sum('extra'))),
              if (mine.sum('unclear') > 0) Fact(t('aUnclear'), t.days(mine.sum('unclear'))),
            ]),
          ],
        ]);
      });

  Widget _oneDay(Services s, AttendDay d, WorkDay? work) {
    final t = s.t, own = work?.day == d.day, start = own ? work!.start : d.start?.at, end = own ? work!.end : d.end?.at;
    final state = own && start != null && d.start == null ? 'WORKING' : d.state;
    return Container(
        key: const Key('day-facts'),
        padding: const EdgeInsets.all(14),
        decoration: Look.box(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
          Text(t.longDay(d.day), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          Text([d.holiday ?? t(stateLook(state).$1), if (d.late) t('tLate')].join(', '), style: const TextStyle(fontSize: 16)),
          if (start != null || end != null)
            Text([start == null ? '?' : timeText(start), end == null ? '?' : timeText(end)].join(' - ') + (d.minutes == null ? '' : ', ${t.hours(d.minutes!)}'),
                style: const TextStyle(fontSize: 16, color: Look.quiet)),
        ]));
  }
}

class _Calendar extends StatelessWidget {
  const _Calendar(this.mine, this.work, this.chosen, this.onDay);
  final Mine mine;
  final WorkDay? work;
  final String? chosen;
  final void Function(String) onDay;

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).t, before = DateTime.parse('${mine.month}-01').weekday - 1;
    final cells = <Widget?>[for (var i = 0; i < before; i++) null, for (final d in mine.days) _day(t.call, d)];
    return Column(spacing: 6, children: [
      Row(children: [
        for (var i = 0; i < 7; i++) Expanded(child: ExcludeSemantics(child: Text(t.one('aDaysShort', i), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Look.quiet)))),
      ]),
      for (var i = 0; i < cells.length; i += 7)
        Row(spacing: 6, children: [for (var n = i; n < i + 7; n++) Expanded(child: n < cells.length ? cells[n] ?? const SizedBox.shrink() : const SizedBox.shrink())]),
    ]);
  }

  Widget _day(String Function(String) t, AttendDay told) {
    final own = work?.day == told.day, d = mine.day(told.day)!;
    final state = own && work!.start != null && d.start == null ? 'WORKING' : d.state;
    final (name, back, ink) = stateLook(state);
    final edge = chosen == d.day ? Look.ink : own ? Look.green : state == 'SHORT' || state.startsWith('NO_') ? Look.orange : back;
    return Semantics(
        button: true, label: '${dayText(d.day)}, ${t(name)}', excludeSemantics: true,
        child: InkWell(
            key: Key('day-${d.day}'), onTap: () => onDay(d.day), borderRadius: BorderRadius.circular(12),
            child: Container(
                height: 46, alignment: Alignment.center,
                decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(12), border: Border.all(color: edge, width: 2.5)),
                child: Text('${int.parse(d.day.substring(8))}', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink)))));
  }
}

class _Sum extends StatelessWidget {
  const _Sum(this.n, this.name, this.tone);
  final int n;
  final String name;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (back, ink) = tones(tone);
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Text('$n', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: ink)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: TextStyle(fontSize: 14, color: ink))),
        ]));
  }
}
