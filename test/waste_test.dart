import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:smart_maitrin/api/api_client.dart';
import 'package:smart_maitrin/api/waste.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_server.dart';

void main() {
  test('reads the code of a scanned or typed label', () {
    expect(labelCode(labelText('AAAABBBB2222')), 'AAAABBBB2222');
    expect(labelCode(' ${labelText('AAAABBBB2222')}\n'), 'AAAABBBB2222');
    expect(labelCode('aaaa-bbbb 2222'), 'AAAABBBB2222');
    for (final wrong in ['', 'https://example.org', 'AAAABBBB222', 'AAAABBBB0000', 'SM1.AAAABBBB2222', 'SM2.AAAABBBB2222.ABCDEFGHJKLMNPQR']) {
      expect(labelCode(wrong), isNull, reason: wrong);
    }
  });

  test('kilograms as people type them', () {
    expect([gramsOf('1.25'), gramsOf('1,5'), gramsOf(' 12 '), gramsOf('500'), gramsOf('0.001')], [1250, 1500, 12000, 500000, 1]);
    expect([gramsOf(''), gramsOf('0'), gramsOf('500.001'), gramsOf('1.2345'), gramsOf('1.2.3'), gramsOf('-1'), gramsOf('two')], everyElement(isNull));
    expect([kgText(1250), kgText(12000), kgText(500), kgText(100000)], ['1.25', '12', '0.5', '100']);
  });

  group('waste requests', () {
  late FakeServer server;
  late ApiClient api;
  late LocalDb db;
  late Sync sync;
  late Directory dir;
  var n = 0;

  Future<void> begin(String role) async {
    server = FakeServer()..role = role;
    api = server.api();
    db = await memoryDb();
    sync = Sync(api: api, db: db);
    dir = Directory.systemTemp.createTempSync();
    await signIn(api);
    await sync.open();
    await sync.run();
  }

  tearDown(() {
    sync.dispose();
    dir.deleteSync(recursive: true);
  });

  String photo() => (File('${dir.path}/${n++}.jpg')..writeAsBytesSync([1, 2, 3])).path;
  Entry bags(int bin, [int bags = 2]) => Entry(
      key: 'k${n++}', mobile: api.person!.mobile, kind: EntryKind.bin, tripId: 7, stopId: bin, madeAt: DateTime.now(), photos: {'photo': photo()},
      body: {'result': 'COLLECTED', 'label': labelText(codes[bin]!), 'bags': bags, 'grams': null, 'takenAt': '2026-12-30T04:00:00.000Z'});
  Entry missed(int bin) => Entry(
      key: 'k${n++}', mobile: api.person!.mobile, kind: EntryKind.bin, tripId: 7, stopId: bin, madeAt: DateTime.now(),
      body: {'result': 'NOT_COLLECTED', 'binId': bin, 'reason': 'The washroom is locked'});
  WasteJob job() => sync.waste!.job(7)!;

  test('each role gets its own work only', () async {
    await begin('CLEANER');
    expect((sync.trips, sync.waste!.jobs.length, sync.offline), (null, 1, false));
    expect(sync.fetchedAt, isNotNull);
    sync.dispose();
    dir.deleteSync();
    await begin('MAITRIN');
    expect((sync.trips!.all.length, sync.waste, sync.offline), (1, null, false));
    sync.dispose();
    dir.deleteSync();
    await begin('DRIVER');
    expect((sync.trips!.all.length, sync.waste!.jobs.length), (1, 1));
  });

  test('finds the dustbin of a code without asking the server', () async {
    await begin('CLEANER');
    expect(job().labelled('AAAABBBB3333')!.binId, 22);
    expect(job().labelled('AAAABBBB9999'), isNull);
  });

  test('a school is finished without network, and all is sent when it returns', () async {
    await begin('CLEANER');
    server.online = false;
    final e = bags(21);
    await sync.add(e);
    expect(sync.finished(job()), isFalse);
    await sync.add(missed(22));
    await sync.add(bags(23, 1)); // not marked as fitted, so not on the server's list
    await sync.run();
    expect([for (final b in sync.bins(job())) (b.bin.no, b.bin.result, b.bin.bags)],
        [(1, BinResult.collected, 2), (2, BinResult.notCollected, 0), (3, BinResult.collected, 1)]);
    expect((sync.finished(job()), sync.unsent, server.forms.length), (true, 3, 0));

    server.online = true;
    await sync.run();
    expect((sync.unsent, sync.refused, sync.offline), (0, 0, false));
    expect(server.forms.first, {'result': 'COLLECTED', 'label': labelText(codes[21]!), 'bags': '2', 'takenAt': '2026-12-30T04:00:00.000Z'});
    expect((job().waiting, sync.bins(job()).length), (false, 3));
    expect(File(e.photos['photo']!).existsSync(), isFalse);
  });

  test('an answer that got lost makes no second record', () async {
    await begin('CLEANER');
    server.loseAnswer = true;
    await sync.add(bags(21));
    await sync.run();
    await sync.run();
    expect((server.forms.length, sync.entries.length), (1, 0));
    expect(job().labels, hasLength(3)); // still known after the server's answer
  });

  test('a dustbin the Manager entered meanwhile is told, and the others go on', () async {
    await begin('CLEANER');
    server.online = false;
    await sync.add(bags(21));
    await sync.add(bags(22));
    server.online = true;
    server.bins[21] = {'result': 'NO_WASTE', 'bags': 0};
    await sync.run();
    expect((sync.refused, sync.entries.single.error), (1, 'This dustbin is already entered.'));
    expect(sync.bins(job()).first.bin.result, BinResult.noWaste);
    expect(sync.bins(job()).last.bin.result, BinResult.collected);
  });

  test('an entry whose photo is gone is told, and does not hold up the others', () async {
    await begin('CLEANER');
    server.online = false;
    final e = bags(21);
    await sync.add(e);
    await sync.add(missed(22));
    await sync.run();
    File(e.photos['photo']!).deleteSync();
    server.online = true;
    await sync.run();
    expect((sync.entries.single.error, sync.refused, server.forms.length), ('photoGone', 1, 1));
  });

  test('a dustbin and a school with the same number are not mixed up', () async {
    await begin('DRIVER');
    server.online = false;
    await sync.add(Entry(key: 'x', mobile: api.person!.mobile, kind: EntryKind.bin, tripId: 5, stopId: 11, madeAt: DateTime.now(), body: {'result': 'NO_WASTE'}));
    expect(sync.view(sync.trips!.trip(5)!.stop(11)!).unsent, isNull);
  });

  test('a draft of a dustbin is kept with its picture and ends with its entry', () async {
    await begin('CLEANER');
    final who = api.person!.mobile, pic = photo();
    await db.saveBinDraft(who, BinDraft(requestId: 7, binId: 21, label: 'x', bags: 4, kg: '1.', photo: pic, taking: true));
    final d = (await db.binDraftTaking(who))!;
    expect((d.binId, d.label, d.bags, d.kg, d.photo, d.empty), (21, 'x', 4, '1.', pic, false));
    expect(await db.photosInUse(), {pic});
    server.online = false;
    await sync.add(bags(21));
    expect(await db.binDraft(who, 7, 21), isNull);
    await sync.run();
  });

  test('a phone with the first version keeps its entries', () async {
    await begin('CLEANER');
    final path = p.join(dir.path, 'old.db'), factory = createDatabaseFactoryFfi(noIsolate: true);
    final old = await factory.openDatabase(path, options: OpenDatabaseOptions(version: 1, onCreate: (d, _) async {
      await d.execute('CREATE TABLE entry (id INTEGER PRIMARY KEY AUTOINCREMENT, entry_key TEXT NOT NULL UNIQUE, mobile TEXT NOT NULL,'
          ' kind TEXT NOT NULL, trip_id INTEGER NOT NULL, stop_id INTEGER, school TEXT, body TEXT NOT NULL, photos TEXT NOT NULL,'
          ' made_at TEXT NOT NULL, state TEXT NOT NULL, error TEXT)');
      await d.execute('CREATE TABLE draft (mobile TEXT NOT NULL, stop_id INTEGER NOT NULL, given TEXT NOT NULL, pads_left TEXT NOT NULL,'
          ' photos TEXT NOT NULL, taking TEXT, PRIMARY KEY (mobile, stop_id))');
      await d.insert('draft', {'mobile': 'x', 'stop_id': 11, 'given': '72', 'pads_left': '8', 'photos': '{}'});
      await d.insert('entry', missed(1).toRow());
    }));
    await old.close();
    final now = await LocalDb.open(path, factory: factory);
    expect(await now.entries(api.person!.mobile), hasLength(1));
    expect((await now.draft('x', 11))!.given, '72');
    expect(await now.waste('x'), isNull);
    expect(await now.desk('x'), isNull);
    await now.close();
  });
  });
}
