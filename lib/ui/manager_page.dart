import 'dart:async';

import 'package:flutter/material.dart';

import '../api/desk.dart';
import '../i18n/texts.dart';
import 'counts.dart';
import 'frame.dart';
import 'look.dart';
import 'manager_attend.dart';
import 'manager_team.dart';
import 'manager_waste.dart';
import 'me_page.dart';
import 'school_page.dart' show noDesk;
import 'services.dart';
import 'tabs.dart';

HubDesk? hubDesk(Services s) => s.sync.desk == null ? null : HubDesk(s.sync.desk!);

/// The tabs of a hub manager.
class ManagerTabs extends StatelessWidget {
  const ManagerTabs({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t;
        return TabShell([
          TabPage(firstTab, Icons.home, t('today'), (_) => const ManagerPage()),
          TabPage('waste', Icons.delete_outline, t('wasteTab'), (_) => const HubWastePage()),
          TabPage('team', Icons.groups, t('team'), (_) => const TeamPage()),
          TabPage('stock', Icons.inventory_2, t('stock'), (_) => const StockPage()),
          TabPage('me', Icons.menu, t('moreTab'), (_) => const MePage()),
        ]);
      });
}

/// The first page of a hub manager: how the day stands, in numbers.
class ManagerPage extends StatelessWidget {
  const ManagerPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final desk = hubDesk(s), today = isoDay(s.now());
        void go(Widget page) => unawaited(open<void>(c, page));
        return WorkPage(over: hello(s), title: s.api.person?.name ?? '', children: [
          const DeskState(),
          if (desk == null) ...noDesk(s) else ..._day(s, desk, today, go),
          ...testNote(s),
        ]);
      });

  static List<Widget> _day(Services s, HubDesk desk, String today, void Function(Widget) go) {
    final t = s.t, trips = [for (final x in desk.trips) if (x.day == today) x], late = [for (final x in desk.trips) if (x.day != today) x], stock = desk.stock;
    final team = desk.attend, active = desk.team.where((m) => m.active).length, open = desk.openProblems, first = desk.problems.firstOrNull;
    return [
      Counts([
        Count(
            key: const Key('count-trip'), color: Look.green, icon: Icons.local_shipping, label: t(trips.isEmpty ? 'noTripToday' : 'cToday'),
            number: '${trips.fold(0, (n, x) => n + x.done)}/${trips.fold(0, (n, x) => n + x.stops.length)}',
            onTap: trips.isEmpty ? null : () => go(trips.length == 1 ? HubTripPage(trips.single.id) : const HubTripsPage())),
        Count(key: const Key('count-waste'), color: Look.orange, icon: Icons.delete_outline, number: '${desk.toGive.length}', label: t('cWaste'), onTap: () => s.go('waste')),
        Count(
            key: const Key('count-stock'), color: Look.blue, icon: Icons.inventory_2_outlined, number: stock == null ? '-' : num3(stock['atHub'] as int), label: t('cStock'),
            onTap: () => s.go('stock')),
        Count(
            key: const Key('count-team'), color: Look.purple, icon: Icons.groups, number: team == null ? '$active' : '${team.count('here')}/${team.people.length}',
            label: t(team == null ? 'team' : 'cTeam'), onTap: team == null ? () => s.go('team') : () => go(const TeamDayPage())),
      ]),
      WideCount(
          key: const Key('problems'), color: open == 0 ? Look.green : Look.red, icon: open == 0 ? Icons.check_circle_outline : Icons.warning_rounded,
          title: open == 0 ? t('noneOpen') : open == 1 ? t('cProblem1') : t('cProblemsN', open),
          line: first == null ? null : [?first.school, t.problem(first.details)].join(', '), onTap: () => go(const HubProblemsPage())),
      if (trips.isEmpty && desk.nextTrip != null) Note(t('nextTrip', dayText(desk.nextTrip!)), Tone.plain, icon: Icons.event_outlined),
      for (final x in late) HubTripTile(x, today),
      if (desk.leaveWaiting.isNotEmpty)
        PickTile(
            key: const Key('home-leaves'), lead: const Dot(icon: Icons.event_outlined, back: Look.soft, ink: Look.main), title: t('tLeaves'), sub: t('tNew', desk.leaveWaiting.length),
            onTap: () => go(const TeamLeavePage())),
      if (desk.toGive.isNotEmpty) FilledButton.icon(key: const Key('give'), onPressed: () => s.go('waste'), icon: const Icon(Icons.delete_outline, size: 26), label: Text(t('giveWaste'))),
    ];
  }
}

/// A trip in a list.
class HubTripTile extends StatelessWidget {
  HubTripTile(this.trip, this.today) : super(key: Key('trip-${trip.id}'));
  final HubTrip trip;
  final String today;

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).t, x = trip, late = x.day != today;
    return PickTile(
        lead: Dot(icon: Icons.local_shipping, back: late ? Look.orange : x.done == x.stops.length ? Look.green : Look.main),
        title: late ? '${t('late')}, ${dayText(x.day)}' : t('todaysTrip'),
        sub: [t('doneOfSchools', x.done, x.stops.length), x.vehicle ?? t('noVehicle'), ?x.driver].join(', '),
        onTap: () => unawaited(open<void>(context, HubTripPage(x.id))));
  }
}

/// The trips that are out or go today, when there is more than one.
class HubTripsPage extends StatelessWidget {
  const HubTripsPage({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) => WorkPage(title: s.t('today'), children: [
        const DeskState(),
        for (final x in hubDesk(s)?.trips ?? const <HubTrip>[]) HubTripTile(x, isoDay(s.now())),
      ]));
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
            ? Dot(text: '$no', back: Look.soft, ink: Look.main)
            : Dot(icon: bad ? Icons.priority_high : Icons.check, back: bad ? Look.orange : Look.green),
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
              decoration: Look.box(Look.blue),
              child: Row(children: [
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('atHub'), style: const TextStyle(fontSize: 16, color: Colors.white)),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(num3(n('atHub')), style: const TextStyle(fontSize: 46, height: 1.2, color: Colors.white, fontWeight: FontWeight.w700))),
                  Text(t('padsAndPackets', num3(n('atHub') ~/ desk.perPacket)), style: const TextStyle(fontSize: 16, color: Colors.white)),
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
                lead: Dot(icon: Icons.inventory_2_outlined, back: b['expired'] == true ? Look.red : b['expiring'] == true ? Look.orange : Look.green),
                title: t('batchNo', b['batchNo']), sub: t('useBy', num3(b['pads'] as int), dayText(b['expiresOn'] as String))),
        ]);
      });
}
