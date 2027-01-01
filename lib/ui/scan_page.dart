import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/waste.dart';
import '../data/sync.dart';
import 'bin_page.dart';
import 'collect_page.dart';
import 'come_first.dart';
import 'done_page.dart';
import 'look.dart';
import 'safe_page.dart';
import 'services.dart';
import 'step_page.dart';

/// Finds the dustbin of a code that is scanned or, when that does not work, typed. Then the page of that dustbin takes its place.
class ScanPage extends StatefulWidget {
  const ScanPage(this.jobId, {super.key, this.typed = false});
  final int jobId;
  final bool typed;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  /// The camera reads the same wrong code many times a second.
  static const _again = Duration(seconds: 3);

  final _code = TextEditingController();
  late bool _typed = widget.typed;
  bool _busy = false;

  /// Gloves and mask were confirmed today; null while that is looked up.
  bool? _safe;
  String? _error, _last;
  DateTime _lastAt = DateTime(2000);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_safe == null) unawaited(isSafe(Services.of(context)).then((x) => mounted ? setState(() => _safe ??= x) : null));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _read(Services s, String text) {
    if (_busy || !(ModalRoute.of(context)?.isCurrent ?? true) || (text == _last && DateTime.now().difference(_lastAt) < _again)) return;
    _last = text;
    _check(s, text);
  }

  Future<void> _check(Services s, String text) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final (bin, error) = await _find(s, text.trim());
    if (!mounted) return;
    if (bin != null) {
      HapticFeedback.mediumImpact();
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => BinPage(jobId: widget.jobId, binId: bin, label: text.trim())));
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
      _lastAt = DateTime.now();
    });
  }

  /// Which dustbin could not be emptied, when more than one is left, and why.
  Future<void> _missed(Services s, WasteJob job, List<BinView> left) async {
    final v = left.length == 1
        ? left.single
        : await showModalBottomSheet<BinView>(
            context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
            builder: (d) => Sheet(children: [
                  Text(s.t('whichBin'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  for (final v in left)
                    OutlinedButton.icon(
                        key: Key('missed-${v.bin.id}'), onPressed: () => Navigator.pop(d, v), icon: BinPicture(v.bin.no, done: false, width: 34),
                        label: Text('${s.t('bin', v.bin.no)}, ${v.bin.washroom}')),
                ]));
    if (v == null || !mounted) return;
    final entry = await missBin(context, s, job, v);
    if (entry == null || !mounted) return;
    unawaited(Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => DonePage(entry: entry, line: '${s.t('bin', v.bin.no)}: ${s.t.reason(entry.body['reason'] as String)}'))));
  }

  /// The dustbin, or what to tell the person.
  Future<(int?, String?)> _find(Services s, String text) async {
    final t = s.t, code = labelCode(text);
    BinLabel? known() => s.sync.waste?.job(widget.jobId)?.labelled(code!);
    if (code == null) return (null, t('notLabel'));
    if (known() == null) {
      // it may be of another school, or the label was made after the phone loaded the work
      try {
        await s.api.post('/api/smart/collect/requests/${widget.jobId}/check', {'label': text});
      } on Refused catch (e) {
        return (null, t.answer(e.reason));
      } on TryLater {
        return (null, t('unknownLabel'));
      } on SignInNeeded {
        await s.sync.run();
        return (null, null);
      }
      await s.sync.run();
    }
    final bin = known(), job = s.sync.waste?.job(widget.jobId);
    if (bin == null || job == null) return (null, t('unknownLabel'));
    if (!job.waiting) return (null, t('jobFinished'));
    return s.sync.bins(job).any((b) => b.bin.id == bin.binId && b.done) ? (null, t('binEntered')) : (bin.binId, null);
  }

  void _type(bool typed) => setState(() {
        _typed = typed;
        _error = null;
      });

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, job = s.sync.waste?.job(widget.jobId);
        final notes = [if (_error != null) Note(_error!, Tone.bad, icon: Icons.error_outline), if (_busy) Note(t('checking'), Tone.plain)];
        if (job == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('jobNotYours'), Tone.watch)]));
        if (s.sync.mustCome) return const ComeFirstPage();
        if (_safe == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        if (_safe == false) return SafePage(() => setState(() => _safe = true));
        if (_typed) {
          return Scaffold(
              appBar: AppBar(title: Text(job.school)),
              body: Sheet(children: [
                Text(t('typeCode'), style: const TextStyle(fontSize: 28, height: 1.3, fontWeight: FontWeight.w700)),
                ...notes,
                TextField(
                    key: const Key('code'), controller: _code, autofocus: true, maxLength: 60, textAlign: TextAlign.center, autocorrect: false, enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters, style: const TextStyle(fontSize: 22, letterSpacing: 2, fontWeight: FontWeight.w600),
                    onSubmitted: (v) => _check(s, v), decoration: InputDecoration(labelText: t('codeLabel'), counterText: '')),
                NextButton(key: const Key('code-next'), _busy ? null : () => _check(s, _code.text)),
                OutlinedButton.icon(key: const Key('to-scan'), icon: const Icon(Icons.qr_code_scanner), label: Text(t('scan')), onPressed: () => _type(false)),
              ]));
        }
        final bins = s.sync.bins(job), left = [for (final b in bins) if (!b.done) b];
        return Scaffold(
            backgroundColor: Look.dark,
            appBar: AppBar(
                backgroundColor: Look.dark, foregroundColor: Colors.white, systemOverlayStyle: SystemUiOverlayStyle.light,
                titleTextStyle: Theme.of(c).appBarTheme.titleTextStyle!.copyWith(color: Colors.white), title: Text(job.school)),
            body: Column(children: [
              Expanded(
                  flex: 11,
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                      child: Column(spacing: 12, children: [
                        Expanded(
                            child: AspectRatio(
                                aspectRatio: 1,
                                child: CustomPaint(
                                    foregroundPainter: const ScanCorners(),
                                    child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: ClipRRect(
                                            borderRadius: BorderRadius.circular(16),
                                            child: ColoredBox(
                                                color: Colors.black,
                                                child: s.scanner(
                                                    onCode: (x) => _read(s, x),
                                                    onFailed: () => setState(() {
                                                          _typed = true;
                                                          _error = t('noScanner');
                                                        })))))))),
                        Text(t('aim'), textAlign: TextAlign.center, textScaler: MediaQuery.textScalerOf(c).clamp(maxScaleFactor: 1.3),
                            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                      ]))),
              Expanded(
                  flex: 9,
                  child: Container(
                      width: double.infinity,
                      clipBehavior: Clip.antiAlias,
                      decoration: const BoxDecoration(color: Look.page, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
                      child: Sheet(children: [
                        ...notes,
                        LayoutBuilder(builder: (_, box) {
                          final two = box.maxWidth >= 300 && MediaQuery.textScalerOf(c).scale(10) < 14 && bins.length > 1;
                          return Wrap(spacing: 12, runSpacing: 12, children: [
                            for (final b in bins) SizedBox(width: two ? (box.maxWidth - 12) / 2 : box.maxWidth, child: _bin(s, b)),
                          ]);
                        }),
                        OutlinedButton.icon(key: const Key('to-type'), icon: const Icon(Icons.edit_outlined), label: Text(t('typeCode')), onPressed: () => _type(true)),
                        if (left.isNotEmpty) TextButton(key: const Key('missed'), onPressed: () => _missed(s, job, left), child: Text(t('couldNot'))),
                      ]))),
            ]));
      });

  Widget _bin(Services s, BinView v) {
    final missed = v.bin.result == BinResult.notCollected;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(spacing: 12, children: [
              BinPicture(v.bin.no, done: v.done && !missed),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                Text(v.bin.washroom, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
                v.done ? Tag(resultText(s.t, v.bin), missed ? Tone.bad : Tone.good) : Tag(s.t('waiting'), Tone.bad),
              ])),
            ])));
  }
}

/// The four yellow corners round the camera picture.
class ScanCorners extends CustomPainter {
  const ScanCorners();

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = Look.yellow..style = PaintingStyle.stroke..strokeWidth = 7..strokeCap = StrokeCap.round;
    const r = 22.0, long = 48.0, edge = 4.0;
    for (final (x, y) in const [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]) {
      canvas.save();
      canvas.translate(size.width / 2, size.height / 2);
      canvas.scale(x, y);
      canvas.translate(-size.width / 2 + edge, -size.height / 2 + edge);
      canvas.drawPath(Path()..moveTo(0, long)..lineTo(0, r)..quadraticBezierTo(0, 0, r, 0)..lineTo(long, 0), pen);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ScanCorners old) => false;
}
