import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/desk.dart';
import 'frame.dart';
import 'look.dart';
import 'school_page.dart';
import 'services.dart';

const _mostGirls = 2000;

/// The number of girls in each class: what counts now, what waits for approval, and new numbers.
class GirlsPage extends StatefulWidget {
  const GirlsPage({super.key});

  @override
  State<GirlsPage> createState() => _GirlsPageState();
}

class _GirlsPageState extends State<GirlsPage> with Sending {
  /// A field for each class while new numbers are written.
  Map<int, TextEditingController>? _fields;
  bool _checked = false;

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  void _close() {
    for (final f in _fields?.values ?? const <TextEditingController>[]) {
      f.dispose();
    }
  }

  void _change(SchoolDesk desk) => setState(() => _fields = {
        for (final c in desk.classes) c: TextEditingController(text: desk.girls?.of[c]?.toString() ?? ''),
      });

  int? _number(int c) {
    final n = int.tryParse(_fields![c]!.text);
    return n == null || n > _mostGirls ? null : n;
  }

  Future<void> _send() async {
    setState(() => _checked = true);
    if (_fields!.keys.any((c) => _number(c) == null)) return;
    final nav = Navigator.of(context), t = Services.of(context).t, girls = {for (final c in _fields!.keys) '$c': _number(c)!};
    if (await send((api) => api.post('/api/smart/my-school/counts', {'girls': girls}))) {
      unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => OkPage(t('gSent'), t('gWaitHelp')))));
    }
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = schoolDesk(s), fields = _fields, now = desk?.girls, waits = desk?.girlsWaiting, no = desk?.girlsRefused;
        final may = desk != null && desk.mayCount && desk.classes.isNotEmpty && waits == null;
        List<Widget> numbers(Girls g) => [for (final e in g.of.entries) Fact(t('gClass', e.key), num3(e.value)), Fact(t('gTotal'), num3(g.total))];
        Widget head(String text) => Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700));
        return WorkPage(title: t('girls'), bottom: [
          ...problem,
          if (fields != null) FilledButton.icon(key: const Key('girls-send'), onPressed: busy ? null : _send, icon: const Icon(Icons.chevron_right, size: 28), label: Text(t('gSend')))
          else if (may) FilledButton.icon(key: const Key('girls-change'), onPressed: () => _change(desk), icon: const Icon(Icons.edit_outlined), label: Text(t(now == null ? 'gEnter' : 'gChange'))),
        ], children: [
          const DeskState(),
          if (desk == null) ...noDesk(s)
          else if (fields != null) ...[
            Question(t('gHelp')),
            for (final e in fields.entries)
              TextField(
                  key: Key('girls-${e.key}'), controller: e.value, keyboardType: TextInputType.number, maxLength: 4, enabled: !busy, textAlign: TextAlign.center,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700), onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: t('gClass', e.key), counterText: '', errorText: _checked && _number(e.key) == null ? t('between0', num3(_mostGirls)) : null)),
          ] else ...[
            if (no != null && waits == null) Note([t('gRefused'), ?no.note].join('\n'), Tone.bad, icon: Icons.error_outline),
            if (waits != null) ...[Note('${t('gWaits')}\n${t('gWaitHelp')}', Tone.watch, icon: Icons.hourglass_top), head(t('gSentNumbers')), ...numbers(waits)],
            head(t('gApproved')),
            if (now == null) Note(t('gNone'), Tone.plain) else ...numbers(now),
            if (!desk.mayCount) Note(t('gOnlyPrincipal'), Tone.plain),
          ],
        ]);
      });
}
