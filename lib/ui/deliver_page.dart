import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import '../device/place.dart';
import 'done_page.dart';
import 'look.dart';
import 'services.dart';
import 'step_page.dart';
import 'stop_page.dart';

/// The usual boundary of a school. The server knows the real one and decides.
const _near = 100, _mostAccuracy = 200, _mostLeft = 100000;

class DeliverPage extends StatefulWidget {
  const DeliverPage({super.key, required this.tripId, required this.stopId, this.at});
  final int tripId, stopId;

  /// The photo that was just taken, to open there.
  final String? at;

  @override
  State<DeliverPage> createState() => _DeliverPageState();
}

class _DeliverPageState extends State<DeliverPage> {
  final _given = TextEditingController(), _left = TextEditingController();
  Map<String, String> _photos = {};
  Fix? _fix;
  PlaceProblem? _problem;
  bool _begun = false, _ready = false, _finding = false, _checked = false, _saving = false;
  String _step = 'left';
  late Services s;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    s = Services.of(context);
    unawaited(_find());
    unawaited(_fill());
  }

  @override
  void dispose() {
    _given.dispose();
    _left.dispose();
    super.dispose();
  }

  Trip? get _trip => s.sync.trips?.trip(widget.tripId);
  Stop? get _stop => _trip?.stop(widget.stopId);
  String get _who => s.api.person!.mobile;

  /// What was filled in before: from the draft, else from the entry the server refused, else the planned pads.
  Future<void> _fill() async {
    final draft = await s.db.draft(_who, widget.stopId), stop = _stop;
    if (!mounted || stop == null) return;
    final refused = s.sync.view(stop).refused;
    setState(() {
      if (draft != null) {
        _given.text = draft.given;
        _left.text = draft.left;
        _photos = {...draft.photos}..removeWhere((_, p) => !File(p).existsSync());
      } else if (refused != null && refused.kind == EntryKind.deliver) {
        _given.text = '${refused.body['givenPads']}';
        _left.text = '${refused.body['leftPads']}';
        _photos = {...refused.photos};
      } else {
        _given.text = '${stop.pads}';
      }
      if (draft != null) {
        _step = widget.at ?? (_leftError != null ? 'left' : _photos.isEmpty ? 'given' : _steps.firstWhere((x) => x == 'check' || !_answered(x)));
      }
      _ready = true;
    });
  }

  Future<void> _keepDraft({String? taking}) =>
      s.db.saveDraft(_who, Draft(stopId: widget.stopId, given: _given.text, left: _left.text, photos: _photos, taking: taking));

  Future<void> _find() async {
    setState(() {
      _finding = true;
      _problem = null;
    });
    Fix? fix;
    PlaceProblem? problem;
    try {
      fix = await s.place.find();
    } on PlaceUnknown catch (e) {
      problem = e.problem;
    }
    if (!mounted) return;
    setState(() {
      _finding = false;
      _fix = fix ?? _fix;
      _problem = _fix == null ? problem : null;
    });
  }

  Future<void> _take(String slot) async {
    await _keepDraft(taking: slot);
    String? path;
    try {
      path = await s.camera.take();
    } on PlatformException {
      if (mounted) say(context, s.t('cameraFailed'));
    }
    if (path != null) _photos = {..._photos, slot: path};
    await _keepDraft();
    if (mounted) setState(() {});
  }

  // ---- checking, by the same rules as the server

  int? _number(TextEditingController c) => int.tryParse(c.text.trim());

  String? _givenError(Trip trip, Stop stop) {
    final given = _number(_given), left = _number(_left);
    if (given == null || given > stop.pads) return s.t('enterPads', stop.pads);
    if (given % trip.perPacket != 0) return s.t('wholePackets', trip.perPacket);
    final enough = stop.girls > 0 && left != null && left >= stop.girls * padsPerGirl;
    return given == 0 && stop.pads > 0 && !enough ? s.t('useNotServed') : null;
  }

  String? get _leftError {
    final left = _number(_left);
    return left == null || left > _mostLeft ? s.t('enterLeft') : null;
  }

  bool get _needsReceipt => _number(_given) != 0;

  // ---- the questions, one after the other

  List<String> get _steps => ['left', 'given', 'photo', if (_needsReceipt) 'receipt', 'check'];

  bool _answered(String step) => switch (step) {
        'left' => _leftError == null,
        'given' => _givenError(_trip!, _stop!) == null,
        'check' => true,
        _ => _photos.containsKey(step),
      };

  void _go(String step) => setState(() {
        _step = step;
        _checked = false;
      });

  void _next() {
    if (!_answered(_step)) return setState(() => _checked = true);
    FocusScope.of(context).unfocus();
    _go(_steps[_steps.indexOf(_step) + 1]);
  }

  void _put(TextEditingController field, int n) {
    setState(() => field.text = '$n');
    unawaited(_keepDraft());
  }

  Future<void> _save(Trip trip, Stop stop) async {
    if (_saving) return;
    final open = _steps.where((x) => !_answered(x)).firstOrNull, fix = _fix;
    if (open != null) {
      _go(open);
      return setState(() => _checked = true);
    }
    if (fix == null) return say(context, s.t('checkForm'));
    setState(() => _saving = true);
    final nav = Navigator.of(context), refused = s.sync.view(stop).refused, line = s.t('givenLine', _number(_given), _number(_left));
    final entry = Entry(
        key: s.newId(), mobile: _who, kind: EntryKind.deliver, tripId: trip.id, stopId: stop.id, school: stop.name, madeAt: s.now(),
        photos: {'photo': _photos['photo']!, if (_needsReceipt) 'receipt': _photos['receipt']!},
        body: {
          'givenPads': _number(_given), 'leftPads': _number(_left), 'tripVersion': trip.version, 'plannedPads': stop.pads,
          'lat': fix.lat, 'lng': fix.lng, 'accuracy': fix.accuracy, 'mocked': fix.mocked,
          'locationAt': fix.at.toUtc().toIso8601String(), 'takenAt': s.now().toUtc().toIso8601String(),
        });
    await s.sync.add(entry, instead: refused?.id);
    if (mounted) unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => DonePage(entry: entry, line: line))));
  }

  Future<void> _notServed(Trip trip, Stop stop) async {
    final entry = await showNotServed(context, s, trip, stop, s.sync.view(stop).refused?.id);
    if (entry == null || !mounted) return;
    unawaited(Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => DonePage(entry: entry, line: '${s.t('kNotServed')}: ${s.t.reason(entry.body['reason'] as String)}'))));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, trip = _trip, stop = _stop;
        if (trip == null || stop == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('sNotYours'), Tone.watch)]));
        if (!_ready) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        Widget number(String key, TextEditingController field, String? help, String? error) => TextField(
            key: Key(key), controller: field, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6, textAlign: TextAlign.center, style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700), onSubmitted: (_) => _next(),
            onChanged: (_) {
              setState(() {});
              unawaited(_keepDraft());
            },
            decoration: InputDecoration(helperText: help, counterText: '', errorText: _checked ? error : null));
        Widget photo(String slot, String label) => PhotoView(_photos[slot], label);
        final given = _number(_given) ?? 0, per = trip.perPacket;
        Widget packet(String key, IconData icon, int by) => SizedBox(
            width: 72,
            child: OutlinedButton(
                key: Key(key), style: OutlinedButton.styleFrom(minimumSize: const Size(72, 72), padding: EdgeInsets.zero),
                onPressed: given + by < 0 || given + by > stop.pads ? null : () => _put(_given, given + by), child: Icon(icon, size: 32, semanticLabel: t(key))));
        final notGiven = s.sync.view(stop).status == StopStatus.waiting
            ? TextButton(key: const Key('not-served'), onPressed: () => _notServed(trip, stop), child: Text(t('markNotServed')))
            : null;
        final (question, answers, bottom) = switch (_step) {
          'left' => (t('padsLeft'), <Widget>[
              number('left', _left, t('padsLeftHelp'), _leftError),
              OutlinedButton(key: const Key('none-left'), onPressed: () {
                _put(_left, 0);
                _next();
              }, child: Text(t('noneLeft'))),
              ?notGiven,
            ], <Widget>[NextButton(_next)]),
          'given' => (t('padsGiven'), <Widget>[
              Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
                packet('less', Icons.remove, -per), Expanded(child: number('given', _given, null, null)), packet('more', Icons.add, per),
              ]),
              if (given % per == 0) Text(t('packets', given ~/ per), textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              if (_checked && _givenError(trip, stop) != null) Note(_givenError(trip, stop)!, Tone.bad, icon: Icons.error_outline),
              Text(t('padsGivenHelp', stop.pads, per), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Look.quiet)),
            ], <Widget>[NextButton(_next)]),
          'photo' => (t('photoHandover'), <Widget>[photo('photo', t('photoHandover'))], photoButtons(c, 'photo', _photos['photo'], () => _take('photo'), _next)),
          'receipt' => (t('photoReceipt'), <Widget>[photo('receipt', t('photoReceipt'))], photoButtons(c, 'receipt', _photos['receipt'], () => _take('receipt'), _next)),
          _ => (t('isRight'), <Widget>[
              Answer(t('padsGiven'), '${t('pads', given)}, ${t('packets', given ~/ per)}', () => _go('given')),
              Answer(t('padsLeft'), t('pads', _number(_left) ?? 0), () => _go('left')),
              Answer(t('photoHandover'), '', () => _go('photo'), photo: _photos['photo']),
              if (_needsReceipt) Answer(t('photoReceipt'), '', () => _go('receipt'), photo: _photos['receipt']),
              _placeNote(t.call, stop),
            ], <Widget>[
              if (_saving) const LinearProgressIndicator(),
              FilledButton.icon(
                  key: const Key('save'), style: Look.green52, icon: const Icon(Icons.check, size: 28), label: Text(t('save')),
                  onPressed: _saving || (_fix == null && _finding) ? null : () => _save(trip, stop)),
            ]),
        };
        final steps = _steps, at = steps.indexOf(_step);
        return StepPage(
            title: stop.name, step: at < 0 ? steps.length - 1 : at, steps: steps.length, question: question, bottom: bottom, children: answers,
            onBack: () => _saving ? null : _go(steps[at - 1]));
      });

  Widget _placeNote(String Function(String, [Object?, Object?]) t, Stop stop) {
    final fix = _fix;
    if (fix != null) {
      if (stop.lat == null || stop.lng == null) return Note(t('found'), Tone.good, icon: Icons.place_outlined);
      final m = metres(fix.lat, fix.lng, stop.lat!, stop.lng!).round();
      final near = m <= _near + fix.accuracy.clamp(0, _mostAccuracy);
      return Note(t(near ? 'atSchool' : 'farFromSchool', m), near ? Tone.good : Tone.watch,
          icon: Icons.place_outlined, action: near ? null : t('tryAgain'), onAction: _finding ? null : _find);
    }
    if (_finding) return Note(t('finding'), Tone.plain, icon: Icons.my_location);
    final p = _problem!, set = p == PlaceProblem.off || p == PlaceProblem.deniedForever;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Note(t(switch (p) { PlaceProblem.off => 'placeOff', PlaceProblem.notFound => 'placeNotFound', _ => 'placeDenied' }), Tone.bad,
          icon: Icons.location_off_outlined, action: set ? t('openSettings') : null, onAction: () => s.place.openSettings(p)),
      TextButton(key: const Key('find'), onPressed: _find, child: Text(t('tryAgain'))),
    ]);
  }
}
