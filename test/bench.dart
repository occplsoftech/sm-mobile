import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/app.dart';
import 'package:smart_maitrin/ui/services.dart';

import 'app_test.dart' show FakeCamera, FakePlace, FakeScanner, FakeSelfie, FakeTiles;
import 'fake_server.dart';

/// The whole app of a driver, Maitrin or cleaner before a made-up server.
class Bench {
  Bench(this.w);
  final WidgetTester w;
  late FakeServer server;
  late LocalDb db;
  late Services s;
  final place = FakePlace();
  final scanner = FakeScanner();

  /// What was printed or sent: its name, the number of pictures, and whether it was printed.
  final List<(String, int, bool)> papers = [];
  DateTime now = DateTime(2026, 12, 30, 9);

  Future<void> begin(String role, {Lang lang = Lang.en, double text = 1, Size size = const Size(360, 740), void Function(FakeServer)? set}) async {
    w.view.physicalSize = size;
    w.view.devicePixelRatio = 1;
    w.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(w.view.reset);
    addTearDown(w.platformDispatcher.clearAllTestValues);
    late Directory dir;
    await w.runAsync(() async {
      server = FakeServer()..role = role;
      set?.call(server);
      db = await memoryDb();
      dir = Directory.systemTemp.createTempSync();
      final api = server.api();
      var n = 0;
      s = Services(
          api: api, db: db, sync: Sync(api: api, db: db, now: () => now), t: Texts(lang), place: place, camera: FakeCamera(dir), scanner: scanner.view, selfie: FakeSelfie(FakeCamera(dir)).view,
          tiles: FakeTiles().view, phoneName: 'Redmi', appVersion: '1', newId: () => 'key-${n++}', now: () => now, openLink: (_) async => true,
          receiptOut: (_, _, {required print}) async {}, labelsOut: (name, all, {required print}) async => papers.add((name, all.length, print)));
      await signIn(api);
      await s.sync.open();
      await s.sync.run();
    });
    addTearDown(() {
      s.sync.dispose();
      dir.deleteSync(recursive: true);
    });
    await w.pumpWidget(SmartMaitrinApp(s));
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 4 || (s.sync.busy && i < 40); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await w.pump(const Duration(milliseconds: 400));
    }
  }

  Finder k(String key) => find.byKey(Key(key));

  Future<void> tap(String key) async {
    await w.ensureVisible(k(key));
    await w.pump();
    await w.tap(k(key));
    await settle();
  }

  Future<void> write(String key, String text) async {
    await w.ensureVisible(k(key));
    await w.enterText(k(key), text);
    await settle();
  }

  Future<void> read(String text) async {
    scanner.onCode(text);
    await settle();
  }

  Future<void> back() async {
    await w.tap(find.byType(BackButton).last);
    await settle();
  }

  Future<void> run() async {
    await w.runAsync(s.sync.run);
    await settle();
  }

  Future<void> online(bool on) async {
    server.online = on;
    if (on) await run();
  }

  void sees(String text) => expect(find.textContaining(text, findRichText: true), findsWidgets, reason: text);
  void seesNot(String text) => expect(find.textContaining(text), findsNothing, reason: text);
  void has(String key, [bool there = true]) => expect(k(key), there ? findsOneWidget : findsNothing, reason: key);
}

/// A picture of one white point, for files of the server.
final onePoint = Uint8List.fromList(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII='));
