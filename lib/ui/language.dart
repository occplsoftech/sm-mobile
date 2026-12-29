import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n/texts.dart';
import 'services.dart';

const languageSetting = 'language';

class LanguageChoice extends StatelessWidget {
  const LanguageChoice({super.key});

  @override
  Widget build(BuildContext context) => Live(
      builder: (_, s) => SegmentedButton<Lang>(
          showSelectedIcon: false,
          segments: [for (final l in Lang.values) ButtonSegment(value: l, label: Text(l.label))],
          selected: {s.t.lang},
          onSelectionChanged: (l) {
            s.t.lang = l.first;
            unawaited(s.db.setSetting(languageSetting, l.first.name));
          }));
}
