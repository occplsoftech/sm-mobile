import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:smart_maitrin/device/place.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/app.dart';
import 'package:smart_maitrin/ui/map_points.dart';
import 'package:smart_maitrin/ui/services.dart';

import 'app_test.dart' show FakeCamera, FakePlace, FakeScanner, FakeSelfie, FakeTiles;
import 'fake_server.dart';

void main() {
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  late FakeServer server;
  late Services s;
  late FakePlace place;
  late FakeTiles tiles;
  final links = <Uri>[];

  /// Five schools: the first is done, the third could not be served.
  void five(FakeServer f) {
    f.departed = true;
    f.hubLat = 19.05;
    f.hubLng = 72.86;
    f.stops.clear();
    f.stops.addAll({
      for (var n = 1; n <= 5; n++)
        10 + n: {'status': n == 1 ? 'DELIVERED' : n == 3 ? 'NOT_SERVED' : 'WAITING', 'lat': (1906 + n) / 100, 'lng': 72.87 + (n.isEven ? .02 : 0)},
    });
  }

  Future<void> settle(WidgetTester w) async {
    for (var i = 0; i < 4 || (s.sync.busy && i < 40); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await w.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> begin(WidgetTester w, {String role = 'DRIVER', Lang lang = Lang.en, double text = 1, Size size = const Size(360, 740), void Function(FakeServer)? set, bool offline = false}) async {
    w.view.physicalSize = size;
    w.view.devicePixelRatio = 1;
    w.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(w.view.reset);
    addTearDown(w.platformDispatcher.clearAllTestValues);
    links.clear();
    late Directory dir;
    await w.runAsync(() async {
      server = FakeServer()..role = role;
      (set ?? five)(server);
      final api = server.api(), db = await memoryDb();
      dir = Directory.systemTemp.createTempSync();
      place = FakePlace();
      tiles = FakeTiles();
      var n = 0;
      s = Services(
          api: api, db: db, sync: Sync(api: api, db: db), t: Texts(lang), place: place, camera: FakeCamera(dir), scanner: FakeScanner().view, selfie: FakeSelfie().view,
          tiles: tiles.view, phoneName: 'Redmi', appVersion: '1', newId: () => 'key-${n++}', now: () => DateTime(2026, 12, 30, 9), labelsOut: (_, _, {required print}) async {}, receiptOut: (_, _, {required print}) async {},
          openLink: (u) async {
            links.add(u);
            return true;
          });
      await signIn(api);
      await s.sync.open();
      await s.sync.run();
      server.online = !offline;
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

  Finder k(String key) => find.byKey(Key(key));

  testWidgets('shows the schools of the trip in order, and the next one with its way', (w) async {
    await begin(w);
    await tap(w, 'nav-map');
    tiles.onShown();
    for (var n = 1; n <= 5; n++) {
      expect(k('pin-$n'), findsOneWidget);
    }
    expect(find.text('2 of 5 done'), findsOneWidget);
    expect(find.text('H'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.text('Next school'), findsOneWidget);
    expect(find.text('School 12'), findsOneWidget);
    expect(k('call'), findsNothing);
    await tap(w, 'directions');
    expect(links.single.queryParameters['destination'], '19.08,72.89');
    final lines = w.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines;
    expect(lines, hasLength(5));
    await w.pump(const Duration(seconds: 30));
    expect(k('tiles'), findsOneWidget, reason: 'the map came, so it stays');
  });

  testWidgets('a touched pin shows that school, and opens it', (w) async {
    await begin(w);
    await tap(w, 'nav-map');
    tiles.onShown();
    await tap(w, 'pin-4');
    expect(find.text('School 14'), findsOneWidget);
    expect(find.text('To do'), findsOneWidget);
    expect(find.text('80 pads, 10 packets'), findsOneWidget);
    await tap(w, 'call');
    expect(links.single, Uri(scheme: 'tel', path: '9820000001'));
    await tap(w, 'directions');
    expect(links.last.queryParameters['destination'], '19.1,72.89');
    await tap(w, 'pin-1');
    expect(find.text('Delivered'), findsOneWidget);
    await tap(w, 'open-school');
    expect(find.text('1. School 11'), findsOneWidget);
  });

  testWidgets('without a hub place, as from an older server, it draws the rest', (w) async {
    await begin(w, set: (f) {
      five(f);
      f.hubLat = f.hubLng = null;
    });
    await tap(w, 'nav-map');
    expect(find.text('H'), findsNothing);
    expect(k('pin-5'), findsOneWidget);
    expect(w.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines, hasLength(4));
    await w.pump(const Duration(seconds: 26));
  });

  testWidgets('without network the schools are a list with their distance, and the map can be opened again', (w) async {
    await begin(w, offline: true);
    await tap(w, 'nav-map');
    tiles.onFailed();
    await settle(w);
    expect(find.textContaining('the map cannot be shown'), findsOneWidget);
    expect(k('tiles'), findsNothing);
    expect(k('school-5'), findsOneWidget);
    expect(find.textContaining('Straight distance'), findsNWidgets(5));
    server.online = true;
    await tap(w, 'map-again');
    expect(k('tiles'), findsOneWidget);
    tiles.onShown();
    tiles.onFailed();
    await settle(w);
    expect(k('tiles'), findsOneWidget, reason: 'one missing piece does no harm');
  });

  testWidgets('a map that never comes gives way to the list', (w) async {
    await begin(w);
    await tap(w, 'nav-map');
    expect(k('tiles'), findsOneWidget);
    await w.pump(const Duration(seconds: 26));
    expect(find.textContaining('The network is slow'), findsOneWidget);
    await tap(w, 'school-2');
    expect(find.text('2. School 12'), findsOneWidget);
  });

  testWidgets('a school without a place is named under the map', (w) async {
    await begin(w, set: (f) {
      five(f);
      f.stops[14]!['lat'] = null;
    });
    await tap(w, 'nav-map');
    tiles.onShown();
    expect(k('pin-4'), findsNothing);
    expect(k('school-4'), findsOneWidget);
    await tap(w, 'school-4');
    expect(find.text('4. School 14'), findsOneWidget);
  });

  testWidgets('when no school has a place there is only the list', (w) async {
    await begin(w, set: (f) {
      five(f);
      for (final x in f.stops.values) {
        x['lat'] = null;
      }
    });
    await tap(w, 'nav-map');
    expect(find.textContaining('so there is no map'), findsOneWidget);
    expect(k('school-1'), findsOneWidget);
    expect(k('map-again'), findsNothing);
    await w.pump(const Duration(seconds: 26));
  });

  testWidgets('follows the phone while the page is open and seen, and not after', (w) async {
    await begin(w);
    expect(place.moves.hasListener, isFalse);
    await tap(w, 'nav-map');
    tiles.onShown();
    expect(place.moves.hasListener, isTrue);
    expect(k('me'), findsOneWidget);
    place.moves.add(Fix(lat: 19.08, lng: 72.88, accuracy: 8, at: DateTime(2026, 12, 30)));
    await settle(w);
    expect(find.text('Straight distance 1.05 km'), findsOneWidget);
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      w.binding.handleAppLifecycleStateChanged(x);
    }
    await settle(w);
    expect(place.moves.hasListener, isFalse);
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      w.binding.handleAppLifecycleStateChanged(x);
    }
    await settle(w);
    expect(place.moves.hasListener, isTrue);
    await tap(w, 'to-me');
    await tap(w, 'nav-today');
    expect(place.moves.hasListener, isFalse);
  });

  testWidgets('the map works without the place of the phone, and says how to turn it on', (w) async {
    await begin(w);
    place.fix = null;
    await tap(w, 'nav-map');
    tiles.onShown();
    expect(k('me'), findsNothing);
    expect(k('pin-2'), findsOneWidget);
    expect(find.textContaining('Straight distance'), findsNothing);
    await w.tap(find.text('Open settings'));
    expect(place.opened, PlaceProblem.off);
    place.moves.addError('off');
  });

  testWidgets('schools in one building can each be touched', (w) async {
    await begin(w, set: (f) {
      five(f);
      f.stops[14]!.addAll({'lat': 19.08, 'lng': 72.89});
    });
    await tap(w, 'nav-map');
    tiles.onShown();
    await tap(w, 'pin-4');
    expect(find.text('School 14'), findsOneWidget);
    await tap(w, 'pin-2');
    expect(find.text('School 12'), findsOneWidget);
  });

  testWidgets('a cleaner sees the schools with waste', (w) async {
    await begin(w, role: 'CLEANER', set: (_) {});
    await tap(w, 'nav-map');
    tiles.onShown();
    expect(find.text('0 of 1 done'), findsOneWidget);
    await tap(w, 'pin-1');
    await tap(w, 'open-school');
    expect(k('scan'), findsOneWidget);
  });

  testWidgets('says that all is done', (w) async {
    await begin(w, set: (f) {
      five(f);
      for (final x in f.stops.values) {
        x['status'] = 'DELIVERED';
      }
    });
    await tap(w, 'nav-schools');
    await tap(w, 'trip-5');
    await tap(w, 'map');
    tiles.onShown();
    expect(find.text('5 of 5 done'), findsOneWidget);
    expect(find.textContaining('Go back to the hub'), findsOneWidget);
  });

  for (final lang in Lang.values) {
    testWidgets('fits a small phone with the largest text: ${lang.label}', (w) async {
      await begin(w, lang: lang, text: 2, size: const Size(320, 568), set: (f) {
        five(f);
        f.stops[15]!['lat'] = null;
      });
      place.fix = null;
      await tap(w, 'nav-map');
      tiles.onShown();
      await tap(w, 'pin-2'); // on so small a map the next school may cover others until one zooms in
      expect(w.takeException(), isNull);
      await tap(w, 'nav-today');
      place.fix = FakePlace().fix;
      await tap(w, 'nav-map');
      tiles.onFailed();
      await settle(w);
      expect(w.takeException(), isNull);
    });
  }

  test('writes distances shortly', () {
    final t = Texts(Lang.mr);
    expect(farText(t, 452), '450 मी');
    expect(farText(t, 996), '1.00 किमी');
    expect(farText(t, 1640), '1.64 किमी');
    expect(farText(Texts(Lang.en), 115760), '115.76 km');
    expect(farText(t, 22, step: 1), '22 मी');
  });

  test('lines behind are those that lead to a finished school', () {
    MapPoint p(int n, PointState s, {bool placed = true}) => MapPoint(no: n, name: '$n', state: s, lat: placed ? n.toDouble() : null, lng: 0);
    final (behind, ahead) = mapLines((0, 0), [p(1, PointState.done), p(2, PointState.waiting, placed: false), p(3, PointState.next), p(4, PointState.waiting)]);
    expect(behind, [[(0.0, 0.0), (1.0, 0.0)]]);
    expect(ahead, [[(1.0, 0.0), (3.0, 0.0)], [(3.0, 0.0), (4.0, 0.0)]]);
    final (none, neither) = mapLines(null, [p(1, PointState.next)]);
    expect([...none, ...neither], isEmpty);
  });
}
