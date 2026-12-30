import 'dart:async';

import 'package:flutter/material.dart';

import '../api/desk.dart';
import '../config.dart';
import '../i18n/texts.dart';
import 'frame.dart';
import 'look.dart';
import 'manager_attend.dart';
import 'manager_team.dart';
import 'manager_waste.dart';
import 'school_page.dart' show noDesk;
import 'services.dart';

HubDesk? hubDesk(Services s) => s.sync.desk == null ? null : HubDesk(s.sync.desk!);

/// The first page of a hub manager: the trip of the day, and four doors.
class ManagerPage extends StatelessWidget {
  const ManagerPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), who = s.api.person, today = isoDay(s.now());
        Widget door(String key, IconData icon, Color back, Color ink, String title, String sub, Widget page) => Expanded(
            child: Material(
                color: Look.tile,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(26),
                child: InkWell(
                    key: Key(key),
                    onTap: () => unawaited(open<void>(c, page)),
                    child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                          Dot(icon: icon, back: back, ink: ink),
                          Text(title, style: const TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w700)),
                          Text(sub, style: const TextStyle(fontSize: 15, color: Look.quiet)),
                        ])))));
        Widget row(List<Widget> two) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: two));
        return HomeFrame(
            name: who?.name ?? '',
            foot: who?.hub == null
                ? null
                : Container(alignment: Alignment.centerLeft, padding: const EdgeInsets.fromLTRB(20, 14, 20, 14), child: Text(who!.hub!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            children: [
              const DeskState(),
              if (desk == null) ...noDesk(s)
              else ...[
                for (final x in desk.trips)
                  PinkCard(
                      key: Key('trip-${x.id}'), titleSize: 24,
                      chips: [(x.day == today ? t('todaysTrip') : '${t('late')}, ${dayText(x.day)}', x.day != today)],
                      title: t('doneOfSchools', x.done, x.stops.length),
                      lines: [[x.vehicle ?? t('noVehicle'), ?x.driver].join(', ')],
                      trailing: Ring(x.done, x.stops.length, t('doneOfSchools', x.done, x.stops.length), size: 74, color: Look.yellow, back: const Color(0x55ffffff), ink: Colors.white),
                      onTap: () => unawaited(open<void>(c, HubTripPage(x.id)))),
                if (desk.trips.every((x) => x.day != today))
                  Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(color: Look.tile, borderRadius: BorderRadius.circular(32)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                        Text(t('noTripToday'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                        if (desk.nextTrip != null) Text(t('nextTrip', dayText(desk.nextTrip!)), style: const TextStyle(fontSize: 17)),
                      ])),
                if (desk.attend != null)
                  PickTile(
                      key: const Key('attend'), lead: const Dot(icon: Icons.how_to_reg_outlined, back: Look.green), title: t('tToday'),
                      sub: [t('tCame', desk.attend!.count('here'), desk.attend!.people.length), if (desk.leaveWaiting.isNotEmpty) '${t('tLeaves')}: ${desk.leaveWaiting.length}'].join(', '),
                      onTap: () => unawaited(open<void>(c, const TeamDayPage()))),
                row([
                  door('stock', Icons.inventory_2_outlined, Look.yellow, Look.ink, t('stock'), desk.stock == null ? '' : t('pads', num3(desk.stock!['atHub'] as int)), const StockPage()),
                  door('waste', Icons.delete_outline, Look.green, Colors.white, t('wasteWork'), desk.toGive.isEmpty ? t('nothingToGive') : t('toGiveOut', desk.toGive.length), const HubWastePage()),
                ]),
                row([
                  door('team', Icons.people_outline, Look.pink, Colors.white, t('team'), t('people', desk.team.where((m) => m.active).length), const TeamPage()),
                  door('problems', Icons.warning_amber_rounded, Look.pinkInk, Colors.white, t('problems'), desk.openProblems == 0 ? t('noneOpen') : t('openCount', desk.openProblems), const HubProblemsPage()),
                ]),
              ],
              if (testServer) Text(t('testApp'), textAlign: TextAlign.center, style: const TextStyle(color: Look.quiet, fontSize: 14)),
            ]);
      });
}

/// One trip: every school of it, what is on the vehicle, and how to reach the people on it.
class HubTripPage extends StatelessWidget {
  const HubTripPage(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), x = desk?.trip(id);
        Widget call(String key, String role, int? who) {
          final phone = desk?.member(who)?.mobile;
          return Expanded(
              child: OutlinedButton.icon(
                  key: Key(key), onPressed: phone == null ? null : () => openLink(c, s, Uri(scheme: 'tel', path: phone)), icon: const Icon(Icons.call), label: Text(t(role))));
        }

        if (x == null) return WorkPage(title: t('trip'), children: [Note(t('tripGone'), Tone.plain)]);
        return WorkPage(title: '${t('trip')}, ${dayText(x.day)}', bottom: [
          Row(spacing: 12, children: [call('call-driver', 'driver', x.driverId), call('call-maitrin', 'maitrin', x.staffId)]),
        ], children: [
          const DeskState(),
          Text([x.vehicle ?? t('noVehicle'), if (x.driver != null) '${x.driver} (${t('driver')})', if (x.staff != null) '${x.staff} (${t('maitrin')})'].join('\n'),
              style: const TextStyle(fontSize: 17, height: 1.4)),
          x.loaded ? Note(t('onVehicle', num3(x.onVehicle)), Tone.good, icon: Icons.local_shipping_outlined) : Note(t('loadOnWeb'), Tone.watch, icon: Icons.inventory_2_outlined),
          for (final (i, stop) in x.stops.indexed) _stop(t, i + 1, stop),
        ]);
      });

  static Widget _stop(Texts t, int no, HubStop x) {
    final short = x.missing > 0, bad = short || x.notServed != null;
    final state = x.notServed != null
        ? t.reason(x.notServed!)
        : x.waiting
            ? x.arrive
            : switch (x.status) {
                'WAITING' => t('notConfirmedYet'),
                'CLOSED' => t('closedByHub'),
                _ => short ? t('missingShort', num3(x.missing)) : t('confirmedShort'),
              };
    return PickTile(
        lead: x.waiting
            ? Dot(text: '$no', back: Look.pinkSoft, ink: Look.pinkInk)
            : Dot(icon: bad ? Icons.priority_high : Icons.check, back: bad ? const Color(0xffd9a400) : Look.green),
        title: x.name, sub: [t('pads', num3(x.pads)), ?state].join(', '));
  }
}

/// What the hub has, and whether it is enough for the month.
class StockPage extends StatelessWidget {
  const StockPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, desk = hubDesk(s), x = desk?.stock;
        if (desk == null || x == null) return WorkPage(title: t('stock'), children: [Note(t('noHub'), Tone.plain)]);
        int n(String key) => x[key] as int;
        String pads(String key) => t('pads', num3(n(key)));
        return WorkPage(title: t('stock'), children: [
          const DeskState(),
          Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Look.yellow, borderRadius: BorderRadius.circular(32)),
              child: Row(children: [
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('atHub'), style: const TextStyle(fontSize: 16)),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(num3(n('atHub')), style: const TextStyle(fontSize: 46, height: 1.2, fontWeight: FontWeight.w700))),
                  Text(t('padsAndPackets', num3(n('atHub') ~/ desk.perPacket)), style: const TextStyle(fontSize: 16)),
                ])),
                CircleAvatar(radius: 48, backgroundColor: Colors.white, child: ExcludeSemantics(child: Image.asset('assets/pack.png', width: 66))),
              ])),
          Column(children: [
            Fact(t('onTheWayStock'), pads('inTransit')),
            Fact(t('givenThisMonth'), pads('deliveredMonth')),
            Fact(t('neededThisMonth'), pads('needPads')),
          ]),
          if (n('shortPads') > 0) Note(t('short', num3(n('shortPads'))), Tone.bad, icon: Icons.warning_amber_rounded),
          if (n('expiredPads') > 0) Note(t('expiredPads', num3(n('expiredPads'))), Tone.bad, icon: Icons.warning_amber_rounded),
          for (final b in desk.batches)
            PickTile(
                lead: Dot(icon: Icons.inventory_2_outlined, back: b['expired'] == true ? Look.pinkInk : b['expiring'] == true ? const Color(0xffd9a400) : Look.green),
                title: t('batchNo', b['batchNo']), sub: t('useBy', num3(b['pads'] as int), dayText(b['expiresOn'] as String))),
        ]);
      });
}
