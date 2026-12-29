import 'package:flutter/material.dart';

import '../data/local_db.dart';
import '../i18n/texts.dart';
import 'look.dart';
import 'services.dart';

/// Asks why something could not be done: one of the known [reasons], or in the person's own words. [save] gets it in English
/// and makes the entry; null when the person did not answer.
Future<Entry?> showReasons(BuildContext c, String title, List<String> reasons, Future<Entry> Function(String) save) => showModalBottomSheet<Entry>(
    context: c, isScrollControlled: true, useSafeArea: true, showDragHandle: true, builder: (_) => _Reasons(title, reasons, save));

class _Reasons extends StatefulWidget {
  const _Reasons(this.title, this.reasons, this.save);
  final String title;
  final List<String> reasons;
  final Future<Entry> Function(String) save;

  @override
  State<_Reasons> createState() => _ReasonsState();
}

class _ReasonsState extends State<_Reasons> {
  final _other = TextEditingController();
  bool _writes = false, _short = false, _saving = false;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  Future<void> _save(Services s, String reason) async {
    if (_saving) return;
    setState(() => _saving = true);
    final nav = Navigator.of(context), entry = await widget.save(reason);
    if (mounted) nav.pop(entry);
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t;
    return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Sheet(children: [
          Text(widget.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          if (_saving) const LinearProgressIndicator(),
          for (final r in widget.reasons)
            OutlinedButton(key: Key(r), onPressed: _saving ? null : () => _save(s, englishReason(r)), child: Text(t(r))),
          if (!_writes) OutlinedButton(key: const Key('rOther'), onPressed: () => setState(() => _writes = true), child: Text(t('rOther'))),
          if (_writes) ...[
            TextField(
                key: const Key('reason'), controller: _other, autofocus: true, maxLength: 300, minLines: 2, maxLines: 4, style: const TextStyle(fontSize: 18),
                decoration: InputDecoration(labelText: t('rOther'), errorText: _short ? t('reasonShort') : null)),
            FilledButton(
                key: const Key('save-reason'),
                onPressed: _saving ? null : () => _other.text.trim().length < 3 ? setState(() => _short = true) : _save(s, _other.text.trim()),
                child: Text(t('save'))),
          ],
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('cancel'))),
        ]));
  }
}
