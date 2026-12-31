import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../api/api_client.dart';
import '../api/desk.dart';
import 'frame.dart';
import 'look.dart';
import 'services.dart';

/// The receipt of an answered delivery. It is sent and printed as a picture of what stands here, so that Marathi looks right on paper too.
class ReceiptPage extends StatefulWidget {
  const ReceiptPage(this.given, {super.key});
  final Given given;

  @override
  State<ReceiptPage> createState() => _ReceiptPageState();
}

class _ReceiptPageState extends State<ReceiptPage> {
  final _paper = GlobalKey();
  Map<String, dynamic>? _r;
  String? _error;
  bool _busy = false, _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    _load();
  }

  Future<void> _load() async {
    final s = Services.of(context);
    String? why;
    Object? r;
    try {
      r = await s.api.get('/api/smart/deliveries/${widget.given.id}/receipt');
    } on TryLater {
      why = s.t('noAnswer');
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      why = s.t.answer(e.reason);
    }
    if (mounted) {
      setState(() {
        _r = r as Map<String, dynamic>?;
        _error = why;
      });
    }
  }

  Future<void> _out(Services s, {required bool print}) async {
    setState(() => _busy = true);
    try {
      final picture = await (_paper.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 3);
      final png = await picture.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      await s.receiptOut(widget.given.no, png!.buffer.asUint8List(), print: print);
    } on Exception {
      if (mounted) say(context, s.t('cannotOpen'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, r = _r;
        return WorkPage(title: t('receipt'), bottom: [
          if (r != null) ...[
            FilledButton.icon(key: const Key('send-pdf'), onPressed: _busy ? null : () => _out(s, print: false), icon: const Icon(Icons.share), label: Text(t('sendPdf'))),
            OutlinedButton.icon(key: const Key('print'), onPressed: _busy ? null : () => _out(s, print: true), icon: const Icon(Icons.print_outlined), label: Text(t('print'))),
          ] else if (_error != null)
            FilledButton.icon(key: const Key('again'), onPressed: _load, icon: const Icon(Icons.refresh), label: Text(t('tryAgain'))),
        ], children: [
          if (_error != null) Note(_error!, Tone.bad, icon: Icons.error_outline)
          else if (r == null) const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()))
          else RepaintBoundary(key: _paper, child: _Paper(r)),
        ]);
      });
}

class _Paper extends StatelessWidget {
  const _Paper(this.r);
  final Map<String, dynamic> r;

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).t, given = r['givenPads'] as int, got = r['confirmedPads'] as int?;
    String pads(int n) => t('pads', num3(n));
    final (icon, color, line) = got == null
        ? (Icons.info_outline, Look.quiet, t('closedByHub'))
        : got < given
            ? (Icons.warning_amber_rounded, Look.badInk, t('missing', num3(given - got)))
            : (Icons.check, Look.greenInk, t('schoolConfirmed'));
    return Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Look.main, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(r['foundation'] as String, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Look.quiet)),
          Text(t('deliveryReceipt'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
          Text(r['deliveryNo'] as String, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Look.quiet)),
          const SizedBox(height: 6),
          Fact(t('school'), r['school'] as String),
          Fact('UDISE', r['udise'] as String),
          Fact(t('hub'), r['hub'] as String),
          Fact(t('date'), dayText(r['givenOn'] as String)),
          Fact(t('given'), '${pads(given)}, ${t('packets', num3(r['packets'] as int))}'),
          if (r['leftPads'] as int > 0) Fact(t('leftBefore'), pads(r['leftPads'] as int)),
          if (got != null) Fact(t('padsReceived'), pads(got)),
          for (final b in r['batches'] as List) Fact(t('batch'), (b as Map)['batchNo'] as String),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
            Icon(icon, color: color),
            Flexible(child: Text(line, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color))),
          ]),
        ]));
  }
}
