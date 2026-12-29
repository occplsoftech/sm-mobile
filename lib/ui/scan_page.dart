import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/waste.dart';
import 'bin_page.dart';
import 'look.dart';
import 'services.dart';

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
  String? _error, _last;
  DateTime _lastAt = DateTime(2000);

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _read(Services s, String text) {
    if (_busy || (text == _last && DateTime.now().difference(_lastAt) < _again)) return;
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

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t;
        return Scaffold(
            appBar: AppBar(title: Text(t(_typed ? 'typeCode' : 'scan'))),
            body: Sheet(children: [
              if (_error != null) Note(_error!, Tone.bad, icon: Icons.error_outline),
              if (_busy) Note(t('checking'), Tone.plain),
              if (_typed) ...[
                TextField(
                    key: const Key('code'), controller: _code, autofocus: true, maxLength: 60, textAlign: TextAlign.center, autocorrect: false, enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters, style: const TextStyle(fontSize: 22, letterSpacing: 2, fontWeight: FontWeight.w600),
                    onSubmitted: (v) => _check(s, v), decoration: InputDecoration(labelText: t('codeLabel'), counterText: '')),
                FilledButton(key: const Key('code-next'), onPressed: _busy ? null : () => _check(s, _code.text), child: Text(t('nextStep'))),
                OutlinedButton.icon(
                    key: const Key('to-scan'), icon: const Icon(Icons.qr_code_scanner), label: Text(t('scan')),
                    onPressed: () => setState(() {
                          _typed = false;
                          _error = null;
                        })),
              ] else ...[
                Text(t('aim'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(16)),
                        foregroundDecoration: BoxDecoration(border: Border.all(color: Look.yellow, width: 6), borderRadius: BorderRadius.circular(16)),
                        child: s.scanner(
                            onCode: (x) => _read(s, x),
                            onFailed: () => setState(() {
                                  _typed = true;
                                  _error = t('noScanner');
                                })))),
                OutlinedButton(
                    key: const Key('to-type'), child: Text(t('typeCode')),
                    onPressed: () => setState(() {
                          _typed = true;
                          _error = null;
                        })),
              ],
            ]));
      });
}
