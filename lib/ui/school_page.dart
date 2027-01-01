import 'dart:async';

import 'package:flutter/material.dart';

import '../api/desk.dart';
import '../i18n/texts.dart';
import 'confirm_page.dart';
import 'counts.dart';
import 'frame.dart';
import 'girls_page.dart';
import 'look.dart';
import 'me_page.dart';
import 'problem_page.dart';
import 'receipt_page.dart';
import 'services.dart';
import 'tabs.dart';

SchoolDesk? schoolDesk(Services s) => s.sync.desk == null ? null : SchoolDesk(s.sync.desk!);

/// The tabs of a principal and of school staff.
class SchoolTabs extends StatelessWidget {
  const SchoolTabs({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = schoolDesk(s);
        return TabShell([
          TabPage(firstTab, Icons.home, t('today'), (_) => const SchoolPage()),
          if (desk != null && desk.blocked == null) ...[
            TabPage('waste', Icons.delete_outline, t('wasteTab'), (_) => const SchoolWastePage()),
            TabPage('receipts', Icons.receipt_long, t('receipts'), (_) => const PastPage()),
            TabPage('problem', Icons.warning_rounded, t('problemTab'), (_) => const ProblemPage()),
          ],
          TabPage('me', Icons.person, t('me'), (_) => const MePage()),
        ]);
      });
}

/// The first page of a principal and of school staff: the counts, what comes, and what waits for their answer.
class SchoolPage extends StatelessWidget {
  const SchoolPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = schoolDesk(s), blocked = desk?.blocked, who = s.api.person;
        return WorkPage(over: hello(s), title: who?.school ?? who?.name ?? '', children: [
          const DeskState(),
          if (desk == null) ...noDesk(s)
          else if (blocked != null) Note(t.answer(blocked), Tone.watch)
          else ...[
            Counts([
              Count(key: const Key('count-pads'), color: Look.blue, icon: Icons.inventory_2_outlined, number: num3(desk.padsOfMonth(isoDay(s.now()))), label: t('cPadsMonth'), onTap: () => s.go('receipts')),
              Count(key: const Key('count-bins'), color: Look.orange, icon: Icons.delete_outline, number: '${desk.waiting?.left ?? 0}', label: t('cBinsLeft'), onTap: () => s.go('waste')),
              Count(key: const Key('count-receipts'), color: Look.green, icon: Icons.receipt_long, number: '${desk.receipts}', label: t('receipts'), onTap: () => s.go('receipts')),
              Count(
                  key: const Key('count-problems'), color: desk.openReports == 0 ? Look.green : Look.red, icon: desk.openReports == 0 ? Icons.check_circle_outline : Icons.warning_rounded,
                  number: '${desk.openReports}', label: t('cProblems'), onTap: () => s.go('problem')),
            ]),
            ..._pads(c, t, desk),
            PickTile(
                key: const Key('girls'), lead: const Dot(icon: Icons.groups, back: Look.purple), title: t('girls'),
                sub: [desk.girls == null ? t('gNone') : t('gTotalNow', num3(desk.girls!.total)), if (desk.girlsWaiting != null) t('gWaits')].join('\n'),
                onTap: () => unawaited(open<void>(c, const GirlsPage()))),
          ],
          ...testNote(s),
        ]);
      });

  static List<Widget> _pads(BuildContext c, Texts t, SchoolDesk desk) {
    final check = desk.deliveries.where((d) => d.waiting).firstOrNull, a = desk.arriving;
    void answer({bool fewer = false}) => unawaited(open<void>(c, ConfirmPage(check!, fewer: fewer)));
    return [
      if (check != null)
        NextCard(
            picture: 'assets/pack.png', over: '${t('padsCame')}, ${dayText(check.day)}', title: t('didAllCome'),
            lines: ['${t('pads', num3(check.pads))}, ${t('packets', num3(check.packets))}'],
            children: [
              FilledButton.icon(key: const Key('check'), onPressed: answer, icon: const Icon(Icons.check, size: 28), label: Text(t('yesAll'))),
              OutlinedButton.icon(key: const Key('fewer-came'), onPressed: () => answer(fewer: true), icon: const Icon(Icons.remove_circle_outline), label: Text(t('noFewer'))),
            ]),
      if (a != null) ...[
        NextCard(
            picture: 'assets/pack.png', over: a.today ? t('arriveToday') : t('arriveOn', dayText(a.day)), tags: [if (a.onTheWay) Tag(t('onTheWay'), Tone.good)],
            title: a.pads == 0 ? t('onlyVisit') : t('pads', num3(a.pads)), titleSize: 26,
            lines: [
              [if (a.pads > 0) t('packets', num3(a.packets)), if (a.expectedAt != null) t('expected', a.expectedAt)].join(', '),
              [?a.vehicle, if (a.staff != null) '${a.staff} (${t('maitrin')})' else if (a.driver != null) '${a.driver} (${t('driver')})'].join(', '),
            ].where((l) => l.isNotEmpty).toList()),
        if (a.today && a.pads > 0) Note(t('countAndSign'), Tone.watch),
      ],
      if (check == null && a == null)
        NextCard(picture: 'assets/pack.png', title: t('nothingComes'), lines: [if (desk.nextDay != null) t('nextDelivery', dayText(desk.nextDay!))]),
    ];
  }
}

/// Before anything was loaded.
List<Widget> noDesk(Services s) => s.sync.busy
    ? const [Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()))]
    : [
        Note(s.t('noDeskYet'), Tone.watch, icon: Icons.wifi),
        FilledButton.icon(key: const Key('update'), onPressed: s.sync.run, icon: const Icon(Icons.refresh), label: Text(s.t('update'))),
      ];

/// All deliveries: one that waits is answered, of the others there is a receipt.
class PastPage extends StatelessWidget {
  const PastPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, all = schoolDesk(s)?.deliveries ?? const <Given>[];
        return WorkPage(title: t('pastDeliveries'), children: [
          const DeskState(),
          if (all.isEmpty) Note(t('noneDoneYet'), Tone.plain),
          for (final d in all)
            PickTile(
                key: Key('delivery-${d.id}'),
                lead: Dot(icon: d.waiting || d.short ? Icons.priority_high : Icons.check, back: d.waiting || d.short ? Look.orange : Look.green),
                title: '${dayText(d.day)}, ${t('pads', num3(d.pads))}',
                sub: d.waiting ? t('refusedTag') : d.short ? t('missing', num3(d.pads - d.confirmed!)) : t('receipt'),
                onTap: () => unawaited(open<void>(c, d.waiting ? ConfirmPage(d) : ReceiptPage(d)))),
        ]);
      });
}

/// Who comes for the waste, and what was taken lately.
class SchoolWastePage extends StatelessWidget {
  const SchoolWastePage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = schoolDesk(s), w = desk?.waiting;
        const big = TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w700), small = TextStyle(fontSize: 15, color: Look.quiet);
        Widget box(Color? back, List<Widget> inside) => Container(
            width: double.infinity, padding: const EdgeInsets.all(16), decoration: Look.box(back),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: inside));
        Widget top(Widget left, String right) => Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [left, Text(right, style: small)]);
        return WorkPage(title: t('wasteRequests'), children: [
          const DeskState(),
          if (w == null) Note(t('noWasteRequest'), Tone.plain)
          else
            box(Look.yellowSoft, [
              top(Tag(t(w.late ? 'late' : 'waitingTag'), w.late ? Tone.bad : Tone.plain), binsText(t, w.bins)),
              Text(w.who == null ? t('nobodyYet') : t('willCome', w.who), style: big),
              Text(t('byDay', dayText(w.dueOn)), style: const TextStyle(fontSize: 16)),
            ]),
          if (desk != null && desk.done.isNotEmpty) Text(t('earlier'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.quiet)),
          for (final d in desk?.done ?? const <WasteVisit>[])
            box(null, [
              top(Tag(t(d.bags > 0 ? 'wasteTaken' : d.missed > 0 ? 'couldNot' : 'noWaste'), d.bags == 0 && d.missed > 0 ? Tone.watch : Tone.good), dayText(d.day ?? d.dueOn)),
              if (d.bags > 0) Row(spacing: 10, children: [
                ExcludeSemantics(child: Image.asset('assets/bag.png', width: 36)),
                Expanded(child: Text(bagsText(t, d.bags, d.grams), style: big)),
              ]),
            ]),
        ]);
      });
}
