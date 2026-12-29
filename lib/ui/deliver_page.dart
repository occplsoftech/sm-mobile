import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/models.dart';
import '../data/local_db.dart';
import '../device/place.dart';
import 'look.dart';
import 'services.dart';

/// The usual boundary of a school. The server knows the real one and decides.
const _near = 100, _mostAccuracy = 200, _mostLeft = 100000;

class DeliverPage extends StatefulWidget {
  const DeliverPage({super.key, required this.tripId, required this.stopId});
  final int tripId, stopId;

  @override
  State<DeliverPage> createState() => _DeliverPageState();
}

class _DeliverPageState extends State<DeliverPage> {
  final _given = TextEditingController(), _left = TextEditingController(), _scroll = ScrollController();
  Map<String, String> _photos = {};
  Fix? _fix;
  PlaceProblem? _problem;
  bool _begun = false, _ready = false, _finding = false, _checked = false, _saving = false;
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
    _scroll.dispose();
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

  Future<void> _save(Trip trip, Stop stop) async {
    if (_saving) return;
    setState(() => _checked = true);
    final fix = _fix;
    if (_leftError != null || _givenError(trip, stop) != null || !_photos.containsKey('photo') ||
        (_needsReceipt && !_photos.containsKey('receipt')) || fix == null) {
      say(context, s.t('checkForm'));
      return;
    }
    setState(() => _saving = true);
    final nav = Navigator.of(context), page = context, text = s.t('savedDelivery'), refused = s.sync.view(stop).refused;
    await s.sync.add(
        Entry(
            key: s.newId(), mobile: _who, kind: EntryKind.deliver, tripId: trip.id, stopId: stop.id, school: stop.name, madeAt: s.now(),
            photos: {'photo': _photos['photo']!, if (_photos.containsKey('receipt')) 'receipt': _photos['receipt']!},
            body: {
              'givenPads': _number(_given), 'leftPads': _number(_left), 'tripVersion': trip.version, 'plannedPads': stop.pads,
              'lat': fix.lat, 'lng': fix.lng, 'accuracy': fix.accuracy, 'mocked': fix.mocked,
              'locationAt': fix.at.toUtc().toIso8601String(), 'takenAt': s.now().toUtc().toIso8601String(),
            }),
        instead: refused?.id);
    if (page.mounted) say(page, text);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, trip = _trip, stop = _stop;
        if (trip == null || stop == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('sNotYours'), Tone.watch)]));
        Widget number(String key, TextEditingController field, String label, String help, String? error) => TextField(
            key: Key(key), controller: field, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            onChanged: (_) {
              setState(() {});
              unawaited(_keepDraft());
            },
            decoration: InputDecoration(labelText: label, helperText: help, counterText: '', errorText: _checked ? error : null));
        return Scaffold(
            appBar: AppBar(title: Text(stop.name)),
            body: !_ready
                ? const Center(child: CircularProgressIndicator())
                : Sheet(controller: _scroll, children: [
                    number('left', _left, t('padsLeft'), t('padsLeftHelp'), _leftError),
                    number('given', _given, t('padsGiven'), t('padsGivenHelp', stop.pads, trip.perPacket), _givenError(trip, stop)),
                    _Photo('photo', t('photoHandover'), _photos['photo'], _checked, () => _take('photo')),
                    if (_needsReceipt) _Photo('receipt', t('photoReceipt'), _photos['receipt'], _checked, () => _take('receipt')),
                    _placeNote(t.call, stop),
                    FilledButton.icon(
                        key: const Key('save'), style: Look.green52, icon: const Icon(Icons.check), label: Text(t('saveDelivery')),
                        onPressed: _saving ? null : () => _save(trip, stop)),
                  ]));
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

class _Photo extends StatelessWidget {
  const _Photo(this.slot, this.label, this.path, this.checked, this.take);
  final String slot, label;
  final String? path;
  final bool checked;
  final VoidCallback take;

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).t, missing = checked && path == null;
    return Card(
        shape: missing
            ? RoundedRectangleBorder(side: BorderSide(color: Theme.of(context).colorScheme.error, width: 2), borderRadius: BorderRadius.circular(16))
            : null,
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
              Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              if (path != null)
                ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(File(path!), height: 170, fit: BoxFit.cover, cacheWidth: 800, semanticLabel: label,
                        errorBuilder: (_, _, _) => const SizedBox(height: 60, child: Icon(Icons.image_outlined)))),
              if (missing) Text(t('photoMissing'), style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 15)),
              OutlinedButton.icon(key: Key('take-$slot'), onPressed: take, icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(t(path == null ? 'takePhoto' : 'takeAgain'))),
            ])));
  }
}
