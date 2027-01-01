import 'dart:async';

import 'package:flutter/material.dart';

import '../api/models.dart';
import '../api/waste.dart' show kgText;
import '../data/local_db.dart';
import '../data/sync.dart' show Sync;
import 'attend_home.dart';
import 'attend_page.dart';
import 'bin_page.dart';
import 'counts.dart';
import 'deliver_page.dart';
import 'entries_page.dart';
import 'field_stock.dart';
import 'frame.dart';
import 'history_page.dart';
import 'lists.dart';
import 'look.dart';
import 'map_page.dart';
import 'me_page.dart';
import 'scan_page.dart';
import 'services.dart';
import 'stop_page.dart';
import 'tabs.dart';
import 'trip_page.dart';
import 'work.dart';

/// What stands above the work on every page: no network, entries that wait, entries the server refused.
class SendingState extends StatelessWidget {
  const SendingState({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final sync = s.sync, t = s.t;
        void open() => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const EntriesPage()));
        final notes = [
          if (sync.refused > 0) Note(t('refused', sync.refused), Tone.bad, icon: Icons.error_outline, action: t('entries'), onAction: open),
          if (sync.offline) Note(t('offline'), Tone.watch, icon: Icons.cloud_off_outlined),
          if (sync.unsent > 0) Note(t('unsent', sync.unsent), Tone.watch, icon: Icons.schedule_send_outlined, action: t('entries'), onAction: open),
        ];
        return notes.isEmpty ? const SizedBox.shrink() : Column(spacing: 8, children: notes);
      });
}

/// The tabs of drivers, Maitrins and cleaners.
class FieldTabs extends StatefulWidget {
  const FieldTabs({super.key});

  @override
  State<FieldTabs> createState() => _FieldTabsState();
}

class _FieldTabsState extends State<FieldTabs> {
  bool _looked = false;

  /// A cleaner went on to the work without marking attendance. Drivers and Maitrins cannot, see [Sync.mustCome].
  bool _first = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_looked) return;
    _looked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _goOnWithPhoto(Services.of(context)));
  }

  /// Android ended the app while the camera was open: the picture goes to the delivery it was taken for.
  Future<void> _goOnWithPhoto(Services s) async {
    final who = s.api.person?.mobile;
    if (who == null) return;
    final draft = await s.db.draftTaking(who);
    if (draft == null) return _goOnWithBin(s, who);
    final photo = await s.camera.lost();
    await s.db.saveDraft(who, Draft(stopId: draft.stopId, given: draft.given, fix: draft.taking == 'photo' ? null : draft.fix,
        photos: {...draft.photos, draft.taking!: ?photo}));
    final trip = s.sync.trips?.all.where((t) => t.stop(draft.stopId) != null).firstOrNull;
    if (trip == null || !mounted || !s.sync.view(trip.stop(draft.stopId)!).open) return;
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeliverPage(tripId: trip.id, stopId: draft.stopId, at: draft.taking))));
  }

  Future<void> _goOnWithBin(Services s, String who) async {
    final d = await s.db.binDraftTaking(who);
    if (d == null) return;
    final photo = await s.camera.lost();
    await s.db.saveBinDraft(who, BinDraft(requestId: d.requestId, binId: d.binId, label: d.label, empty: d.empty, bags: d.bags, kg: d.kg, photo: photo ?? d.photo));
    final job = s.sync.waste?.job(d.requestId);
    if (job == null || !mounted || !job.waiting || s.sync.bins(job).any((b) => b.bin.id == d.binId && b.done)) return;
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BinPage(jobId: d.requestId, binId: d.binId, label: d.label, atPhoto: true))));
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t;
        return TabShell([
          TabPage(firstTab, Icons.home, t('today'), (_) => HomePage(first: _first, onGoOn: () => setState(() => _first = false))),
          if (s.sync.hasTrips) TabPage('schools', Icons.school, t('schoolsTab'), (show) => SchoolsPage(show: show))
          else TabPage('bins', Icons.delete_outline, t('binsTab'), (show) => BinsPage(show: show)),
          TabPage('map', Icons.map_outlined, t('map'), (_) => const MapTab()),
          if (s.sync.workDay() != null) TabPage('attend', Icons.event_available, t('tAttend'), (_) => const MyMonthPage()),
          TabPage('me', Icons.person, t('me'), (_) => const MePage()),
        ]);
      });
}

/// The first page: the counts of the day, and the next thing to do.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.first, required this.onGoOn});

  /// Whether attendance is asked for before the work is shown.
  final bool first;
  final VoidCallback onGoOn;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, sync = s.sync, today = isoDay(s.now()), work = todo(sync, today), now = work.firstOrNull;
        final next = !sync.hasTrips ? null : sync.trips?.all.where((x) => x.day.compareTo(today) > 0).firstOrNull;
        final empty = (!sync.hasTrips || sync.trips == null) && (!sync.hasWaste || sync.waste == null);
        final any = daySchools(sync, today).isNotEmpty || (sync.waste?.jobs ?? const []).isNotEmpty;
        final day = sync.workDay(), came = day != null && (day.start != null || day.end != null), ask = day != null && !came && !day.absent, must = sync.mustCome;
        final aside = now != null && (must || ask && first && (now.trip == null || !sync.departed(now.trip!)));
        return WorkPage(over: hello(s), title: s.api.person?.name ?? '', children: [
          const SendingState(),
          if (ask) AttendAsk(day, small: now != null && !aside),
          if (ask && must && now != null) Note(t('comeFirst'), Tone.watch, icon: Icons.info_outline),
          if (day != null && day.absent) Note(t('aAbsent'), Tone.bad, icon: Icons.event_busy_outlined),
          if (!empty) Counts(_counts(c, s, today)),
          if (came && now == null && day.end == null) EndButton(day, big: true),
          if (aside) _later(s, now, must ? null : onGoOn)
          else if (now != null) ..._next(c, s, now, today)
          else if (ask && any) const SizedBox.shrink()
          else if (empty && sync.busy) const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()))
          else if (empty) ...[
            Note(t(sync.hasTrips ? 'noTripsYet' : 'noWasteYet'), Tone.watch, icon: Icons.wifi),
            _update(s),
          ] else if (any) WideCount(
              key: const Key('day-done'), color: Look.green, icon: Icons.check_circle_outline, title: t('dayDone'),
              line: [t('seeDone'), if (next != null) t('nextTrip', dayText(next.day))].join('\n'),
              onTap: () => sync.hasTrips ? unawaited(open<void>(c, const HistoryPage())) : s.go('bins', 'done'))
          else NextCard(picture: sync.hasTrips ? 'assets/pack.png' : 'assets/bin_done.png', title: t(sync.hasTrips ? 'noTrips' : 'noWork'), lines: [if (next != null) t('nextTrip', dayText(next.day))]),
          if (came && now != null && day.end == null) EndButton(day, big: false),
          if (sync.forgotten != null) Note(t('aForgot', dayText(sync.forgotten!)), Tone.watch, icon: Icons.history_toggle_off),
          if (sync.hasTrips) ...hubLinks(c, s).take(s.api.person?.role == 'MAITRIN' ? 2 : 1),
          ...testNote(s),
        ]);
      });

  static List<Widget> _counts(BuildContext c, Services s, String today) {
    final t = s.t, bins = countBins(s.sync);
    if (!s.sync.hasTrips) {
      return [
        Count(key: const Key('count-done'), color: Look.green, icon: Icons.check_circle_outline, number: '${bins.done}', label: t('cBinsDone'), onTap: () => s.go('bins', 'done')),
        Count(key: const Key('count-left'), color: Look.orange, icon: Icons.delete_outline, number: '${bins.left}', label: t('cBinsLeft'), onTap: () => s.go('bins', 'left')),
        Count(key: const Key('count-bags'), color: Look.blue, icon: Icons.shopping_bag_outlined, number: '${bins.bags}', label: t('cBags'), onTap: () => s.go('bins', 'done')),
        Count(key: const Key('count-kg'), color: Look.purple, icon: Icons.scale_outlined, number: kgText(bins.grams), label: t('cKg'), onTap: () => s.go('bins', 'done')),
      ];
    }
    final x = countSchools(s.sync, today);
    return [
      Count(key: const Key('count-done'), color: Look.green, icon: Icons.check_circle_outline, number: '${x.done}', label: t('cSchoolsDone'), onTap: () => s.go('schools', 'done')),
      Count(key: const Key('count-left'), color: Look.orange, icon: Icons.school, number: '${x.left}', label: t('cSchoolsLeft'), onTap: () => s.go('schools', 'left')),
      Count(key: const Key('count-pads'), color: Look.blue, icon: Icons.inventory_2_outlined, number: num3(x.pads), label: t('cPadsLeft'), onTap: () => s.go('schools', 'left')),
      // a driver without waste work need not read about it
      if ((s.sync.waste?.jobs ?? const []).isNotEmpty && s.sync.hasWaste)
        Count(key: const Key('count-bins'), color: Look.purple, icon: Icons.delete_outline, number: '${bins.left}', label: t('cBinsTake'), onTap: () => unawaited(open<void>(c, const BinsPage(show: 'left')))),
    ];
  }

  static Widget _update(Services s) => FilledButton.icon(
      key: const Key('update'), onPressed: s.sync.busy ? null : s.sync.run, icon: const Icon(Icons.refresh), label: Text(s.t('update')));

  /// The next work in one card, while the first question is whether the person has come.
  Widget _later(Services s, Work w, VoidCallback? onTap) {
    final t = s.t, trip = w.trip, n = trip?.stops.where((x) => x.status != StopStatus.skipped).length ?? 0, bins = w.job == null ? 0 : s.sync.bins(w.job!).length;
    return NextCard(
        key: const Key('work'), onTap: onTap, picture: trip == null ? 'assets/bin_todo.png' : 'assets/pack.png',
        over: t(trip == null ? 'nextWork' : 'todaysTrip'),
        title: trip == null ? w.job!.school : '${n == 1 ? t('oneSchool') : t('schools', n)}, ${t('pads', num3(trip.totalPads))}',
        lines: [trip == null ? binsText(t, bins) : [trip.vehicle ?? t('noVehicle'), ?trip.driver].join(', ')]);
  }

  /// The next thing to do, and the one button for it.
  static List<Widget> _next(BuildContext c, Services s, Work w, String today) {
    final t = s.t, trip = w.trip, stop = w.stop, job = w.job, order = w.day.compareTo(today);
    final bins = job == null ? 0 : s.sync.bins(job).where((b) => !b.done).length, schools = trip?.stops.where((x) => x.status != StopStatus.skipped).length ?? 0;
    final (over, title, lines) = job != null
        ? (t('nextWork'), job.school, [job.address, binsText(t, bins)])
        : stop != null
            ? (stop.expectedAt == null ? t('nextSchool') : t('nextBy', stop.expectedAt), stop.name, [stop.address, '${t('pads', num3(stop.pads))}, ${t('packets', num3(stop.packets))}', cartonsText(t, stop.cartons)])
            : (t('trip'), t('pads', num3(trip!.totalPads)), [schools == 1 ? t('oneSchool') : t('schools', schools), cartonsText(t, trip.cartons), trip.vehicle ?? t('noVehicle'), trip.hubName]);
    void go(Widget page) => unawaited(open<void>(c, page));
    final contact = contactButtons(c, s, job?.contactPhone ?? stop?.contactPhone, job?.lat ?? stop?.lat, job?.lng ?? stop?.lng, short: true).reversed.toList();
    return [
      NextCard(
          picture: job != null ? 'assets/bin_todo.png' : 'assets/pack.png', over: over, title: title, lines: lines.nonNulls.toList(),
          tags: [if (order != 0) Tag(order < 0 ? '${t('late')}, ${dayText(w.day)}' : dayText(w.day), order < 0 ? Tone.bad : Tone.plain)],
          children: [
            if (trip != null && stop == null && !trip.loaded) ...[
              Note(t('notLoaded'), Tone.watch, icon: Icons.inventory_2_outlined),
              FilledButton.icon(
                  key: const Key('to-load'), icon: const Icon(Icons.inventory_2_outlined), label: Text(t('toLoad')),
                  onPressed: () => unawaited(open<void>(c, const FieldStockPage()))),
              _update(s),
              UnableButton(trip),
            ] else if (trip != null && stop == null) ...[
              FilledButton.icon(key: const Key('start'), onPressed: () => startTrip(s, trip), icon: const Icon(Icons.play_arrow, size: 28), label: Text(t('startTrip'))),
              UnableButton(trip),
            ] else if (stop != null)
              FilledButton.icon(key: const Key('go'), icon: const Icon(Icons.play_arrow, size: 28), label: Text(t('startWork')), onPressed: () => go(DeliverPage(tripId: trip!.id, stopId: stop.id)))
            else
              FilledButton.icon(key: const Key('go'), icon: const Icon(Icons.qr_code_scanner, size: 28), label: Text(t('scanBin')), onPressed: () => go(ScanPage(job!.id))),
            if (contact.length > 1 && MediaQuery.textScalerOf(c).scale(1) < 1.25) Row(spacing: 10, children: [for (final x in contact) Expanded(child: x)]) else ...contact,
          ]),
    ];
  }
}
