import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/waste.dart';
import '../data/local_db.dart';
import '../device/place.dart';
import 'collect_page.dart';
import 'come_first.dart';
import 'done_page.dart';
import 'look.dart';
import 'safe_page.dart';
import 'services.dart';
import 'step_page.dart';

/// One dustbin whose code was read: the bags in it, or no waste.
class BinPage extends StatefulWidget {
  const BinPage({super.key, required this.jobId, required this.binId, required this.label, this.atPhoto = false});
  final int jobId, binId;

  /// Opens at the photo, which was just taken.
  final bool atPhoto;
  final String label;

  @override
  State<BinPage> createState() => _BinPageState();
}

class _BinPageState extends State<BinPage> {
  final _kg = TextEditingController();
  late Services s;
  late Future<Fix?> _finding;
  bool _begun = false, _ready = false, _empty = false, _checked = false, _saving = false;
  int _step = 0;

  /// 0 while nothing was chosen.
  int _bags = 0;
  String? _photo;

  /// Null while it is looked for.
  bool? _found;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    s = Services.of(context);
    _finding = _find();
    unawaited(_fill());
  }

  @override
  void dispose() {
    _kg.dispose();
    super.dispose();
  }

  String get _who => s.api.person!.mobile;
  WasteJob? get _job => s.sync.waste?.job(widget.jobId);
  Entry? get _refused => s.sync.entries
      .where((e) => e.kind == EntryKind.bin && e.tripId == widget.jobId && e.stopId == widget.binId && e.state == EntryState.refused).lastOrNull;

  Future<Fix?> _find() async {
    // the phone goes on looking while the form is filled in; only the save does not wait long for it
    final fix = await soon(s.place.find(), PhonePlace.limit + const Duration(seconds: 5));
    if (mounted) setState(() => _found = fix != null);
    return fix;
  }

  Future<void> _fill() async {
    final d = await s.db.binDraft(_who, widget.jobId, widget.binId), r = _refused;
    if (!mounted) return;
    setState(() {
      if (d != null) {
        _empty = d.empty;
        _bags = d.bags;
        _kg.text = d.kg;
        _photo = d.photo;
      } else if (r != null && r.body['result'] != 'NOT_COLLECTED') {
        _empty = r.body['result'] == 'NO_WASTE';
        _bags = r.body['bags'] as int? ?? 0;
        _kg.text = r.body['grams'] == null ? '' : kgText(r.body['grams'] as int);
        _photo = r.photos['photo'];
      }
      if (_photo != null && !File(_photo!).existsSync()) _photo = null;
      if (d != null) _step = widget.atPhoto ? _photoStep : _empty ? _last : _bags == 0 ? 0 : _photo == null ? _photoStep : 2;
      _ready = true;
    });
  }

  Future<void> _keep({bool taking = false}) => s.db.saveBinDraft(
      _who, BinDraft(requestId: widget.jobId, binId: widget.binId, label: widget.label, empty: _empty, bags: _bags, kg: _kg.text, photo: _photo, taking: taking));

  void _set(VoidCallback change) {
    setState(change);
    unawaited(_keep());
  }

  Future<void> _take() async {
    await _keep(taking: true);
    try {
      _photo = await s.camera.take() ?? _photo;
    } on PlatformException {
      if (mounted) say(context, s.t('cameraFailed'));
    }
    await _keep();
    if (mounted) setState(() {});
  }

  static const _photoStep = 1, _last = 3;
  bool get _weightWrong => _kg.text.trim().isNotEmpty && gramsOf(_kg.text) == null;

  void _go(int step) => setState(() {
        _step = step;
        _checked = false;
      });

  void _next() {
    if (_step == 2 && _weightWrong) return setState(() => _checked = true);
    FocusScope.of(context).unfocus();
    _go(_empty ? _last : _step + 1);
  }

  Future<void> _save(WasteJob job, int no) async {
    if (_saving) return;
    if (!_empty && (_bags == 0 || _photo == null || _weightWrong)) return _go(_bags == 0 ? 0 : _photo == null ? _photoStep : 2);
    setState(() => _saving = true);
    final at = s.now(), nav = Navigator.of(context), line = _line(s);
    final fix = await _finding.timeout(const Duration(seconds: 8), onTimeout: () => null);
    final entry = Entry(
        key: s.newId(), mobile: _who, kind: EntryKind.bin, tripId: job.id, stopId: widget.binId, school: '${job.school}, ${s.t('bin', no)}', madeAt: at,
        photos: {if (!_empty) 'photo': _photo!},
        body: {
          'result': _empty ? 'NO_WASTE' : 'COLLECTED', 'label': widget.label,
          if (!_empty) ...{'bags': _bags, 'grams': gramsOf(_kg.text)},
          ...await worn(s), ...spot(s, fix), 'takenAt': at.toUtc().toIso8601String(),
        });
    await s.sync.add(entry, instead: _refused?.id);
    if (mounted) unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => DonePage(entry: entry, line: line))));
  }

  String _line(Services s) {
    final g = gramsOf(_kg.text);
    return _empty ? s.t('noWaste') : [_bagsText(s), if (g != null) s.t('kgLine', kgText(g))].join(', ');
  }

  String _bagsText(Services s) => _bags == 1 ? s.t('bagLine') : s.t('bagsLine', _bags);

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, job = _job, at = job?.place(widget.binId);
        if (job == null || at == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('jobNotYours'), Tone.watch)]));
        if (s.sync.mustCome) return const ComeFirstPage();
        if (!_ready) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final (question, answers, bottom) = switch (_step) {
          0 => (t('howManyBags'), _bagsStep(s), <Widget>[NextButton(_empty || _bags > 0 ? _next : null)]),
          _photoStep => (t('photoBags'), <Widget>[PhotoView(_photo, t('photoBags'))], photoButtons(c, 'photo', _photo, _take, _next)),
          2 => (t('weight'), <Widget>[
              TextField(
                  key: const Key('kg'), controller: _kg, maxLength: 7, autofocus: true, textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))], style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700),
                  onChanged: (_) => _set(() {}), onSubmitted: (_) => _next(),
                  decoration: InputDecoration(helperText: t('weightHelp'), counterText: '', errorText: _checked && _weightWrong ? t('weightWrong') : null)),
            ], <Widget>[
              // the one button says what an empty field means
              if (_kg.text.trim().isEmpty) FilledButton(key: const Key('next'), onPressed: _next, child: Text(t('notWeighed'))) else NextButton(_next),
            ]),
          _ => (t('isRight'), <Widget>[
              if (_empty) Answer(t('howManyBags'), t('noWaste'), () => _go(0))
              else ...[
                Answer(t('howManyBags'), _bagsText(s), () => _go(0), photo: _photo),
                Answer(t('weight'), gramsOf(_kg.text) == null ? t('notWeighed') : t('kgLine', kgText(gramsOf(_kg.text)!)), () => _go(2)),
              ],
              switch (_found) {
                null => Note(t('finding'), Tone.plain, icon: Icons.my_location),
                true => Note(t('found'), Tone.good, icon: Icons.place_outlined),
                false => Note(t('withoutPlace'), Tone.watch, icon: Icons.location_off_outlined),
              },
            ], <Widget>[
              if (_saving) const LinearProgressIndicator(),
              FilledButton.icon(
                  key: const Key('save'), icon: const Icon(Icons.check, size: 28), label: Text(t('save')),
                  onPressed: _saving ? null : () => _save(job, at.$1)),
            ]),
        };
        return StepPage(
            title: '${t('bin', at.$1)}, ${at.$2}', step: _step, steps: _last + 1, question: question, bottom: bottom, children: answers,
            onBack: () => _saving ? null : _go(_empty ? 0 : _step - 1));
      });

  List<Widget> _bagsStep(Services s) {
    final t = s.t, many = !_empty && _bags > 5;
    Widget step(String key, IconData icon, int by) => Expanded(
        child: OutlinedButton(
            key: Key(key), onPressed: _bags + by > mostBags ? null : () => _set(() => _bags += by), child: Icon(icon, size: 30, semanticLabel: t(key))));
    Widget tile(int n) {
      final on = !_empty && (n < 6 ? _bags == n : many);
      return Semantics(
          button: true, selected: on,
          child: InkWell(
              key: Key('bags-$n'), borderRadius: BorderRadius.circular(20),
              onTap: () => _set(() {
                    _empty = false;
                    if (n < 6 || !many) _bags = n;
                  }),
              child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                      color: on ? Look.soft : Look.tile, borderRadius: BorderRadius.circular(20), border: Border.all(color: on ? Look.main : Look.line, width: on ? 4 : 1.5)),
                  child: Column(children: [
                    ExcludeSemantics(child: Image.asset('assets/bag.png', width: 48)),
                    Text(n < 6 ? '$n' : '6+', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                  ]))));
    }

    return [
      for (final row in const [[1, 2, 3], [4, 5, 6]]) Row(spacing: 12, children: [for (final n in row) Expanded(child: tile(n))]),
      if (many)
        Row(children: [
          step('less', Icons.remove, -1),
          SizedBox(
              width: 96,
              child: Semantics(liveRegion: true, child: FittedBox(fit: BoxFit.scaleDown,
                  child: Text('$_bags', key: const Key('bags'), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700))))),
          step('more', Icons.add, 1),
        ]),
      OutlinedButton.icon(
          key: const Key('noWaste'), icon: Icon(_empty ? Icons.check : Icons.block), label: Text(t('noWaste')),
          style: _empty ? OutlinedButton.styleFrom(side: const BorderSide(color: Look.main, width: 4)) : null,
          onPressed: () => _set(() => _empty = true)),
    ];
  }
}
