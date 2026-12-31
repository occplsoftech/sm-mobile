import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n/texts.dart';
import 'frame.dart';
import 'look.dart';
import 'school_page.dart';
import 'services.dart';

/// The school tells the hub that something is wrong, and reads the answers to earlier reports.
class ProblemPage extends StatefulWidget {
  const ProblemPage({super.key});

  @override
  State<ProblemPage> createState() => _ProblemPageState();
}

class _ProblemPageState extends State<ProblemPage> with Sending {
  static const _icons = {
    'pNoPads': Icons.inventory_2_outlined, 'pBinBroken': Icons.delete_outline, 'pNotTaken': Icons.local_shipping_outlined, 'pOther': Icons.edit_outlined,
  };
  final _details = TextEditingController();
  String? _what;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  /// What the hub gets, or null while it says too little: the choice in English, as the server keeps it, then the school's own words.
  String? get _text {
    final own = _details.text.trim(), what = _what;
    if (what == null) return null;
    if (what == 'pOther') return own.length < 10 ? null : own;
    return '${englishReason(what)}.${own.isEmpty ? '' : ' $own'}';
  }

  Future<void> _send(String text) async {
    final done = await send((api) => api.post('/api/smart/my-school/problems', {'details': text}));
    if (!done || !mounted) return;
    final t = Services.of(context).t;
    setState(() => _what = null); // the page stays in its tab
    _details.clear();
    unawaited(open<void>(context, OkPage(t('reported'), t('reportedHelp'))));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, text = _text, earlier = schoolDesk(s)?.reports ?? const [];
        return WorkPage(title: t('reportProblem'), bottom: [
          ...problem,
          FilledButton.icon(key: const Key('send'), onPressed: busy || text == null ? null : () => _send(text), icon: const Icon(Icons.chevron_right, size: 28), label: Text(t('sendToHub'))),
        ], children: [
          Question(t('whatHappened')),
          for (final e in _icons.entries)
            PickTile(key: Key(e.key), lead: Icon(e.value, size: 30, color: Look.main), title: t(e.key), on: _what == e.key, onTap: () => setState(() => _what = e.key)),
          TextField(
              key: const Key('details'), controller: _details, onChanged: (_) => setState(() {}), minLines: 2, maxLines: 5, maxLength: 400, style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(labelText: t('writeShort'), alignLabelWithHint: true, helperText: _what == 'pOther' && text == null ? t('tenLetters') : null)),
          if (earlier.isNotEmpty) Text(t('earlierReports'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.quiet)),
          for (final p in earlier)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                      Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Tag(t(p.open ? 'openTag' : 'answeredTag'), p.open ? Tone.watch : Tone.good), Text(whenText(p.at), style: const TextStyle(fontSize: 14, color: Look.quiet)),
                      ]),
                      Text(t.problem(p.details), style: const TextStyle(fontSize: 16)),
                      if (p.answer != null) Text(p.answer!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ]))),
        ]);
      });
}
