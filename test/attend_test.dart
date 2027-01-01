import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/app.dart';
import 'package:smart_maitrin/ui/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_test.dart' show FakeCamera, FakePlace, FakeScanner, FakeSelfie, FakeTiles;
import 'fake_server.dart';

/// The own attendance of a Maitrin, driver or cleaner.
void main() {
  late FakeServer server;
  late LocalDb db;
  late Services s;
  late FakePlace place;
  late FakeSelfie selfie;
  late DateTime now;

  Future<void> settle(WidgetTester w) async {
    for (var i = 0; i < 4 || (s.sync.busy && i < 40); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await w.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> begin(WidgetTester w, {Lang lang = Lang.en, String role = 'MAITRIN', double text = 1, Size size = const Size(360, 740), void Function(FakeServer)? set}) async {
    w.view.physicalSize = size;
    w.view.devicePixelRatio = 1;
    w.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(w.view.reset);
    addTearDown(w.platformDispatcher.clearAllTestValues);
    now = DateTime(2026, 12, 30, 8, 52);
    late Directory dir;
    await w.runAsync(() async {
      server = FakeServer()
        ..role = role
        ..attends = true;
      set?.call(server);
      db = await memoryDb();
      dir = Directory.systemTemp.createTempSync();
      place = FakePlace();
      selfie = FakeSelfie(FakeCamera(dir));
      var n = 0;
      final api = server.api();
      s = Services(
          api: api, db: db, sync: Sync(api: api, db: db, now: () => now), t: Texts(lang), place: place, camera: FakeCamera(dir), scanner: FakeScanner().view, selfie: selfie.view, tiles: FakeTiles().view,
          phoneName: 'Redmi', appVersion: '1', newId: () => 'key-${n++}', now: () => now, labelsOut: (_, _, {required print}) async {}, receiptOut: (_, _, {required print}) async {}, openLink: (_) async => true);
      await signIn(api);
      await s.sync.open();
      await s.sync.run();
    });
    addTearDown(() {
      s.sync.dispose();
      dir.deleteSync(recursive: true);
    });
    await w.pumpWidget(SmartMaitrinApp(s));
    await settle(w);
  }

  Future<void> tap(WidgetTester w, String key) async {
    final f = find.byKey(Key(key));
    await w.ensureVisible(f);
    await w.pump();
    await w.tap(f);
    await settle(w);
  }

  Future<void> come(WidgetTester w) async {
    await tap(w, 'come');
    await tap(w, 'mark');
  }

  testWidgets('a Maitrin marks the start with a photo and the location', (w) async {
    await begin(w);
    expect(find.text('Have you come to work today?'), findsOneWidget);
    expect(find.text('I have come'), findsOneWidget);
    expect(find.text('Work starts at 09:00'), findsOneWidget);
    expect(find.text('2 schools, 160 pads'), findsOneWidget);
    await tap(w, 'come');
    expect(find.byKey(const Key('face')), findsOneWidget);
    expect(find.text('Location found'), findsOneWidget);
    await tap(w, 'mark');
    expect(find.text('Attendance marked'), findsOneWidget);
    expect(find.text('08:52'), findsOneWidget);
    expect(find.text('Wednesday, 30-12-2026'), findsOneWidget);
    final (what, form, photo) = server.presses.single;
    expect((what, photo), ('in', true));
    expect(form['takenAt'], DateTime(2026, 12, 30, 8, 52).toUtc().toIso8601String());
    expect((form['sentAt'], form['lat'], form['mocked']), (form['takenAt'], '19.0702', 'false'));
    await tap(w, 'go-on');
    expect(find.byKey(const Key('come')), findsNothing);
    expect(find.byKey(const Key('start')), findsOneWidget);
    await tap(w, 'nav-attend');
    expect(find.text('Came at 08:52'), findsOneWidget);
  });

  for (final role in ['MAITRIN', 'DRIVER']) {
    testWidgets('a $role starts no work before attendance is marked, and is told why', (w) async {
      await begin(w, role: role);
      expect(find.text('Mark your attendance first. Then you can start work.'), findsOneWidget);
      expect(find.byKey(const Key('start')), findsNothing);
      await tap(w, 'work'); // only shows what waits
      expect(find.byKey(const Key('start')), findsNothing);
      await tap(w, 'nav-schools');
      await tap(w, 'trip-5');
      expect(find.byKey(const Key('start')), findsNothing);
      expect(find.byKey(const Key('unable')), findsNothing);
      await tap(w, 'come-first');
      server.online = false; // what is saved on the phone counts
      await tap(w, 'mark');
      await tap(w, 'go-on');
      await tap(w, 'nav-today');
      expect(find.byKey(const Key('start')), findsOneWidget);
      server.online = true;
      await w.runAsync(s.sync.run);
      await settle(w);
      expect(server.presses, hasLength(1));
    });
  }

  testWidgets('a school of a trip under way, and a code to scan, wait for attendance too', (w) async {
    await begin(w, role: 'DRIVER', set: (f) => f.departed = true);
    expect(find.byKey(const Key('go')), findsNothing);
    await tap(w, 'nav-schools');
    await tap(w, 'trip-5');
    await tap(w, 'stop-11');
    expect(find.byKey(const Key('give')), findsNothing);
    expect(find.byKey(const Key('not-served')), findsNothing);
    expect(find.byKey(const Key('come-first')), findsOneWidget);
  });

  testWidgets('who was entered as absent is sent to the manager, not to the camera', (w) async {
    await begin(w, set: (f) => f.todayState = 'ABSENT');
    await tap(w, 'nav-schools');
    await tap(w, 'trip-5');
    expect(find.byKey(const Key('come-first')), findsNothing);
    expect(find.byKey(const Key('start')), findsNothing);
    expect(find.text(texts['aAbsent']!.first), findsOneWidget);
  });

  for (final lang in Lang.values) {
    testWidgets('the way to attendance fits on a small phone with large text, ${lang.name}', (w) async {
      await begin(w, lang: lang, text: 1.6, size: const Size(320, 568), set: (f) => f.departed = true);
      await tap(w, 'nav-schools');
      await tap(w, 'trip-5');
      await tap(w, 'stop-11');
      expect(find.byKey(const Key('come-first')), findsOneWidget);
      expect(w.takeException(), isNull);
    });
  }

  testWidgets('a cleaner may go on without attendance', (w) async {
    await begin(w, role: 'CLEANER');
    expect(find.textContaining('Mark your attendance first'), findsNothing);
    await tap(w, 'work');
    expect(find.byKey(const Key('go')), findsOneWidget);
  });

  testWidgets('without network it is kept, shown at once, and sent later with the time of the press', (w) async {
    await begin(w);
    server.online = false;
    await come(w);
    expect(find.text('Attendance marked'), findsOneWidget);
    expect(find.text('No network. Saved on the phone, it goes by itself later.'), findsOneWidget);
    await tap(w, 'go-on');
    await tap(w, 'nav-attend');
    expect(find.text('Came at 08:52'), findsOneWidget);
    now = DateTime(2026, 12, 30, 11, 30);
    server.online = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    final form = server.presses.single.$2;
    expect(form['takenAt'], DateTime(2026, 12, 30, 8, 52).toUtc().toIso8601String());
    expect(form['sentAt'], DateTime(2026, 12, 30, 11, 30).toUtc().toIso8601String());
    expect(s.sync.entries, isEmpty);
    expect(find.text('Came at 08:52'), findsOneWidget);
  });

  testWidgets('a lost answer marks the day once', (w) async {
    await begin(w);
    server.loseAnswer = true;
    await come(w);
    expect(s.sync.unsent, 1);
    await w.runAsync(s.sync.run);
    await settle(w);
    expect((server.presses.length, s.sync.unsent), (2, 0));
    expect(server.marked['2026-12-30']!.keys, ['in']);
  });

  testWidgets('without a camera and without a location the day counts too', (w) async {
    await begin(w);
    selfie.broken = true;
    place.fix = null;
    await tap(w, 'come');
    expect(find.text('Your attendance counts. Your manager sees that there is no photo.'), findsOneWidget);
    expect(find.textContaining('Location is off. Turn it on.'), findsOneWidget);
    await tap(w, 'mark');
    final (_, form, photo) = server.presses.single;
    expect((photo, form.containsKey('lat')), (false, false));
  });

  testWidgets('the person can say that the camera does not work, and a failed photo can be taken again', (w) async {
    await begin(w);
    selfie.fails = true;
    await tap(w, 'come');
    await tap(w, 'mark');
    expect(find.text('The photo was not taken. Try again.'), findsOneWidget);
    expect(server.presses, isEmpty);
    await tap(w, 'no-camera');
    await tap(w, 'mark');
    expect(server.presses.single.$3, isFalse);
  });

  testWidgets('no photo is asked for when the office does not want one', (w) async {
    await begin(w, role: 'CLEANER', set: (f) => f.selfie = false);
    expect(find.text('I am here'), findsOneWidget);
    await tap(w, 'come');
    expect(find.byKey(const Key('face')), findsNothing);
    await tap(w, 'mark');
    expect(server.presses.single.$3, isFalse);
  });

  testWidgets('the end: at once when the work is done, after a question when work is left', (w) async {
    await begin(w, set: (f) => f.tomorrow = true);
    await come(w);
    await tap(w, 'go-on');
    now = DateTime(2026, 12, 30, 17, 2);
    await tap(w, 'end');
    expect(find.text('The day is over'), findsOneWidget);
    expect(find.text('17:02'), findsOneWidget);
    expect(find.text('8 hours 10 minutes'), findsOneWidget);
    await tap(w, 'go-on');
    await tap(w, 'nav-attend');
    expect(find.text('08:52 to 17:02'), findsOneWidget);
    expect(server.presses.map((p) => p.$1), ['in', 'out']);
    now = DateTime(2026, 12, 30, 18);
    await tap(w, 'end');
    expect(server.presses, hasLength(3));
  });

  testWidgets('the end wants a reason for the schools that are left', (w) async {
    await begin(w);
    await come(w);
    await tap(w, 'go-on');
    now = DateTime(2026, 12, 30, 17, 2);
    await tap(w, 'nav-attend');
    await tap(w, 'end');
    expect(server.presses, hasLength(1));
    await tap(w, 'why-all');
    await tap(w, 'rRoad');
    await tap(w, 'end-yes');
    expect(server.presses, hasLength(2));
  });

  testWidgets('work that ends in the night belongs to the day before', (w) async {
    await begin(w, set: (f) => f.tomorrow = true);
    await come(w);
    await tap(w, 'go-on');
    now = DateTime(2026, 12, 31, 1, 30);
    server.online = false;
    await tap(w, 'end');
    expect(s.sync.unsent, 1);
    expect(s.sync.attend!.today.day, '2026-12-30');
    now = DateTime(2026, 12, 31, 8);
    expect(s.sync.workDay()!.day, '2026-12-31');
    expect(s.sync.workDay()!.start, isNull);
    server.online = true;
    await w.runAsync(s.sync.run);
    expect(s.sync.unsent, 0);
  });

  testWidgets('an unsent delivery goes before attendance, and a refused mark stops nothing', (w) async {
    await begin(w);
    server.online = false;
    await come(w);
    await tap(w, 'go-on');
    await tap(w, 'start');
    server.online = true;
    await w.runAsync(s.sync.run);
    expect(server.log, ['start 5', 'attendance in']);
  });

  testWidgets('a refusal is told in the language of the person', (w) async {
    await begin(w, lang: Lang.mr, set: (f) => f.tomorrow = true);
    server.refuseWith = 'You have no hub yet. Ask your manager.';
    server.refuseStatus = 409;
    await come(w);
    expect(find.textContaining('तुम्हाला अजून हब दिलेले नाही.'), findsOneWidget);
    expect(s.sync.refused, 1);
  });

  testWidgets('says when yesterday has no end, when it is a holiday, and when the manager entered absent', (w) async {
    await begin(w, set: (f) => f
      ..forgot = '2026-12-29'
      ..todayState = 'OFF');
    expect(find.text('The end of work on 29-12-2026 is missing. Your manager will enter it.'), findsOneWidget);
    expect(find.text('Today is a holiday. Are you working?'), findsOneWidget);
    server.todayState = 'ABSENT';
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.textContaining('Your manager entered that you are absent today.'), findsOneWidget);
    expect(find.byKey(const Key('come')), findsNothing);
  });

  testWidgets('an older server without attendance leaves the app as it was', (w) async {
    await begin(w, set: (f) => f.attends = false);
    expect(s.sync.offline, isFalse);
    expect(find.byKey(const Key('come')), findsNothing);
    expect(find.byKey(const Key('nav-attend')), findsNothing);
    expect(find.byKey(const Key('start')), findsOneWidget);
  });

  testWidgets('shows the month, one day of it, and another month', (w) async {
    await begin(w);
    await tap(w, 'nav-attend');
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('19'), findsWidgets);
    expect(find.text('158'), findsOneWidget);
    await tap(w, 'day-2026-12-09');
    expect(find.descendant(of: find.byKey(const Key('day-facts')), matching: find.text('Absent')), findsOneWidget);
    await tap(w, 'month-back');
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.byKey(const Key('day-2026-11-30')), findsOneWidget);
    server.online = false;
    await tap(w, 'month-back');
    expect(find.text('No network. Other months need the network.'), findsOneWidget);
    await tap(w, 'month-on');
    await tap(w, 'month-on');
    expect(find.byKey(const Key('day-2026-12-09')), findsOneWidget);
  });

  testWidgets('asks for leave, and takes it back', (w) async {
    await begin(w);
    await tap(w, 'nav-attend');
    await tap(w, 'ask-leave');
    await tap(w, 'first');
    await w.tap(find.text('OK'));
    await settle(w);
    expect(find.text('30-12-2026'), findsNWidgets(2));
    expect(find.text('Ask for 1 day of leave'), findsOneWidget);
    await tap(w, 'last');
    await w.tap(find.text('31'));
    await w.tap(find.text('OK'));
    await settle(w);
    expect(find.text('Ask for 2 days of leave'), findsOneWidget);
    await tap(w, 'kind-CASUAL');
    await w.enterText(find.byKey(const Key('reason')), 'A wedding at home');
    await settle(w);
    server.online = false;
    await tap(w, 'ask');
    expect(find.text('No answer from the server. Check the network and try again.'), findsOneWidget);
    server.online = true;
    await tap(w, 'ask');
    expect(find.text('Leave asked for'), findsOneWidget);
    expect((server.leaves.single['first'], server.leaves.single['last'], server.leaves.single['kind']), ('2026-12-30', '2026-12-31', 'CASUAL'));
    await tap(w, 'go-on');
    await tap(w, 'ask-leave');
    expect(find.text('30-12 to 31-12'), findsOneWidget);
    await tap(w, 'back-4');
    expect(find.text('Taken back'), findsOneWidget);
  });

  for (final lang in Lang.values) {
    testWidgets('fits a small phone with large text, ${lang.name}', (w) async {
      await begin(w, lang: lang, text: 1.6, size: const Size(320, 568));
      await tap(w, 'nav-attend');
      await tap(w, 'ask-leave');
      await tap(w, 'back');
      await come(w);
      await tap(w, 'go-on');
      expect(w.takeException(), isNull);
    });
  }

  test('a phone with the database of the last version gets the new table and keeps its entries', () async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync(), path = '${dir.path}/m.db', factory = createDatabaseFactoryFfi(noIsolate: true);
    final old = await LocalDb.open(path, factory: factory);
    await old.add(Entry(key: 'k', mobile: '1', kind: EntryKind.start, tripId: 5, madeAt: DateTime(2026)));
    await old.close();
    final raw = await factory.openDatabase(path);
    await raw.execute('DROP TABLE attend');
    await raw.execute('ALTER TABLE draft DROP COLUMN place');
    await raw.setVersion(3);
    await raw.close();
    final db = await LocalDb.open(path, factory: factory);
    expect(await db.attend('1'), isNull);
    expect(await db.entries('1'), hasLength(1));
    await db.close();
    dir.deleteSync(recursive: true);
  });
}
