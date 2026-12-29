import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import 'local_db.dart';

/// How a school stands for the person: as the server told, and what they did since that is not sent yet.
class StopView {
  StopView(this.stop, List<Entry> ofStop)
      : unsent = ofStop.where((e) => e.state == EntryState.waiting).lastOrNull,
        refused = ofStop.where((e) => e.state == EntryState.refused).lastOrNull;
  final Stop stop;
  final Entry? unsent, refused;

  StopStatus get status => switch (unsent?.kind) {
        EntryKind.deliver => StopStatus.delivered,
        EntryKind.notServed => StopStatus.notServed,
        _ => stop.status,
      };

  /// Pads may still be given: also to a school that was marked as not served.
  bool get open => status == StopStatus.waiting || status == StopStatus.notServed;
}

/// Loads the trips and sends the entries. Both change what the phone knows, so only one of them runs at a time.
class Sync extends ChangeNotifier {
  Sync({required this.api, required this.db, DateTime Function()? now, this.retryAfter = const Duration(minutes: 1)})
      : _now = now ?? DateTime.now;

  final ApiClient api;
  final LocalDb db;
  final Duration retryAfter;
  final DateTime Function() _now;

  FieldTrips? trips;
  DateTime? fetchedAt;
  List<Entry> entries = const [];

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

  StopView view(Stop s) => StopView(s, [for (final e in entries) if (e.stopId == s.id) e]);

  /// Started, or the start waits to be sent.
  bool departed(Trip t) =>
      t.departed || entries.any((e) => e.tripId == t.id && e.kind == EntryKind.start && e.state == EntryState.waiting);

  /// Shows what the phone has. Call it after signing in and at the start of the app.
  Future<void> open() async {
    signInNeeded = false;
    await _read();
  }

  /// After signing out: nothing of that person stays on the screen.
  void clear() {
    _retry?.cancel();
    trips = null;
    fetchedAt = null;
    entries = const [];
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
    final FieldTrips t;
    try {
      t = FieldTrips(await api.get('/api/smart/field/trips') as Map<String, dynamic>);
    } on Refused {
      throw const TryLater();
    }
    await db.saveTrips(who, t, _now());
    await _read();
  }

  /// In the order they were made. False when it stopped because the person changed.
  Future<bool> _send(String who) async {
    while (true) {
      final e = (await db.entries(who)).where((e) => e.state == EntryState.waiting).firstOrNull;
      if (e == null) return true;
      if (_mobile != who) return false;
      try {
        await _sendOne(who, e);
      } on Refused catch (r) {
        if (r.status == 429 || r.message == _locked) throw const TryLater();
        if (r.status == 409 && e.stopId != null && await _again(who, e)) continue;
        // it may be gone by now: _again finds out when it was saved after all
        if ((await db.entries(who)).any((x) => x.id == e.id)) await db.refuse(e, r.reason);
      }
      await _read();
    }
  }

  Future<void> _sendOne(String who, Entry e) async {
    final Object? answer = switch (e.kind) {
      EntryKind.start => await api.post('/api/smart/field/trips/${e.tripId}/start', e.body),
      EntryKind.notServed => await api.post('/api/smart/field/stops/${e.stopId}/not-served', e.body),
      EntryKind.deliver => await api.postForm('/api/smart/field/stops/${e.stopId}/deliver',
          {for (final f in e.body.entries) if (f.value != null) f.key: '${f.value}'}, e.photos, key: e.key),
    };
    final known = (await db.trips(who))?.$1;
    await db.sent(e, known?.withTrip(answer as Map<String, dynamic>), _now());
    _delete(e);
  }

  /// The trip changed since the entry was made: another school was answered, perhaps by the second person on the vehicle, or
  /// this very entry was saved and the answer got lost. True when the entry is settled or may be sent again.
  Future<bool> _again(String who, Entry e) async {
    await _load(who);
    final trip = trips?.trip(e.tripId), stop = trip?.stop(e.stopId!);
    if (trip == null || stop == null) return false;
    if (e.kind == EntryKind.notServed && stop.status == StopStatus.notServed && stop.reason == e.body['reason']) {
      await db.sent(e, null, _now());
      await _read();
      return true;
    }
    final open = stop.status == StopStatus.waiting || stop.status == StopStatus.notServed;
    if (!open || trip.version == e.body['tripVersion'] || e.body['plannedPads'] != stop.pads) return false;
    await db.setBody(e, {...e.body, 'tripVersion': trip.version});
    return true;
  }

  Future<void> _read() async {
    final who = _mobile;
    if (who == null) return;
    final t = await db.trips(who), es = await db.entries(who);
    if (_mobile != who) return;
    trips = t?.$1;
    fetchedAt = t?.$2;
    entries = es;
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
