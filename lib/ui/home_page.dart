import 'dart:async';

import 'package:flutter/material.dart';

import '../api/models.dart';
import '../api/waste.dart';
import '../config.dart';
import '../data/local_db.dart';
import 'bin_page.dart';
import 'collect_page.dart';
import 'deliver_page.dart';
import 'entries_page.dart';
import 'language.dart';
import 'look.dart';
import 'services.dart';
import 'trip_page.dart';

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
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeliverPage(tripId: trip.id, stopId: draft.stopId))));
  }

  Future<void> _goOnWithBin(Services s, String who) async {
    final d = await s.db.binDraftTaking(who);
    if (d == null) return;
    final photo = await s.camera.lost();
    await s.db.saveBinDraft(who, BinDraft(requestId: d.requestId, binId: d.binId, label: d.label, empty: d.empty, bags: d.bags, kg: d.kg, photo: photo ?? d.photo));
    final job = s.sync.waste?.job(d.requestId);
    if (job == null || !mounted || !job.waiting || s.sync.bins(job).any((b) => b.bin.id == d.binId && b.done)) return;
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BinPage(jobId: d.requestId, binId: d.binId, label: d.label))));
  }

  Future<void> _signOut(Services s) async {
    if (s.sync.entries.isNotEmpty) return say(context, s.t('signOutWait'));
    final leaving = s.api.signOut();
    await leaving;
    s.sync.clear();
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, sync = s.sync, who = s.api.person, all = sync.trips?.all, jobs = sync.waste?.jobs;
        return Scaffold(
            appBar: AppBar(
                title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(who?.name ?? '', overflow: TextOverflow.ellipsis),
                  Text('${t(switch (who?.role) { 'DRIVER' => 'driver', 'CLEANER' => 'cleaner', _ => 'maitrin' })}${who?.hub == null ? '' : ', ${who!.hub}'}',
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                ]),
                actions: [
                  PopupMenuButton<VoidCallback>(key: const Key('menu'), onSelected: (f) => f(), itemBuilder: (_) => [
                        PopupMenuItem(value: () => showDialog<void>(context: c, builder: (_) => AlertDialog(title: Text(t('language')), content: const LanguageChoice())),
                            child: Text(t('language'))),
                        PopupMenuItem(value: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const EntriesPage())), child: Text(t('entries'))),
                        PopupMenuItem(value: () => _signOut(s), child: Text(t('signOut'))),
                      ]),
                ]),
            body: RefreshIndicator(
                onRefresh: sync.run,
                child: Sheet(children: [
                  if (testServer) Note(t('testApp'), Tone.watch),
                  const SendingState(),
                  if (sync.hasTrips) ...[
                    Text(t('myTrips'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    if (all == null && sync.busy) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
                    if (all == null && !sync.busy) Note(t('noTripsYet'), Tone.watch, icon: Icons.wifi),
                    if (all != null && !all.any((x) => x.day.compareTo(isoDay(s.now())) <= 0)) Note(t('noTrips'), Tone.good),
                    for (final trip in all ?? const <Trip>[]) _TripCard(trip),
                  ],
                  // a driver without waste work need not read about it
                  if (sync.hasWaste && (!sync.hasTrips || (jobs ?? const []).isNotEmpty)) ...[
                    Text(t('myWaste'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    if (jobs == null && sync.busy) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
                    if (jobs == null && !sync.busy) Note(t('noWasteYet'), Tone.watch, icon: Icons.wifi),
                    if (jobs != null && jobs.every(sync.finished)) Note(t('noWork'), Tone.good),
                    for (final j in jobs ?? const <WasteJob>[]) _WasteCard(j),
                  ],
                  UpdateRow(s),
                ])));
      });
}

/// When the trips were last loaded, and the button to do it now.
class UpdateRow extends StatelessWidget {
  const UpdateRow(this.s, {super.key});
  final Services s;

  @override
  Widget build(BuildContext context) => Wrap(
          alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        Text(s.sync.fetchedAt == null ? '' : s.t('updated', whenText(s.sync.fetchedAt!)), style: const TextStyle(color: Look.quiet, fontSize: 15)),
        TextButton.icon(
            key: const Key('update'), onPressed: s.sync.busy ? null : s.sync.run, icon: const Icon(Icons.refresh), label: Text(s.t('update'))),
      ]);
}

class _TripCard extends StatelessWidget {
  const _TripCard(this.trip);
  final Trip trip;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, today = isoDay(s.now()), order = trip.day.compareTo(today);
        final due = trip.stops.where((x) => x.status != StopStatus.skipped).toList();
        final done = due.where((x) => s.sync.view(x).status != StopStatus.waiting).length;
        return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                key: Key('trip-${trip.id}'),
                onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => TripPage(trip.id))),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(dayText(trip.day), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                          order == 0 ? Tag(t('today'), Tone.good) : order < 0 ? Tag(t('late'), Tone.bad) : Tag(t('next'), Tone.plain),
                        ]),
                        Text('${trip.vehicle ?? t('noVehicle')}, ${t('pads', trip.totalPads)}', style: const TextStyle(fontSize: 16)),
                        Text(t('schoolsDone', done, due.length), style: const TextStyle(fontSize: 16, color: Look.quiet)),
                      ])),
                      const Icon(Icons.chevron_right, color: Look.pink),
                    ]))));
      });
}

class _WasteCard extends StatelessWidget {
  const _WasteCard(this.job);
  final WasteJob job;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, bins = s.sync.bins(job), order = job.dueOn.compareTo(isoDay(s.now()));
        return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                key: Key('job-${job.id}'),
                onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => CollectPage(job.id))),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(dayText(job.dueOn), style: const TextStyle(fontSize: 16)),
                          if (s.sync.finished(job)) Tag(t('finishedTag'), Tone.good)
                          else order == 0 ? Tag(t('today'), Tone.good) : order < 0 ? Tag(t('late'), Tone.bad) : Tag(t('next'), Tone.plain),
                        ]),
                        Text(job.school, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                        if (job.address != null) Text(job.address!, style: const TextStyle(fontSize: 16)),
                        Text(t('binsDone', bins.where((b) => b.done).length, bins.length), style: const TextStyle(fontSize: 16, color: Look.quiet)),
                      ])),
                      const Icon(Icons.chevron_right, color: Look.pink),
                    ]))));
      });
}
