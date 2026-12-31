import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/attend.dart';
import '../api/models.dart';
import '../api/waste.dart';
import 'desk.dart';
import 'local_db.dart';

/// How a school stands for the person: as the server told, and what they did since that is not sent yet.
class StopView {
  StopView(this.stop, List<Entry> ofStop, [this._tripWhy])
      : unsent = ofStop.where((e) => e.state == EntryState.waiting).lastOrNull,
        refused = ofStop.where((e) => e.state == EntryState.refused).lastOrNull;
  final Stop stop;
  final Entry? unsent, refused;

  /// Why the whole trip is not done; null while it is to be done.
  final String? _tripWhy;

  /// Why it got nothing.
  String? get reason => unsent?.kind == EntryKind.notServed ? unsent!.body['reason'] as String : stop.reason ?? _tripWhy;

  StopStatus get status => switch (unsent?.kind) {
        EntryKind.deliver => StopStatus.delivered,
        EntryKind.notServed => StopStatus.notServed,
        _ => stop.status == StopStatus.waiting && _tripWhy != null ? StopStatus.notServed : stop.status,
      };

  /// Pads may still be given: also to a school that was marked as not served.
  bool get open => status == StopStatus.waiting || status == StopStatus.notServed;
}

/// A dustbin of a waste request in the same way.
class BinView {
  BinView(WasteBin told, List<Entry> ofBin)
      : unsent = ofBin.where((e) => e.state == EntryState.waiting).lastOrNull,
        refused = ofBin.where((e) => e.state == EntryState.refused).lastOrNull {
    bin = unsent == null || told.result != null ? told : told.answered(unsent!.body);
  }
  late final WasteBin bin;
  final Entry? unsent, refused;
  bool get done => bin.result != null;
}

/// The day the person is at work, or is asked about: as the server told, and what they marked since that is not sent yet.
class WorkDay {
  const WorkDay(this.day, this.told, this.start, this.end);
  final String day;
  final AttendDay? told;
  final DateTime? start, end;

  /// The manager entered that the person was not there. A press changes nothing then.
  bool get absent => start == null && told?.state == 'ABSENT';
}

/// Loads the trips and the waste requests and sends the entries. Both change what the phone knows, so only one of them runs at a time.
class Sync extends ChangeNotifier {
  Sync({required this.api, required this.db, DateTime Function()? now, this.retryAfter = const Duration(minutes: 1)})
      : _now = now ?? DateTime.now;

  final ApiClient api;
  final LocalDb db;
  final Duration retryAfter;
  final DateTime Function() _now;

  FieldTrips? trips;
  Waste? waste;

  /// The own attendance; null for who has none, and while the server does not know attendance yet.
  Mine? attend;

  /// What a school or a hub manager sees, see [loadDesk].
  Map<String, dynamic>? desk;
  DateTime? fetchedAt;
  List<Entry> entries = const [];

  /// The trips of which the hub was told that they are not done, and why. The server does not tell it back.
  Map<int, String> _told = const {};

  /// The last try did not reach the server.
  bool offline = false;

  /// The PIN is needed before anything is loaded or sent.
  bool signInNeeded = false;
  bool busy = false;

  Future<void> _queue = Future.value();
  Timer? _retry;
  bool _gone = false;

  static const _locked = 'Someone else is changing this right now. Try again.';

  String? get _mobile => api.person?.mobile;
  int get unsent => entries.where((e) => e.state == EntryState.waiting).length;
  int get refused => entries.where((e) => e.state == EntryState.refused).length;

  /// Who has trips, and who has waste requests; a driver may have both.
  bool get hasTrips => const ['MAITRIN', 'DRIVER'].contains(api.person?.role);
  bool get hasWaste => const ['CLEANER', 'DRIVER'].contains(api.person?.role);

  bool get hasAttend => const ['MAITRIN', 'DRIVER', 'CLEANER'].contains(api.person?.role) && api.person?.hub != null;

  bool get hasDesk => deskRoles.contains(api.person?.role);

  StopView view(Stop s) => StopView(s, [for (final e in entries) if (e.stopId == s.id && e.kind != EntryKind.bin) e],
      trips?.all.where((t) => !t.loaded && t.stop(s.id) != null).map(notDone).firstOrNull);

  /// Why a trip whose pads are not loaded is not done; null while it is to be done.
  String? notDone(Trip t) => t.loaded ? null
      : _told[t.id] ?? entries.where((e) => e.kind == EntryKind.notStarted && e.tripId == t.id && e.state == EntryState.waiting).firstOrNull?.body['reason'] as String?;

  /// The dustbins of a request by number, also one that only this phone knows to be emptied because it is not marked as fitted.
  List<BinView> bins(WasteJob j) {
    final own = [for (final e in entries) if (e.kind == EntryKind.bin && e.tripId == j.id) e];
    final all = [...j.bins];
    for (final e in own) {
      final at = j.place(e.stopId!);
      if (at != null && all.every((b) => b.id != e.stopId)) all.add(WasteBin({'binId': e.stopId, 'binNo': at.$1, 'washroom': at.$2}));
    }
    all.sort((a, b) => a.no.compareTo(b.no));
    return [for (final b in all) BinView(b, [for (final e in own) if (e.stopId == b.id) e])];
  }

  /// Every dustbin was answered, here or at the server.
  bool finished(WasteJob j) => !j.waiting || bins(j).every((b) => b.done);

  /// Started, or the start waits to be sent.
  bool departed(Trip t) =>
      t.departed || entries.any((e) => e.tripId == t.id && e.kind == EntryKind.start && e.state == EntryState.waiting);

  List<Entry> _marks(EntryKind k) => [for (final e in entries) if (e.kind == k && e.state == EntryState.waiting) e];

  DateTime? _start(String day) => attend?.day(day)?.start?.at ?? _marks(EntryKind.come).where((e) => dayOf(e.madeAt) == day).firstOrNull?.madeAt.toLocal();

  /// By the same rule as the server: an end in the night is of the day before when only that day was started.
  String _endDay(DateTime at) {
    final day = dayOf(at), before = dayAfter(day, -1);
    return at.toLocal().hour < nightEnds && _start(day) == null && _start(before) != null ? before : day;
  }

  DateTime? _end(String day) {
    final all = [?attend?.day(day)?.end?.at, for (final e in _marks(EntryKind.leave)) if (_endDay(e.madeAt) == day) e.madeAt.toLocal()]..sort();
    return all.lastOrNull;
  }

  /// Null for who has no attendance.
  WorkDay? workDay() {
    if (!hasAttend || attend == null) return null;
    final now = _now(), today = dayOf(now), before = dayAfter(today, -1);
    final day = now.toLocal().hour < nightEnds && _start(today) == null && _start(before) != null && _end(before) == null ? before : today;
    return WorkDay(day, attend!.day(day), _start(day), _end(day));
  }

  /// The last day without an end, unless that end only waits to be sent.
  String? get forgotten => attend?.forgot == null || _end(attend!.forgot!) != null || attend!.forgot == workDay()?.day ? null : attend!.forgot;

  /// Shows what the phone has. Call it after signing in and at the start of the app.
  Future<void> open() async {
    signInNeeded = false;
    await _read();
  }

  /// After signing out: nothing of that person stays on the screen.
  void clear() {
    _retry?.cancel();
    trips = null;
    waste = null;
    attend = null;
    desk = null;
    fetchedAt = null;
    entries = const [];
    _told = const {};
    signInNeeded = false;
    _tell();
  }

  /// Sends what waits, then loads the trips.
  Future<void> run() => _alone(() async {
        final who = _mobile;
        if (who == null) return;
        if (await _send(who)) await _load(who);
      });

  Future<void> add(Entry e, {int? instead}) async {
    await db.add(e, instead: instead);
    await _read();
    unawaited(run());
  }

  /// More than one at once, all or none. Each takes the place of a refused one of the same school or dustbin.
  Future<void> addAll(List<Entry> all) async {
    bool same(Entry a, Entry b) => a.tripId == b.tripId && a.stopId == b.stopId && (a.kind == EntryKind.bin) == (b.kind == EntryKind.bin);
    await db.addAll(all, instead: {for (final e in entries) if (e.state == EntryState.refused && !e.attendance && all.any((x) => !x.attendance && same(e, x))) e.id});
    await _read();
    unawaited(run());
  }

  Future<void> remove(Entry e) => _alone(() async {
        await db.remove(e);
        _delete(e);
        await _read();
      });

  // ---- inside

  Future<void> _alone(Future<void> Function() work) => _queue = _queue.then((_) async {
        if (_gone) return;
        busy = true;
        _tell();
        try {
          await work();
          offline = false;
        } on TryLater {
          offline = true;
        } on SignInNeeded {
          signInNeeded = true;
        } finally {
          busy = false;
          _retry?.cancel();
          if (unsent > 0 && !signInNeeded && !_gone) _retry = Timer(retryAfter, run);
          _tell();
        }
      });

  Future<void> _load(String who) async {
    try {
      if (hasTrips) {
        final now = FieldTrips(await api.get('/api/smart/field/trips') as Map<String, dynamic>);
        await db.saveTrips(who, now, _now());
        final told = await _toldOf(who), open = {for (final t in now.all) if (!t.loaded && told[t.id] != null) t.id: told[t.id]!};
        if (open.length != told.length) await _keepTold(who, open);
      }
      if (hasWaste) await db.saveWaste(who, Waste(await api.get('/api/smart/collect/mine/carry') as Map<String, dynamic>), _now());
      if (hasAttend) await _loadAttend(who);
      if (hasDesk) await db.saveDesk(who, await loadDesk(api, api.person!.role, _now()), _now());
    } on Refused {
      throw const TryLater();
    } finally {
      await _read();
    }
  }

  /// A server without attendance is no reason to stop the work.
  Future<void> _loadAttend(String who) async {
    try {
      await db.saveAttend(who, Mine(await api.get('/api/smart/attendance/mine') as Map<String, dynamic>), _now());
    } on Refused catch (r) {
      if (r.status != 404 && r.status != 403) rethrow;
    }
  }

  /// In the order they were made, attendance last, so that it never holds up a delivery. False when it stopped because the person changed.
  Future<bool> _send(String who) async {
    while (true) {
      final all = (await db.entries(who)).where((e) => e.state == EntryState.waiting), e = all.where((e) => !e.attendance).firstOrNull ?? all.firstOrNull;
      if (e == null) return true;
      if (_mobile != who) return false;
      try {
        await _sendOne(who, e);
      } on Refused catch (r) {
        if (r.status == 429 || r.message == _locked) throw const TryLater();
        if (r.status == 409 && e.stopId != null && e.kind != EntryKind.bin && await _again(who, e)) continue;
        if (r.status == 409 && e.kind == EntryKind.notStarted && await _eachSchool(who, e)) continue;
        // it may be gone by now: _again finds out when it was saved after all
        if ((await db.entries(who)).any((x) => x.id == e.id)) await db.refuse(e, r.reason);
      } on FileSystemException {
        await db.refuse(e, 'photoGone'); // only a new photo helps, and the entries after it must go on
      }
      await _read();
    }
  }

  Future<void> _sendOne(String who, Entry e) async {
    Map<String, String> fields() => {for (final f in e.body.entries) if (f.value != null) f.key: '${f.value}'};
    final Object? answer = switch (e.kind) {
      EntryKind.start => await api.post('/api/smart/field/trips/${e.tripId}/start', e.body),
      EntryKind.notStarted => await api.post('/api/smart/field/trips/${e.tripId}/not-started', e.body),
      EntryKind.notServed => await api.post('/api/smart/field/stops/${e.stopId}/not-served', e.body),
      EntryKind.deliver => await api.postForm('/api/smart/field/stops/${e.stopId}/deliver',
          fields(), e.photos, key: e.key),
      EntryKind.come || EntryKind.leave => await api.postForm('/api/smart/attendance/${e.kind == EntryKind.come ? 'in' : 'out'}',
          {...fields(), 'sentAt': _now().toUtc().toIso8601String()}, {for (final p in e.photos.entries) if (File(p.value).existsSync()) p.key: p.value}, key: e.key),
      EntryKind.bin => await api.postForm('/api/smart/collect/requests/${e.tripId}/bins', fields(), e.photos, key: e.key),
    };
    final newer = answer as Map<String, dynamic>;
    if (e.attendance) {
      await db.sent(e, _now(), attend: (await db.attend(who))?.$1.withDay(newer));
    } else if (e.kind == EntryKind.bin) {
      await db.sent(e, _now(), waste: (await db.waste(who))?.$1.withRequest(newer));
    } else {
      if (e.kind == EntryKind.notStarted) await _keepTold(who, {...await _toldOf(who), e.tripId: e.body['reason'] as String});
      await db.sent(e, _now(), trips: (await db.trips(who))?.$1.withTrip(newer));
    }
    _delete(e);
  }

  /// The trip changed since the entry was made: another school was answered, perhaps by the second person on the vehicle, or
  /// this very entry was saved and the answer got lost. True when the entry is settled or may be sent again.
  Future<bool> _again(String who, Entry e) async {
    await _load(who);
    final trip = trips?.trip(e.tripId), stop = trip?.stop(e.stopId!);
    if (trip == null || stop == null) return false;
    if (e.kind == EntryKind.notServed && stop.status == StopStatus.notServed && stop.reason == e.body['reason']) {
      await db.sent(e, _now());
      await _read();
      return true;
    }
    final open = stop.status == StopStatus.waiting || stop.status == StopStatus.notServed;
    if (!open || trip.version == e.body['tripVersion'] || e.body['plannedPads'] != stop.pads) return false;
    await db.setBody(e, {...e.body, 'tripVersion': trip.version});
    return true;
  }

  /// The hub loaded the pads before it was told that the trip is not done: then each school that waits is answered with that reason.
  Future<bool> _eachSchool(String who, Entry e) async {
    await _load(who);
    final trip = trips?.trip(e.tripId);
    if (trip == null || !trip.loaded) return false;
    await db.addAll([
      for (final x in trip.stops)
        if (view(x).status == StopStatus.waiting)
          Entry(
              key: '${e.key}-${x.id}', mobile: e.mobile, kind: EntryKind.notServed, tripId: trip.id, stopId: x.id, school: x.name, madeAt: e.madeAt,
              body: {'reason': e.body['reason'], 'tripVersion': trip.version, 'plannedPads': x.pads, 'takenAt': e.body['takenAt']}),
    ], instead: {e.id});
    await _read();
    return true;
  }

  static String _toldName(String who) => 'not-done:$who';

  Future<Map<int, String>> _toldOf(String who) async => {
        for (final t in (jsonDecode(await db.setting(_toldName(who)) ?? '{}') as Map<String, dynamic>).entries) int.parse(t.key): t.value as String,
      };

  Future<void> _keepTold(String who, Map<int, String> told) => db.setSetting(_toldName(who), jsonEncode({for (final t in told.entries) '${t.key}': t.value}));

  Future<void> _read() async {
    final who = _mobile;
    if (who == null) return;
    final t = await db.trips(who), w = await db.waste(who), a = await db.attend(who), d = await db.desk(who), es = await db.entries(who), told = await _toldOf(who);
    if (_mobile != who) return;
    trips = t?.$1;
    waste = w?.$1;
    attend = a?.$1;
    desk = d?.$1;
    fetchedAt = t?.$2 ?? w?.$2 ?? d?.$2;
    entries = es;
    _told = told;
    _tell();
  }

  static void _delete(Entry e) {
    for (final p in e.photos.values) {
      try {
        File(p).deleteSync();
      } on FileSystemException {
        // gone already; what is left over is cleared at the next start
      }
    }
  }

  void _tell() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _retry?.cancel();
    super.dispose();
  }
}
