import 'dart:async';

import 'package:flutter/material.dart';

import 'attend_home.dart';
import 'attend_page.dart';
import 'frame.dart';
import 'look.dart';
import 'services.dart';

/// In place of the buttons for work while a driver or Maitrin has not marked attendance: why, and the way to do it.
class ComeFirst extends StatelessWidget {
  const ComeFirst({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t;
        // a press changes nothing then: only the manager can
        if (s.sync.workDay()?.absent ?? false) return Note(t('aAbsent'), Tone.bad, icon: Icons.event_busy_outlined);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          Note(t('comeFirst'), Tone.watch, icon: Icons.schedule),
          FilledButton.icon(
              key: const Key('come-first'), onPressed: () => unawaited(open<void>(c, const ComePage())),
              icon: const Icon(Icons.event_available, size: 28), label: Text(cameText(s))),
        ]);
      });
}

/// The same as a page, in place of one for work.
class ComeFirstPage extends StatelessWidget {
  const ComeFirstPage({super.key});

  @override
  Widget build(BuildContext context) => WorkPage(title: Services.of(context).t('aMark'), children: const [ComeFirst()]);
}
