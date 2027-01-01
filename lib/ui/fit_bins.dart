import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../i18n/texts.dart';
import 'come_first.dart';
import 'frame.dart';
import 'from_server.dart';
import 'label_paper.dart';
import 'look.dart';
import 'reasons.dart';
import 'scan_page.dart' show ScanCorners;
import 'services.dart';

typedef _Json = Map<String, dynamic>;

(String, Color) _status(_Json b) => switch (b['status']) {
      'FITTED' => ('binFitted', Look.green), 'BROKEN' => ('binBroken', Look.red), 'REMOVED' => ('binGone', Look.quiet), _ => ('binNew', Look.orange),
    };

/// The schools of the own hub with their dustbins. Needs the network.
class FitBinsPage extends StatefulWidget {
  const FitBinsPage({super.key});

  @override
  State<FitBinsPage> createState() => _FitBinsPageState();
}

class _FitBinsPageState extends State<FitBinsPage> {
  final List<_Json> _schools = [];
  bool _waiting = false, _busy = false, _asked = false;
  int _page = 0, _total = 0, _turn = 0;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    unawaited(_load(again: true));
  }

  Future<void> _load({bool again = false}) async {
    if (_busy && !again) return;
    final s = Services.of(context), turn = ++_turn, page = again ? 0 : _page;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? why;
    _Json? p;
    try {
      p = await s.api.get('/api/smart/bins/schools?page=$page${_waiting ? '&state=WAITING' : ''}') as _Json;
    } on TryLater {
      why = s.t('noAnswer');
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      why = s.t.answer(e.reason);
    }
    if (!mounted || turn != _turn) return;
    setState(() {
      _busy = false;
      _error = why;
      if (p == null) return;
      if (again) _schools.clear();
      _schools.addAll([for (final x in p['items'] as List) if (_schools.every((y) => y['udise'] != (x as _Json)['udise'])) x as _Json]);
      _total = p['total'] as int;
      _page = page + 1;
    });
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t;
        return WorkPage(title: t('fitBins'), bottom: [
          FilledButton.icon(key: const Key('check-label'), onPressed: () => open<void>(c, const CheckLabelPage()), icon: const Icon(Icons.qr_code_scanner), label: Text(t('checkLabel'))),
        ], children: [
          Wrap(spacing: 10, runSpacing: 8, children: [
            for (final (key, text, on) in [('show-all', 'all', !_waiting), ('show-waiting', 'binsWait', _waiting)])
              ChoiceChip(
                  key: Key(key), label: Text(t(text), style: const TextStyle(fontSize: 16)), selected: on,
                  onSelected: (_) {
                    _waiting = key == 'show-waiting';
                    _schools.clear();
                    unawaited(_load(again: true));
                  }),
          ]),
          for (final x in _schools)
            PickTile(
                key: Key('school-${x['udise']}'),
                lead: Dot(icon: Icons.school, back: x['broken'] as int > 0 ? Look.red : x['bins'] as int > 0 && x['fitted'] == x['bins'] ? Look.green : Look.orange), title: x['name'] as String,
                sub: x['bins'] == 0 ? t('noBinsYet') : [t('fittedOf', x['fitted'], x['bins']), if (x['broken'] as int > 0) t('brokenCount', x['broken'])].join(', '),
                onTap: () async {
                  await open<void>(c, SchoolBinsPage(x['udise'] as String, x['name'] as String));
                  if (mounted) unawaited(_load(again: true));
                }),
          if (_error != null) ...[
            Note(_error!, Tone.watch, icon: Icons.cloud_off_outlined),
            OutlinedButton.icon(key: const Key('again'), onPressed: () => _load(again: true), icon: const Icon(Icons.refresh), label: Text(t('tryAgain'))),
          ] else if (_busy && _schools.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()))
          else if (_schools.isEmpty) Note(t('noneLeftNow'), Tone.plain)
          else if (_page * 50 < _total) OutlinedButton(key: const Key('more'), onPressed: _busy ? null : _load, child: Text(t('showMore'))),
        ]);
      });
}

/// The dustbins of one school.
class SchoolBinsPage extends StatefulWidget {
  const SchoolBinsPage(this.udise, this.name, {super.key});
  final String udise, name;

  @override
  State<SchoolBinsPage> createState() => _SchoolBinsPageState();
}

class _SchoolBinsPageState extends State<SchoolBinsPage> with FromServer {
  @override
  String get address => '/api/smart/schools/${widget.udise}/bins';

  Future<void> _open(Widget page) async {
    await open<void>(context, Services.of(context).sync.mustCome ? const ComeFirstPage() : page);
    if (mounted) unawaited(load());
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, x = answer as _Json?, bins = [for (final b in x?['bins'] as List? ?? const []) if ((b as _Json)['status'] != 'REMOVED') b];
        return WorkPage(title: widget.name, bottom: [
          if (bins.isNotEmpty)
            FilledButton.icon(key: const Key('labels'), onPressed: () => _open(LabelsPage(widget.udise)), icon: const Icon(Icons.print_outlined), label: Text(t('labels'))),
        ], children: [
          ...state,
          if (x != null && bins.isEmpty) Note(t('noBinsYet'), Tone.plain),
          if (bins.isNotEmpty) Text(t('fittedOf', bins.where((b) => b['status'] == 'FITTED').length, bins.length), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          for (final b in bins)
            PickTile(
                key: Key('bin-${b['id']}'), lead: Dot(text: '${b['binNo']}', back: _status(b).$2), title: '${t('bin', b['binNo'])}, ${b['washroom']}',
                sub: [t(_status(b).$1), if (b['labelPrinted'] != true) t('notPrinted')].join('\n'), onTap: () => _open(FitBinPage(b))),
        ]);
      });
}

/// One dustbin: marking it as fitted, its photo, that it is broken, and a new label.
class FitBinPage extends StatefulWidget {
  const FitBinPage(this.bin, {super.key});
  final Map<String, dynamic> bin;

  @override
  State<FitBinPage> createState() => _FitBinPageState();
}

class _FitBinPageState extends State<FitBinPage> with Sending {
  late _Json _bin = widget.bin;
  bool _relabelled = false;

  Future<bool> _do(Future<dynamic> Function(ApiClient, String address) work) => send((api) async {
        final now = await work(api, '/api/smart/bins/${_bin['id']}') as _Json;
        if (mounted) setState(() => _bin = now);
      });

  Future<void> _fit(DateTime on) => _do((api, at) => api.post('$at/fit', {'fittedOn': isoDay(on), 'version': _bin['version']}));

  Future<void> _earlier(Services s) async {
    final today = DateUtils.dateOnly(s.now());
    final on = await showDatePicker(context: context, firstDate: DateUtils.addDaysToDate(today, -60), lastDate: today, initialDate: today);
    if (on != null && mounted) await _fit(on);
  }

  Future<void> _photo(Services s) async {
    String? path;
    try {
      path = await s.camera.take();
    } on PlatformException {
      if (mounted) say(context, s.t('cameraFailed'));
    }
    if (path == null || !mounted) return;
    await _do((api, at) => api.postForm('$at/photo', const {}, {'file': path!}, key: s.newId()));
  }

  Future<void> _broken(Services s) async {
    final why = await showReasons<String>(context, s.t('whatBroken'), brokenReasons, (r) async => r);
    if (why != null && mounted) await _do((api, at) => api.post('$at/broken', {'note': why, 'version': _bin['version']}));
  }

  Future<void> _label(Services s) async {
    final why = await showReasons<String>(context, s.t('whyLabel'), labelReasons, (r) async => r);
    if (why == null || !mounted) return;
    if (await _do((api, at) => api.post('$at/label', {'reason': why, 'version': _bin['version']})) && mounted) setState(() => _relabelled = true);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final (word, color) = _status(_bin);
        final t = s.t, b = _bin, fitted = b['status'] == 'FITTED', isNew = b['status'] == 'NEW', photo = b['photo'] as _Json?;
        return WorkPage(title: t('bin', b['binNo']), bottom: [
          ...problem,
          if (isNew) FilledButton.icon(key: const Key('fit'), onPressed: busy ? null : () => _fit(s.now()), icon: const Icon(Icons.check), label: Text(t('markFitted')))
          else if (fitted && photo == null)
            FilledButton.icon(key: const Key('bin-photo'), onPressed: busy ? null : () => _photo(s), icon: const Icon(Icons.photo_camera_outlined), label: Text(t('takePhoto'))),
        ], children: [
          PickTile(
              lead: Dot(text: '${b['binNo']}', back: color, size: 56), title: b['washroom'] as String,
              sub: fitted && b['fittedOn'] != null ? t('fittedOn', dayText(b['fittedOn'] as String)) : t(word)),
          if (b['status'] == 'BROKEN') Note([if (b['brokenNote'] != null) t.reason(b['brokenNote'] as String), t('brokenTold')].join('\n'), Tone.bad, icon: Icons.warning_amber_rounded),
          if (_relabelled) Note(t('printNew'), Tone.watch, icon: Icons.print_outlined)
          else if (b['labelPrinted'] != true) Note(t('notPrinted'), Tone.watch, icon: Icons.print_outlined),
          if (photo != null) ...[
            FutureBuilder(
                future: s.picture(photo['fileId'] as int),
                builder: (_, p) => p.data == null ? const SizedBox.shrink()
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.memory(p.data!, height: 240, fit: BoxFit.cover, cacheWidth: 1000, errorBuilder: (_, _, _) => const SizedBox.shrink()))),
            Note(t('photoSaved'), Tone.good, icon: Icons.check),
            if (fitted) OutlinedButton.icon(key: const Key('bin-photo'), onPressed: busy ? null : () => _photo(s), icon: const Icon(Icons.photo_camera_outlined), label: Text(t('takeAgain'))),
          ],
          if (isNew) OutlinedButton.icon(key: const Key('fit-earlier'), onPressed: busy ? null : () => _earlier(s), icon: const Icon(Icons.event), label: Text(t('fittedEarlier'))),
          if (isNew || fitted) OutlinedButton.icon(key: const Key('broken'), onPressed: busy ? null : () => _broken(s), icon: const Icon(Icons.report_outlined), label: Text(t('markBroken'))),
          if (isNew || fitted) OutlinedButton.icon(key: const Key('new-label'), onPressed: busy ? null : () => _label(s), icon: const Icon(Icons.qr_code_2), label: Text(t('newLabel'))),
        ]);
      });
}

/// The labels of a school, to print or to send.
class LabelsPage extends StatefulWidget {
  const LabelsPage(this.udise, {super.key});
  final String udise;

  @override
  State<LabelsPage> createState() => _LabelsPageState();
}

class _LabelsPageState extends State<LabelsPage> with FromServer {
  bool _busy = false;

  @override
  String get address => '/api/smart/bins/labels?udise=${widget.udise}';

  Future<void> _out(Services s, List<LabelPaper> papers, {required bool print}) async {
    setState(() => _busy = true);
    try {
      final pictures = <Uint8List>[for (final p in papers) await labelPng(p)];
      await s.labelsOut('Labels ${widget.udise}', pictures, print: print);
    } on Exception {
      if (mounted) say(context, s.t('cannotOpen'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, papers = [
          for (final x in answer as List? ?? const [])
            LabelPaper(
                school: (x as _Json)['school'] as String, udise: x['udise'] as String, washroom: x['washroom'] as String, bin: t('bin', x['binNo']), code: x['code'] as String,
                grid: [for (final r in x['grid'] as List) r as String]),
        ];
        return WorkPage(title: t('labels'), bottom: [
          if (papers.isNotEmpty) ...[
            FilledButton.icon(key: const Key('print'), onPressed: _busy ? null : () => _out(s, papers, print: true), icon: const Icon(Icons.print_outlined), label: Text(t('print'))),
            OutlinedButton.icon(key: const Key('send-pdf'), onPressed: _busy ? null : () => _out(s, papers, print: false), icon: const Icon(Icons.share), label: Text(t('sendPdf'))),
          ],
        ], children: [
          ...state,
          if (answer != null) Text(t('labelsN', papers.length), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          if (papers.isNotEmpty) Note(t('labelsHelp'), Tone.plain),
          for (final p in papers)
            Center(
                child: Semantics(
                    label: '${p.bin}, ${p.washroom}',
                    child: Container(
                        decoration: BoxDecoration(border: Border.all(color: Look.line)), width: 240, height: 240 * 72 / 63.5, child: CustomPaint(painter: p)))),
        ]);
      });
}

/// Scans the label on a dustbin and tells whose it is and whether it is still right.
class CheckLabelPage extends StatefulWidget {
  const CheckLabelPage({super.key});

  @override
  State<CheckLabelPage> createState() => _CheckLabelPageState();
}

class _CheckLabelPageState extends State<CheckLabelPage> {
  bool _busy = false, _failed = false;
  String? _error;
  _Json? _found;

  Future<void> _read(Services s, String text) async {
    if (_busy || _found != null || _error != null) return;
    setState(() => _busy = true);
    String? why;
    _Json? found;
    try {
      found = await s.api.post('/api/smart/bins/check', {'text': text}) as _Json;
      unawaited(HapticFeedback.mediumImpact());
    } on TryLater {
      why = s.t('noAnswer');
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      why = s.t.answer(e.reason);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = why;
      _found = found;
    });
  }

  void _next() => setState(() {
        _failed = false;
        _error = null;
        _found = null;
      });

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, x = _found, still = x == null && _error == null && !_failed;
        return WorkPage(title: t('checkLabel'), bottom: [
          if (!still) FilledButton.icon(key: const Key('scan-next'), onPressed: _next, icon: const Icon(Icons.qr_code_scanner), label: Text(t(_failed || _error != null ? 'tryAgain' : 'scanNext'))),
        ], children: [
          if (still) ...[
            AspectRatio(
                aspectRatio: 1,
                child: CustomPaint(
                    foregroundPainter: const ScanCorners(),
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: ColoredBox(
                                color: Colors.black, child: s.scanner(onCode: (text) => unawaited(_read(s, text)), onFailed: () => mounted ? setState(() => _failed = true) : null)))))),
            Text(t(_busy ? 'checking' : 'aim'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ],
          if (_failed) Note(t('noCamera'), Tone.bad, icon: Icons.no_photography_outlined),
          if (_error != null) Note(_error!, Tone.bad, icon: Icons.error_outline),
          if (x != null) ...[
            switch (x['result']) {
              'OK' => Note(t('labelRight'), Tone.good, icon: Icons.check),
              'CANCELLED' => Note(t('labelOld'), Tone.bad, icon: Icons.block),
              _ => Note(t('labelUnknown'), Tone.bad, icon: Icons.help_outline),
            },
            if (x['school'] != null)
              PickTile(
                  lead: Dot(text: '${x['binNo']}', back: _status({'status': x['binStatus']}).$2, size: 56), title: x['school'] as String,
                  sub: '${t('bin', x['binNo'])}, ${x['washroom']}\n${t(_status({'status': x['binStatus']}).$1)}'),
          ],
        ]);
      });
}
