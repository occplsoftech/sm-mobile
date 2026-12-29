import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/waste.dart';
import '../data/local_db.dart';
import '../device/place.dart';
import 'collect_page.dart';
import 'look.dart';
import 'photo_card.dart';
import 'services.dart';

/// One dustbin whose code was read: the bags in it, or no waste.
class BinPage extends StatefulWidget {
  const BinPage({super.key, required this.jobId, required this.binId, required this.label});
  final int jobId, binId;
  final String label;

  @override
  State<BinPage> createState() => _BinPageState();
}

class _BinPageState extends State<BinPage> {
  final _kg = TextEditingController();
  late Services s;
  late Future<Fix?> _finding;
  bool _begun = false, _ready = false, _empty = false, _checked = false, _saving = false;
  int _bags = 1;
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
        _bags = r.body['bags'] as int? ?? 1;
        _kg.text = r.body['grams'] == null ? '' : kgText(r.body['grams'] as int);
        _photo = r.photos['photo'];
      }
      if (_photo != null && !File(_photo!).existsSync()) _photo = null;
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

  bool get _weightWrong => _kg.text.trim().isNotEmpty && gramsOf(_kg.text) == null;

  Future<void> _save(WasteJob job, int no) async {
    if (_saving) return;
    setState(() => _checked = true);
    if (!_empty && (_photo == null || _weightWrong)) return say(context, s.t('checkForm'));
    setState(() => _saving = true);
    final at = s.now(), nav = Navigator.of(context), page = context, text = s.t('saved');
    final fix = await _finding.timeout(const Duration(seconds: 8), onTimeout: () => null);
    await s.sync.add(
        Entry(
            key: s.newId(), mobile: _who, kind: EntryKind.bin, tripId: job.id, stopId: widget.binId, school: '${job.school}, ${s.t('bin', no)}', madeAt: at,
            photos: {if (!_empty) 'photo': _photo!},
            body: {
              'result': _empty ? 'NO_WASTE' : 'COLLECTED', 'label': widget.label,
              if (!_empty) ...{'bags': _bags, 'grams': gramsOf(_kg.text)},
              ...spot(s, fix), 'takenAt': at.toUtc().toIso8601String(),
            }),
        instead: _refused?.id);
    if (!page.mounted) return;
    say(page, text);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, job = _job, at = job?.place(widget.binId);
        if (job == null || at == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('jobNotYours'), Tone.watch)]));
        Widget choice(String key, bool empty, IconData icon) => _empty == empty
            ? FilledButton.icon(key: Key(key), onPressed: () {}, icon: const Icon(Icons.check), label: Text(t(key)))
            : OutlinedButton.icon(key: Key(key), onPressed: _saving ? null : () => _set(() => _empty = empty), icon: Icon(icon), label: Text(t(key)));
        Widget step(String key, IconData icon, int by) => Expanded(
            child: OutlinedButton(
                key: Key(key), onPressed: _saving || _bags + by < 1 || _bags + by > mostBags ? null : () => _set(() => _bags += by),
                child: Icon(icon, size: 30, semanticLabel: t(key))));
        return Scaffold(
            appBar: AppBar(title: Text(t('bin', at.$1))),
            body: !_ready
                ? const Center(child: CircularProgressIndicator())
                : Sheet(children: [
                    Text('${t('bin', at.$1)}, ${at.$2}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                    Text(job.school, style: const TextStyle(fontSize: 16)),
                    choice('gotBags', false, Icons.shopping_bag_outlined),
                    choice('noWaste', true, Icons.block),
                    if (!_empty) ...[
                      Text(t('howManyBags'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      Row(children: [
                        step('less', Icons.remove, -1),
                        SizedBox(
                            width: 96,
                            child: Semantics(liveRegion: true, child: FittedBox(fit: BoxFit.scaleDown,
                                child: Text('$_bags', key: const Key('bags'), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700))))),
                        step('more', Icons.add, 1),
                      ]),
                      PhotoCard('photo', t('photoBags'), _photo, _checked, _take),
                      TextField(
                          key: const Key('kg'), controller: _kg, maxLength: 7, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                          onChanged: (_) => _set(() {}),
                          decoration: InputDecoration(
                              labelText: t('weight'), helperText: t('weightHelp'), counterText: '', errorText: _checked && _weightWrong ? t('weightWrong') : null)),
                    ],
                    switch (_found) {
                      null => Note(t('finding'), Tone.plain, icon: Icons.my_location),
                      true => Note(t('found'), Tone.good, icon: Icons.place_outlined),
                      false => Note(t('withoutPlace'), Tone.watch, icon: Icons.location_off_outlined),
                    },
                    if (_saving) const LinearProgressIndicator(),
                    FilledButton.icon(
                        key: const Key('save'), style: Look.green52, icon: const Icon(Icons.check), label: Text(t('save')),
                        onPressed: _saving ? null : () => _save(job, at.$1)),
                  ]));
      });
}
