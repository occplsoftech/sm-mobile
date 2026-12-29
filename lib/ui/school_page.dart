import 'dart:async';

import 'package:flutter/material.dart';

import '../api/desk.dart';
import '../config.dart';
import '../i18n/texts.dart';
import 'confirm_page.dart';
import 'frame.dart';
import 'look.dart';
import 'problem_page.dart';
import 'receipt_page.dart';
import 'services.dart';

SchoolDesk? schoolDesk(Services s) => s.sync.desk == null ? null : SchoolDesk(s.sync.desk!);

/// The first page of a principal and of school staff: what comes, or what waits for their answer.
class SchoolPage extends StatelessWidget {
  const SchoolPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = schoolDesk(s), blocked = desk?.blocked, who = s.api.person;
        return HomeFrame(
            name: who?.school ?? who?.name ?? '',
            foot: desk == null || blocked != null || desk.deliveries.isEmpty ? null : _Past(() => unawaited(open<void>(c, const PastPage()))),
            children: [
              const DeskState(),
              if (desk == null) ...noDesk(s)
              else if (blocked != null) Note(t.answer(blocked), Tone.watch)
              else ...[
                ..._pads(c, t, desk),
                OutlinedButton.icon(key: const Key('problem'), onPressed: () => unawaited(open<void>(c, const ProblemPage())),
                    icon: const Icon(Icons.warning_amber_rounded), label: Text(t('reportProblem'))),
                OutlinedButton.icon(key: const Key('waste'), onPressed: () => unawaited(open<void>(c, const SchoolWastePage())),
                    icon: const Icon(Icons.delete_outline), label: Text(t('wasteRequests'))),
              ],
              if (testServer) Text(t('testApp'), textAlign: TextAlign.center, style: const TextStyle(color: Look.quiet, fontSize: 14)),
            ]);
      });

  static List<Widget> _pads(BuildContext c, Texts t, SchoolDesk desk) {
    final check = desk.deliveries.where((d) => d.waiting).firstOrNull, a = desk.arriving;
    return [
      if (check != null) ...[
        PinkCard(chips: [(t('padsCame'), false)], title: t('pads', num3(check.pads)), titleSize: 32, picture: a == null,
            lines: ['${t('packets', num3(check.packets))}, ${dayText(check.day)}']),
        FilledButton.icon(key: const Key('check'), style: Look.green52, onPressed: () => unawaited(open<void>(c, ConfirmPage(check))),
            icon: const Icon(Icons.chevron_right, size: 28), label: Text(t('didTheyCome'))),
      ],
      if (a != null) ...[
        PinkCard(
            chips: [(a.today ? t('arriveToday') : t('arriveOn', dayText(a.day)), false), if (a.onTheWay) (t('onTheWay'), true)],
            title: a.pads == 0 ? t('onlyVisit') : t('pads', num3(a.pads)), titleSize: 32, picture: true,
            lines: [
              [if (a.pads > 0) t('packets', num3(a.packets)), if (a.expectedAt != null) t('expected', a.expectedAt)].join(', '),
              [?a.vehicle, if (a.staff != null) '${a.staff} (${t('maitrin')})' else if (a.driver != null) '${a.driver} (${t('driver')})'].join(', '),
            ].where((l) => l.isNotEmpty).toList()),
        if (a.today && a.pads > 0) Note(t('countAndSign'), Tone.watch),
      ],
      if (check == null && a == null)
        Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Look.tile, borderRadius: BorderRadius.circular(32)),
            child: Column(spacing: 10, children: [
              ExcludeSemantics(child: Image.asset('assets/pack.png', width: 110)),
              Text(t('nothingComes'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
              if (desk.nextDay != null) Text(t('nextDelivery', dayText(desk.nextDay!)), style: const TextStyle(fontSize: 17)),
            ])),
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

class _Past extends StatelessWidget {
  const _Past(this.onTap);
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).t;
    return InkWell(
        key: const Key('past'),
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
            child: Row(spacing: 8, children: [
              Expanded(child: Text(t('pastDeliveries'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              Expanded(child: Text(t('receipts'), textAlign: TextAlign.end, style: const TextStyle(fontSize: 16, color: Look.quiet))),
              const Icon(Icons.chevron_right, color: Look.quiet),
            ])));
  }
}

/// All deliveries: one that waits is answered, of the others there is a receipt.
class PastPage extends StatelessWidget {
  const PastPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, all = schoolDesk(s)?.deliveries ?? const <Given>[];
        return WorkPage(title: t('pastDeliveries'), children: [
          const DeskState(),
          for (final d in all)
            PickTile(
                key: Key('delivery-${d.id}'),
                lead: Dot(icon: d.waiting || d.short ? Icons.priority_high : Icons.check, back: d.waiting || d.short ? const Color(0xffd9a400) : Look.green),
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
        Widget box(Color back, List<Widget> inside) => Container(
            padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: inside));
        Widget top(Widget left, String right) => Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [left, Text(right, style: small)]);
        return WorkPage(title: t('wasteRequests'), bottom: [
          OutlinedButton.icon(key: const Key('problem'), onPressed: () => unawaited(open<void>(c, const ProblemPage())),
              icon: const Icon(Icons.warning_amber_rounded), label: Text(t('reportProblem'))),
        ], children: [
          const DeskState(),
          if (w == null) Note(t('noWasteRequest'), Tone.plain)
          else
            box(Look.yellowSoft, [
              top(Chip2(t(w.late ? 'late' : 'waitingTag')), binsText(t, w.bins)),
              Text(w.who == null ? t('nobodyYet') : t('willCome', w.who), style: big),
              Text(t('byDay', dayText(w.dueOn)), style: const TextStyle(fontSize: 16)),
            ]),
          if (desk != null && desk.done.isNotEmpty) Text(t('earlier'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.quiet)),
          for (final d in desk?.done ?? const <WasteVisit>[])
            box(Look.tile, [
              top(Tag(t(d.bags > 0 ? 'wasteTaken' : d.missed > 0 ? 'couldNot' : 'noWaste'), d.bags == 0 && d.missed > 0 ? Tone.watch : Tone.good), dayText(d.day ?? d.dueOn)),
              if (d.bags > 0) Row(spacing: 10, children: [
                ExcludeSemantics(child: Image.asset('assets/bag.png', width: 36)),
                Expanded(child: Text(bagsText(t, d.bags, d.grams), style: big)),
              ]),
            ]),
        ]);
      });
}
