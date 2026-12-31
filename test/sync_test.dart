import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/api/api_client.dart';
import 'package:smart_maitrin/api/models.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;
  late ApiClient api;
  late LocalDb db;
  late Sync sync;
  late Directory dir;
  var n = 0;

  setUp(() async {
    server = FakeServer();
    api = server.api();
    db = await memoryDb();
    dir = Directory.systemTemp.createTempSync();
    sync = Sync(api: api, db: db);
    await signIn(api);
    await sync.open();
    await sync.run();
  });
  tearDown(() async {
    sync.dispose();
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Stop stop0(int id) => sync.trips!.trip(5)!.stop(id)!;
  String photo() => (File('${dir.path}/${n++}.jpg')..writeAsBytesSync([1, 2, 3, n])).path;

  Entry deliver(int stop, {int given = 80, int? version}) => Entry(
      key: '00000000-0000-4000-8000-${'${n++}'.padLeft(12, '0')}', mobile: api.person!.mobile, kind: EntryKind.deliver, tripId: 5, stopId: stop,
      body: {'givenPads': given, 'leftPads': 0, 'plannedPads': stop0(stop).pads, 'tripVersion': version ?? sync.trips!.trip(5)!.version, 'lat': 19.07, 'lng': 72.88, 'accuracy': 12.5},
      photos: {'photo': photo(), 'receipt': photo()}, madeAt: DateTime.now());
  Entry notServed(int stop, [String reason = 'School is closed']) => Entry(
      key: '00000000-0000-4000-8000-${'${n++}'.padLeft(12, '0')}', mobile: api.person!.mobile, kind: EntryKind.notServed, tripId: 5, stopId: stop,
      body: {'reason': reason, 'plannedPads': stop0(stop).pads, 'tripVersion': sync.trips!.trip(5)!.version}, madeAt: DateTime.now());
  Entry start() => Entry(key: 's${n++}', mobile: api.person!.mobile, kind: EntryKind.start, tripId: 5, madeAt: DateTime.now());
  Stop stop(int id) => sync.trips!.trip(5)!.stop(id)!;
  Future<void> settle() async {
    await sync.run();
  }

  test('a whole trip without network is shown at once, and sent in its order when the network returns', () async {
    server.online = false;
    final d = deliver(12);
    await sync.add(start());
    await sync.add(notServed(11));
    await sync.add(d);
    await settle();
    expect((sync.offline, sync.unsent), (true, 3));
    expect(sync.departed(sync.trips!.trip(5)!), isTrue);
    expect(sync.view(stop(11)).status, StopStatus.notServed);
    expect(sync.view(stop(12)).status, StopStatus.delivered);
    expect(server.log, isEmpty);

    server.online = true;
    await settle();
    expect(server.log.toSet().toList(), ['start 5', 'not-served 11', 'deliver 12']);
    expect((sync.offline, sync.unsent, sync.refused), (false, 0, 0));
    expect(stop(12).status, StopStatus.delivered);
    expect(server.forms.single['accuracy'], '12.5');
    expect(d.photos.values.map((p) => File(p).existsSync()), everyElement(isFalse));
  });

  test('entries survive the end of the app', () async {
    server.online = false;
    await sync.add(deliver(11));
    await settle();
    final again = Sync(api: api, db: db);
    await again.open();
    expect(again.unsent, 1);
    expect(again.trips!.all, hasLength(1));
    server.online = true;
    await again.run();
    expect(server.forms, hasLength(1));
    again.dispose();
  });

  test('an answer that got lost makes no second delivery', () async {
    server.loseAnswer = true;
    await sync.add(deliver(11));
    await settle();
    await settle();
    expect(server.forms, hasLength(1));
    expect((sync.unsent, sync.refused), (0, 0));
    expect(stop(11).status, StopStatus.delivered);
  });

  test('a lost answer to "not served" is found out by looking at the trip', () async {
    server.loseAnswer = true;
    await sync.add(notServed(11));
    await settle();
    await settle();
    expect((sync.unsent, sync.refused), (0, 0));
    expect(stop(11).reason, 'School is closed');
  });

  test('a delivery made before the trip changed is sent again with the new version', () async {
    server.online = false;
    await sync.add(deliver(12));
    await settle();
    server
      ..online = true
      ..version = 9; // the driver answered another school on his own phone
    await settle();
    expect(server.forms.single['tripVersion'], '9');
    expect((sync.unsent, sync.refused), (0, 0));
  });

  test('but not when the pads of the school changed: the person must look', () async {
    server.online = false;
    await sync.add(deliver(12));
    await settle();
    server
      ..online = true
      ..version = 9
      ..pads = 64;
    await settle();
    expect(server.forms, isEmpty);
    expect(sync.refused, 1);
    expect(sync.view(stop(12)).refused!.error, contains('Someone else changed this'));
  });

  test('a school the other person served is told, and the next entries go on', () async {
    server.online = false;
    final d = deliver(11);
    await sync.add(d);
    await sync.add(deliver(12));
    await settle();
    server
      ..online = true
      ..stops[11] = {'status': 'DELIVERED', 'givenPads': 80};
    await settle();
    expect((sync.unsent, sync.refused), (0, 1));
    expect(stop(12).status, StopStatus.delivered);
    expect(File(d.photos['photo']!).existsSync(), isTrue, reason: 'kept until the person removes it');
    await sync.remove(sync.entries.single);
    expect(sync.entries, isEmpty);
    expect(File(d.photos['photo']!).existsSync(), isFalse);
  });

  test('a refused entry can be made again in its place', () async {
    server.refuseWith = 'Enter 0 to 80 pads';
    await sync.add(deliver(11));
    await settle();
    expect(sync.view(stop(11)).refused!.error, 'Enter 0 to 80 pads');
    server.refuseWith = null;
    await sync.add(deliver(11), instead: sync.entries.single.id);
    await settle();
    expect(sync.entries, isEmpty);
    expect(server.forms, hasLength(1));
  });

  test('a second entry of a trip whose pads changed is not sent by itself either', () async {
    server.online = false;
    await sync.add(deliver(11));
    await sync.add(deliver(12));
    await settle();
    server
      ..online = true
      ..version = 9
      ..pads = 64;
    await settle();
    expect(server.forms, isEmpty);
    expect(sync.refused, 2);
  });

  for (final (status, message) in [(429, 'Too many'), (409, locked), (503, 'down')]) {
    test('$status "$message" keeps the entry waiting', () async {
      server
        ..refuseWith = message
        ..refuseStatus = status;
      await sync.add(deliver(11));
      await settle();
      expect((sync.unsent, sync.refused, sync.offline), (1, 0, true));
    });
  }

  test('when the PIN is needed all is kept, and sent after signing in', () async {
    server.online = false;
    await sync.add(deliver(11));
    await settle();
    server
      ..online = true
      ..pinNeeded = true;
    await settle();
    expect(sync.signInNeeded, isTrue);
    server.pinNeeded = false;
    await signIn(api);
    await sync.open();
    expect(sync.unsent, 1);
    await settle();
    expect(server.forms, hasLength(1));
  });

  test('another person on the same phone neither sees nor sends the entries', () async {
    server.online = false;
    await sync.add(deliver(11));
    await settle();
    await api.signOut();
    sync.clear();
    server.online = true;
    await signIn(api, '9833300002');
    await sync.open();
    await settle();
    expect([...sync.entries, ...server.log], isEmpty);
    await signIn(api);
    await sync.open();
    await settle();
    expect(server.forms, hasLength(1));
  });

  test('trips that were asked for before a delivery do not turn it back', () async {
    final asked = Completer<void>(), go = Completer<void>();
    server.onTrips = () {
      if (!asked.isCompleted) asked.complete();
      return go.future;
    };
    final loading = sync.run();
    await asked.future;
    await sync.add(deliver(11));
    server.onTrips = null;
    final seen = <StopStatus>{};
    sync.addListener(() => seen.add(sync.view(stop(11)).status));
    go.complete();
    await loading;
    await settle();
    expect(seen, {StopStatus.delivered});
  });

  test('tries again by itself', () async {
    final quick = Sync(api: api, db: db, retryAfter: const Duration(milliseconds: 20));
    await quick.open();
    server.online = false;
    await quick.add(deliver(11));
    await quick.run();
    server.online = true;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(server.forms, hasLength(1));
    quick.dispose();
  });

  test('a draft keeps what was filled in and ends with its entry', () async {
    final who = api.person!.mobile, p = photo();
    await db.saveDraft(who, Draft(stopId: 11, given: '72', fix: {'lat': 19.5}, photos: {'photo': p}, taking: 'receipt'));
    final d = (await db.draftTaking(who))!;
    expect((d.stopId, d.given, d.fix!['lat'], d.photos['photo'], d.taking), (11, '72', 19.5, p, 'receipt'));
    expect(await db.photosInUse(), contains(p));
    await sync.add(deliver(11));
    expect(await db.draft(who, 11), isNull);
  });
}
