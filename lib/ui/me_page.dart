import 'dart:async';

import 'package:flutter/material.dart';

import 'entries_page.dart';
import 'field_stock.dart';
import 'fit_bins.dart';
import 'frame.dart';
import 'history_page.dart';
import 'language.dart';
import 'lists.dart';
import 'look.dart';
import 'manager_page.dart';
import 'manager_team.dart';
import 'services.dart';

/// Who is signed in, and what belongs to the person and not to the work: the language, the saved entries, signing out.
class MePage extends StatelessWidget {
  const MePage({super.key});

  Future<void> _signOut(BuildContext c, Services s) async {
    if (s.sync.entries.isNotEmpty) return say(c, s.t('signOutWait'));
    await s.api.signOut();
    s.sync.clear();
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, who = s.api.person, manager = who?.role == 'MANAGER', desk = manager ? hubDesk(s) : null;
        return WorkPage(title: t(manager ? 'moreTab' : 'me'), children: [
          PickTile(
              lead: Dot.of(who?.name ?? '', size: 56), title: who?.name ?? '',
              sub: [t(roleTexts[who?.role] ?? 'maitrin'), ?who?.school ?? who?.hub].join(', ')),
          if (desk != null)
            PickTile(
                key: const Key('open-problems'), lead: Dot(icon: Icons.warning_rounded, back: desk.openProblems == 0 ? Look.green : Look.red), title: t('problems'),
                sub: desk.openProblems == 0 ? t('noneOpen') : t('openCount', desk.openProblems), onTap: () => unawaited(open<void>(c, const HubProblemsPage()))),
          if (!s.sync.hasDesk)
            PickTile(
                key: const Key('entries'), lead: Dot(icon: Icons.cloud_upload_outlined, back: s.sync.refused > 0 ? Look.red : s.sync.unsent > 0 ? Look.orange : Look.green), title: t('entries'),
                sub: s.sync.refused > 0 ? t('refused', s.sync.refused) : s.sync.unsent > 0 ? t('unsent', s.sync.unsent) : t('noEntries'),
                onTap: () => unawaited(open<void>(c, const EntriesPage()))),
          ...hubLinks(c, s),
          Container(
              padding: const EdgeInsets.all(16), decoration: Look.box(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                Text(t('language'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const LanguageChoice(),
              ])),
          OutlinedButton.icon(key: const Key('sign-out'), onPressed: () => _signOut(c, s), icon: const Icon(Icons.logout), label: Text(t('signOut'))),
          UpdateRow(s),
          Text(t('version', s.appVersion), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Look.quiet)),
          ...testNote(s),
        ]);
      });
}

/// What a driver or Maitrin can look up besides the work of the day.
List<Widget> hubLinks(BuildContext c, Services s) {
  final t = s.t, role = s.api.person?.role;
  PickTile link(String key, IconData icon, Color back, String title, String sub, Widget Function() page) =>
      PickTile(key: Key(key), lead: Dot(icon: icon, back: back), title: t(title), sub: t(sub), onTap: () => unawaited(open<void>(c, page())));
  return [
    if (role == 'MAITRIN' || role == 'DRIVER') link('stock', Icons.inventory_2_outlined, Look.blue, 'stock', 'padsHere', () => const FieldStockPage()),
    if (role == 'MAITRIN') link('fit-bins', Icons.qr_code_2, Look.purple, 'fitBins', 'fitBinsSub', () => const FitBinsPage()),
    if (role == 'MAITRIN' || role == 'DRIVER') link('past', Icons.history, Look.green, 'workHistory', 'earlierTrips', () => const HistoryPage()),
  ];
}
