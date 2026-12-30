import 'dart:async';

import 'package:flutter/material.dart';

import '../api/models.dart';
import '../config.dart';
import '../data/local_db.dart';
import 'all_page.dart';
import 'attend_home.dart';
import 'bin_page.dart';
import 'deliver_page.dart';
import 'entries_page.dart';
import 'frame.dart';
import 'look.dart';
import 'map_page.dart';
import 'scan_page.dart';
import 'services.dart';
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

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _looked = false;

  /// The person went on to the work without marking attendance: that is never in the way.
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
    await s.db.saveDraft(who, Draft(stopId: draft.stopId, given: draft.given, left: draft.left,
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

  void _open(Widget page) => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)));

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, sync = s.sync, who = s.api.person, today = isoDay(s.now()), work = todo(sync, today);
        final (done, all) = progress(sync, today);
        final now = work.firstOrNull, after = work.skip(1).where((w) => w.school != null).firstOrNull;
        final next = !sync.hasTrips ? null : sync.trips?.all.where((x) => x.day.compareTo(today) > 0).firstOrNull;
        final empty = (!sync.hasTrips || sync.trips == null) && (!sync.hasWaste || sync.waste == null);
        final day = sync.workDay(), came = day != null && (day.start != null || day.end != null), ask = day != null && !came && !day.absent;
        final aside = ask && _first && now != null && (now.trip == null || !sync.departed(now.trip!));
        return HomeFrame(
            name: who?.name ?? '',
            entries: true,
            trailing: all > 0 ? Ring(done, all, t('workDone', done, all)) : null,
            foot: Column(mainAxisSize: MainAxisSize.min, children: [
              if (day != null) const MyMonthRow(),
              InkWell(
                key: const Key('all'),
                onTap: () => _open(const AllPage()),
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                    child: Row(spacing: 8, children: [
                      Expanded(
                          child: Text(after == null ? '' : t('afterThis', after.school),
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                      Text(t('all'), style: const TextStyle(fontSize: 16, color: Look.quiet)),
                      const Icon(Icons.chevron_right, color: Look.quiet),
                    ]))),
            ]),
            children: [
              const SendingState(),
              if (ask) AttendAsk(day, small: now != null && !aside),
              if (day != null && day.absent) Note(t('aAbsent'), Tone.bad, icon: Icons.event_busy_outlined),
              if (came) AttendStrip(day),
              if (came && now == null) EndButton(day, big: true),
              if (aside) _later(s, now)
              else if (now != null) ..._next(c, s, now, today)
              else if (ask && all > 0) const SizedBox.shrink()
              else if (empty && sync.busy) const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()))
              else if (empty) ...[
                Note(t(sync.hasTrips ? 'noTripsYet' : 'noWasteYet'), Tone.watch, icon: Icons.wifi),
                _update(s),
              ] else _Free(all > 0 ? t('dayDone') : t(sync.hasTrips ? 'noTrips' : 'noWork'), next == null ? null : t('nextTrip', dayText(next.day))),
              if (came && now != null) EndButton(day, big: false),
              if (sync.forgotten != null) Note(t('aForgot', dayText(sync.forgotten!)), Tone.watch, icon: Icons.history_toggle_off),
              if (testServer) Text(t('testApp'), textAlign: TextAlign.center, style: const TextStyle(color: Look.quiet, fontSize: 14)),
            ]);
      });

  Widget _update(Services s) => FilledButton.icon(
      key: const Key('update'), onPressed: s.sync.busy ? null : s.sync.run, icon: const Icon(Icons.refresh), label: Text(s.t('update')));

  /// The next work in one card, while the first question is whether the person has come.
  Widget _later(Services s, Work w) {
    final t = s.t, trip = w.trip, n = trip?.stops.where((x) => x.status != StopStatus.skipped).length ?? 0, bins = w.job == null ? 0 : s.sync.bins(w.job!).length;
    return PinkCard(
        key: const Key('work'), titleSize: 22, onTap: () => setState(() => _first = false),
        chips: [(t(trip == null ? 'nextWork' : 'todaysTrip'), false)],
        title: trip == null ? w.job!.school : '${n == 1 ? t('oneSchool') : t('schools', n)}, ${t('pads', num3(trip.totalPads))}',
        lines: [trip == null ? binsText(t, bins) : [trip.vehicle ?? t('noVehicle'), ?trip.driver].join(', ')]);
  }

  /// The next thing to do, and the one button for it.
  List<Widget> _next(BuildContext c, Services s, Work w, String today) {
    final t = s.t, trip = w.trip, stop = w.stop, job = w.job, order = w.day.compareTo(today);
    final bins = job == null ? 0 : s.sync.bins(job).length, schools = trip?.stops.where((x) => x.status != StopStatus.skipped).length ?? 0;
    final (title, lines) = job != null
        ? (job.school, [job.address, bins == 1 ? t('binLine') : t('binsLine', bins)])
        : stop != null
            ? (stop.name, [stop.address, '${t('pads', stop.pads)}, ${t('packets', stop.packets)}', if (stop.expectedAt != null) t('expected', stop.expectedAt)])
            : (t('pads', trip!.totalPads), [schools == 1 ? t('oneSchool') : t('schools', schools), trip.vehicle ?? t('noVehicle'), trip.hubName]);
    final contact = contactButtons(c, s, job?.contactPhone ?? stop?.contactPhone, job?.lat ?? stop?.lat, job?.lng ?? stop?.lng, short: true);
    return [
      PinkCard(
          picture: true,
          chips: [(t(w.school == null ? 'trip' : 'nextWork'), false), if (order != 0) (order < 0 ? '${t('late')}, ${dayText(w.day)}' : dayText(w.day), order < 0)],
          title: title, lines: lines.nonNulls.toList()),
      if (trip != null && stop == null && !trip.loaded) ...[
        Note(t('notLoaded'), Tone.watch, icon: Icons.inventory_2_outlined),
        _update(s),
      ] else if (trip != null && stop == null)
        FilledButton.icon(
            key: const Key('start'), onPressed: () => startTrip(s, trip), icon: const Icon(Icons.chevron_right, size: 28), label: Text(t('startTrip')))
      else
        FilledButton.icon(
            key: const Key('go'), icon: const Icon(Icons.chevron_right, size: 28), label: Text(t(stop == null ? 'startWork' : 'givePads')),
            onPressed: () => _open(stop == null ? ScanPage(job!.id) : DeliverPage(tripId: trip!.id, stopId: stop.id))),
      Row(spacing: 12, children: [for (final b in [...contact.where((b) => b.key == const Key('directions')), mapButton(c, s, trip)]) Expanded(child: b)]),
      ...contact.where((b) => b.key == const Key('call')),
      if (trip != null && trip.loaded) ...routeButton(c, s, trip),
    ];
  }
}

/// Nothing is left to do.
class _Free extends StatelessWidget {
  const _Free(this.text, this.next);
  final String text;
  final String? next;

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(color: Look.green, borderRadius: BorderRadius.circular(32)),
      child: Column(spacing: 16, children: [
        const CircleAvatar(radius: 52, backgroundColor: Colors.white, child: Icon(Icons.check, size: 72, color: Look.green)),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 24, height: 1.3, fontWeight: FontWeight.w700)),
        if (next != null) Text(next!, key: const Key('next-trip'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18)),
      ]));
}
