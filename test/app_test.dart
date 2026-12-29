import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:smart_maitrin/device/photos.dart';
import 'package:smart_maitrin/device/place.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/app.dart';
import 'package:smart_maitrin/ui/services.dart';

import 'fake_server.dart';

class FakePlace implements Place {
  Fix? fix = Fix(lat: 19.0702, lng: 72.88, accuracy: 12, at: DateTime(2026, 12, 30));
  PlaceProblem problem = PlaceProblem.off;
  PlaceProblem? opened;
  @override
  Future<Fix> find() async => fix ?? (throw PlaceUnknown(problem));
  @override
  Future<void> openSettings(PlaceProblem p) async => opened = p;
}

class FakeCamera implements Camera {
  FakeCamera(this.dir);
  final Directory dir;
  int n = 0;
  String? waiting;
  @override
  Future<String?> take() async => (File('${dir.path}/c${n++}.jpg')..writeAsBytesSync([1, 2, 3])).path;
  @override
  Future<String?> lost() async => waiting;
}

void main() {
  late FakeServer server;
  late LocalDb db;
  late Services s;
  late FakePlace place;
  late FakeCamera camera;
  late Directory dir;
  final links = <Uri>[];

  Future<void> begin(WidgetTester w, {bool signedIn = true, Lang lang = Lang.en, double text = 1, Size size = const Size(360, 740)}) async {
    w.view.physicalSize = size;
    w.view.devicePixelRatio = 1;
    w.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(w.view.reset);
    addTearDown(w.platformDispatcher.clearAllTestValues);
    var n = 0;
    await w.runAsync(() async {
      server = FakeServer();
      db = await memoryDb();
      dir = Directory.systemTemp.createTempSync();
      final api = server.api();
      final sync = Sync(api: api, db: db);
      place = FakePlace();
      camera = FakeCamera(dir);
      links.clear();
      s = Services(
          api: api, db: db, sync: sync, t: Texts(lang), place: place, camera: camera, phoneName: 'Redmi', appVersion: '1',
          newId: () => '00000000-0000-4000-8000-${'${n++}'.padLeft(12, '0')}', now: () => DateTime(2026, 12, 30, 9),
          openLink: (u) async {
            links.add(u);
            return true;
          });
      if (signedIn) {
        await signIn(api);
        await sync.open();
        await sync.run();
      }
    });
    addTearDown(() async {
      s.sync.dispose();
      dir.deleteSync(recursive: true);
    });
    await w.pumpWidget(SmartMaitrinApp(s));
    await w.pumpAndSettle();
  }

  /// Lets the database and the files do their work, then draws.
  Future<void> settle(WidgetTester w) async {
    for (var i = 0; i < 4 || (s.sync.busy && i < 40); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await w.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> tap(WidgetTester w, String key) async {
    final f = find.byKey(Key(key));
    await w.ensureVisible(f);
    await w.pump();
    await w.tap(f);
    await settle(w);
  }

  Future<void> write(WidgetTester w, String key, String text) async {
    await w.ensureVisible(find.byKey(Key(key)));
    await w.enterText(find.byKey(Key(key)), text);
    await settle(w);
  }

  Future<void> toStop(WidgetTester w, int id) async {
    await tap(w, 'trip-5');
    if (find.byKey(const Key('start')).evaluate().isNotEmpty) await tap(w, 'start');
    await tap(w, 'stop-$id');
  }

  testWidgets('signs in and shows the trips', (w) async {
    await begin(w, signedIn: false, lang: Lang.mr);
    await tap(w, 'sign-in');
    expect(find.text('१० अंकी मोबाइल नंबर टाका'), findsOneWidget);
    await write(w, 'mobile', '9833300001');
    await write(w, 'pin', '482915');
    await tap(w, 'sign-in');
    expect(find.text('माझ्या फेऱ्या'), findsOneWidget);
    expect(find.text('30-12-2026'), findsOneWidget);
    expect(find.text('2 पैकी 0 शाळा पूर्ण'), findsOneWidget);
  });

  testWidgets('signing in without network says so', (w) async {
    await begin(w, signedIn: false);
    server.online = false;
    await write(w, 'mobile', '9833300001');
    await write(w, 'pin', '482915');
    await tap(w, 'sign-in');
    expect(find.text('No network. Signing in needs the network.'), findsOneWidget);
  });

  testWidgets('starts the trip and delivers pads', (w) async {
    await begin(w);
    await toStop(w, 11);
    expect(server.departed, isTrue);
    expect(server.startBody!['takenAt'], DateTime(2026, 12, 30, 9).toUtc().toIso8601String());
    await tap(w, 'call');
    await tap(w, 'directions');
    expect(links.map((u) => u.scheme), ['tel', 'https']);
    await tap(w, 'give');
    await write(w, 'left', '0');
    await tap(w, 'take-photo');
    await tap(w, 'take-receipt');
    expect(find.text('At the school, 22 m away'), findsOneWidget);
    await tap(w, 'save');
    expect(server.forms.single, containsPair('givenPads', '80'));
    expect(server.forms.single, containsPair('mocked', 'false'));
    expect(find.text('80 pads given, 0 were left'), findsOneWidget);
    expect(find.byKey(const Key('give')), findsNothing);
  });

  testWidgets('delivers without network and says that it is not sent yet', (w) async {
    await begin(w);
    server.online = false;
    await toStop(w, 11);
    await tap(w, 'give');
    await write(w, 'left', '0');
    await tap(w, 'take-photo');
    await tap(w, 'take-receipt');
    await tap(w, 'save');
    expect(find.text('Not sent yet'), findsOneWidget);
    expect(find.text('No network. You can go on working.'), findsOneWidget);
    expect(find.text('80 pads given, 0 were left'), findsOneWidget);
    server.online = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.text('Not sent yet'), findsNothing);
    expect(server.forms, hasLength(1));
  });

  testWidgets('marks everything that is missing, and saves nothing', (w) async {
    await begin(w);
    await toStop(w, 11);
    place.fix = null;
    await tap(w, 'give');
    await write(w, 'given', '81');
    await tap(w, 'save');
    expect(find.text('Enter 0 to 80 pads'), findsOneWidget);
    expect(find.text('Enter the pads that are left, or 0'), findsOneWidget);
    expect(find.text('Take this photo'), findsNWidgets(2));
    expect(find.text('Location is off. Turn it on.'), findsOneWidget);
    await write(w, 'given', '79');
    expect(find.text('Enter whole packets of 8'), findsOneWidget);
    await write(w, 'given', '0');
    expect(find.textContaining('Nothing was given'), findsOneWidget);
    await write(w, 'left', '80');
    expect(find.textContaining('Nothing was given'), findsNothing);
    expect(find.byKey(const Key('take-receipt')), findsNothing);
    expect(s.sync.entries, isEmpty);
    place.fix = Fix(lat: 19.08, lng: 72.88, accuracy: 10, at: DateTime(2026));
    await tap(w, 'find');
    expect(find.textContaining('1112 m from the school'), findsOneWidget);
  });

  testWidgets('keeps what was filled in when the page is left', (w) async {
    await begin(w);
    await toStop(w, 11);
    await tap(w, 'give');
    await write(w, 'left', '16');
    await tap(w, 'take-photo');
    await w.tap(find.byType(BackButton));
    await settle(w);
    await tap(w, 'give');
    expect(find.text('16'), findsOneWidget);
    expect(find.text('Take again'), findsOneWidget);
  });

  testWidgets('goes on with the picture when Android ended the app at the camera', (w) async {
    await begin(w, signedIn: false);
    await w.runAsync(() async {
      camera.waiting = await camera.take();
      await signIn(s.api);
      await db.saveDraft('9833300001', Draft(stopId: 11, given: '72', left: '8', taking: 'photo'));
      await s.sync.open();
      await s.sync.run();
    });
    await settle(w);
    expect(find.text('72'), findsOneWidget);
    expect(find.text('Take again'), findsOneWidget);
  });

  testWidgets('says why a school was not served, and can still give pads later', (w) async {
    await begin(w, lang: Lang.hi);
    await toStop(w, 11);
    await tap(w, 'not-served');
    await tap(w, 'rOther');
    await tap(w, 'save-reason');
    expect(find.text('कारण कम से कम 3 अक्षरों में लिखें'), findsOneWidget);
    await tap(w, 'rClosed');
    expect(server.stops[11]!['reason'], 'School is closed');
    expect(find.text('स्कूल बंद है'), findsOneWidget);
    expect(find.byKey(const Key('give')), findsOneWidget);
    expect(find.byKey(const Key('not-served')), findsNothing);
  });

  testWidgets('a refused entry is shown with its reason, is filled in again and corrected', (w) async {
    await begin(w);
    await toStop(w, 11);
    await tap(w, 'give');
    await write(w, 'left', '8');
    await tap(w, 'take-photo');
    await tap(w, 'take-receipt');
    server.refuseWith = 'Something the app does not know';
    await tap(w, 'save');
    expect(find.textContaining('Something the app does not know'), findsOneWidget);
    server.refuseWith = null;
    await tap(w, 'give');
    expect(find.text('8'), findsOneWidget);
    expect(find.text('Take again'), findsNWidgets(2));
    await tap(w, 'save');
    expect(s.sync.entries, isEmpty);
    expect(server.forms, hasLength(1));
  });

  testWidgets('does not sign out while entries wait', (w) async {
    await begin(w);
    server.online = false;
    await tap(w, 'trip-5');
    await tap(w, 'start');
    await w.tap(find.byType(BackButton));
    await settle(w);
    await tap(w, 'menu');
    await w.tap(find.text('Sign out'));
    await settle(w);
    expect(s.api.person, isNotNull);
    server.online = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    await w.pump(const Duration(seconds: 5));
    await tap(w, 'menu');
    await w.tap(find.text('Sign out'));
    await settle(w);
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
  });

  testWidgets('asks for the PIN on every page when the sign-in has ended', (w) async {
    await begin(w);
    await toStop(w, 11);
    server.pinNeeded = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.textContaining('Your saved entries are kept'), findsOneWidget);
  });

  testWidgets('a trip that is not loaded cannot be started', (w) async {
    await begin(w);
    server.loaded = false;
    await w.runAsync(s.sync.run);
    await settle(w);
    await tap(w, 'trip-5');
    expect(find.textContaining('has not loaded the pads yet'), findsOneWidget);
    expect(find.byKey(const Key('start')), findsNothing);
  });

  for (final lang in Lang.values) {
    testWidgets('fits a small phone with the largest text: ${lang.label}', (w) async {
      await begin(w, lang: lang, text: 2, size: const Size(320, 568));
      server.online = false;
      await toStop(w, 11);
      await tap(w, 'not-served');
      await tap(w, 'rOther');
      await tap(w, 'rRoad');
      await w.pump(const Duration(seconds: 3)); // the message at the bottom goes
      await settle(w);
      await tap(w, 'give');
      await tap(w, 'save');
      expect(w.takeException(), isNull);
      await w.tap(find.byType(BackButton));
      await settle(w);
      expect(w.takeException(), isNull);
      server.online = true;
      await w.runAsync(s.sync.run);
      await settle(w);
    });
  }
}
