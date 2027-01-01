import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/api/api_client.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/app.dart';
import 'package:smart_maitrin/ui/services.dart';

import 'api_client_test.dart' show MemorySecrets;
import 'app_test.dart' show FakeCamera, FakePlace, FakeScanner, FakeSelfie, FakeTiles;
import 'fake_office.dart';
import 'fake_server.dart';

/// The counts on the first page of everyone, the lists behind them, and the tabs at the bottom.
void main() {
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  late FakeServer server;
  late FakeOffice office;
  late LocalDb db;
  late Services s;
  final now = DateTime(2026, 12, 30, 9);

  Future<void> settle(WidgetTester w) async {
    for (var i = 0; i < 4 || (s.sync.busy && i < 40); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await w.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> begin(WidgetTester w, String role, {Lang lang = Lang.en, double text = 1, Size size = const Size(360, 740), void Function(FakeServer)? set, void Function(FakeOffice)? desk}) async {
    w.view.physicalSize = size;
    w.view.devicePixelRatio = 1;
    w.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(w.view.reset);
    addTearDown(w.platformDispatcher.clearAllTestValues);
    late Directory dir;
    await w.runAsync(() async {
      server = FakeServer()..role = role;
      office = FakeOffice(role);
      set?.call(server);
      desk?.call(office);
      db = await memoryDb();
      dir = Directory.systemTemp.createTempSync();
      final api = const ['MANAGER', 'PRINCIPAL', 'SCHOOL_STAFF'].contains(role) ? ApiClient(base: 'http://x', web: office.client, secrets: MemorySecrets()) : server.api();
      var n = 0;
      s = Services(
          api: api, db: db, sync: Sync(api: api, db: db, now: () => now), t: Texts(lang), place: FakePlace(), camera: FakeCamera(dir), scanner: FakeScanner().view, selfie: FakeSelfie(FakeCamera(dir)).view,
          tiles: FakeTiles().view, phoneName: 'Redmi', appVersion: '1.6.0', newId: () => 'key-${n++}', now: () => now, labelsOut: (_, _, {required print}) async {}, receiptOut: (_, _, {required print}) async {}, openLink: (_) async => true);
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

  Finder k(String key) => find.byKey(Key(key));

  Future<void> tap(WidgetTester w, String key) async {
    await Scrollable.ensureVisible(w.element(k(key)), alignment: .5);
    await w.pump();
    await w.tap(k(key));
    await settle(w);
  }

  void shows(String key, String number, String label) {
    expect(find.descendant(of: k(key), matching: find.text(number)), findsOneWidget, reason: '$key $number');
    expect(find.descendant(of: k(key), matching: find.text(label)), findsOneWidget, reason: '$key $label');
  }

  /// Five schools with 80 pads each: one is done, one could not be served, three wait.
  void five(FakeServer f) {
    f.departed = true;
    f.stops.clear();
    f.stops.addAll({for (var n = 1; n <= 5; n++) 10 + n: {'status': n == 1 ? 'DELIVERED' : n == 3 ? 'NOT_SERVED' : 'WAITING'}});
  }

  Future<void> deliverOffline(WidgetTester w, int stop) async {
    server.online = false;
    await w.runAsync(() => s.sync.add(Entry(key: 'd$stop', mobile: '9833300001', kind: EntryKind.deliver, tripId: 5, stopId: stop, school: 'x', madeAt: now, body: {'givenPads': 80, 'leftPads': 0, 'plannedPads': 80, 'tripVersion': 1})));
    await settle(w);
  }

  group('driver', () {
    testWidgets('sees schools done and left, pads left and dustbins to take', (w) async {
      await begin(w, 'DRIVER', set: five);
      shows('count-done', '2', 'Schools done');
      shows('count-left', '3', 'Schools left');
      shows('count-pads', '240', 'Pads left');
      shows('count-bins', '2', 'Sanitary Bins to take');
      await deliverOffline(w, 12); // counted at once, before it is sent
      shows('count-done', '3', 'Schools done');
      shows('count-left', '2', 'Schools left');
      shows('count-pads', '160', 'Pads left');
    });

    testWidgets('a count opens its list, and the parts of the list can be changed', (w) async {
      await begin(w, 'DRIVER', set: five);
      await tap(w, 'count-left');
      expect(find.text('Schools left: 3'), findsOneWidget);
      for (final (key, there) in [('stop-11', false), ('stop-12', true), ('stop-13', false), ('stop-14', true), ('stop-15', true)]) {
        expect(k(key), there ? findsOneWidget : findsNothing, reason: key);
      }
      expect(find.text('240 pads'), findsOneWidget);
      expect(find.descendant(of: k('stop-12'), matching: find.text('Next')), findsOneWidget);
      await tap(w, 'show-done');
      expect(find.text('Schools done: 2'), findsOneWidget);
      expect(k('stop-11'), findsOneWidget);
      expect(k('stop-12'), findsNothing);
      await tap(w, 'show-all');
      expect(find.byWidgetPredicate((x) => '${x.key}'.contains("'stop-")), findsNWidgets(5));
      await tap(w, 'stop-14');
      expect(find.text('4. School 14'), findsOneWidget);
      expect(k('nav-today'), findsNothing); // one job at a time: no tabs on the pages behind
    });

    testWidgets('opens the dustbins of the waste work, and comes back', (w) async {
      await begin(w, 'DRIVER', set: five);
      await tap(w, 'count-bins');
      expect(k('job-7'), findsOneWidget);
      await tap(w, 'back');
      expect(k('count-bins'), findsOneWidget);
    });

    testWidgets('has five tabs, and the back key of the phone goes to the first one', (w) async {
      await begin(w, 'DRIVER', set: (f) {
        five(f);
        f.attends = true;
      });
      for (final (key, there) in [('nav-schools', 'show-all'), ('nav-map', 'tiles'), ('nav-attend', 'month-back'), ('nav-me', 'sign-out'), ('nav-today', 'count-done')]) {
        await tap(w, key);
        expect(k(there), findsOneWidget, reason: key);
      }
      await tap(w, 'nav-me');
      await w.binding.handlePopRoute();
      await settle(w);
      expect(k('count-done'), findsOneWidget);
    });

    testWidgets('the map of the tab belongs to the work that is left', (w) async {
      await begin(w, 'DRIVER', set: five);
      await tap(w, 'nav-map');
      expect(find.text('2 of 5 done'), findsOneWidget);
      server.stops.updateAll((_, v) => {...v, 'status': 'DELIVERED'});
      await w.runAsync(s.sync.run);
      await settle(w);
      expect(find.text('0 of 1 done'), findsOneWidget); // now the sanitary bins
    });
  });

  testWidgets('a Maitrin has no dustbins, and without a trip the counts are nought', (w) async {
    await begin(w, 'MAITRIN', set: (f) => f.tomorrow = true);
    shows('count-left', '0', 'Schools left');
    shows('count-pads', '0', 'Pads left');
    expect(k('count-bins'), findsNothing);
    expect(find.text('You have no trip today.'), findsOneWidget);
    await tap(w, 'nav-schools');
    expect(k('trip-5'), findsOneWidget); // the next one can be looked at
    await tap(w, 'nav-map');
    expect(find.text('You have no trip today.'), findsOneWidget);
    expect(k('nav-bins'), findsNothing);
  });

  testWidgets('nobody without attendance sees its tab', (w) async {
    await begin(w, 'MAITRIN');
    expect(k('nav-attend'), findsNothing);
    expect(k('nav-me'), findsOneWidget);
  });

  group('cleaner', () {
    testWidgets('sees dustbins done and left, bags and kilo', (w) async {
      await begin(w, 'CLEANER', set: (f) => f.bins[21] = {'result': 'COLLECTED', 'bags': 3, 'grams': 4200});
      shows('count-done', '1', 'Sanitary Bins done');
      shows('count-left', '1', 'Sanitary Bins left');
      shows('count-bags', '3', 'Bags taken');
      shows('count-kg', '4.2', 'Kilo taken');
      server.online = false;
      await w.runAsync(() => s.sync.add(Entry(key: 'b', mobile: '9833300001', kind: EntryKind.bin, tripId: 7, stopId: 22, madeAt: now, body: {'result': 'COLLECTED', 'bags': 2, 'grams': 800})));
      await settle(w);
      shows('count-left', '0', 'Sanitary Bins left');
      shows('count-bags', '5', 'Bags taken');
      shows('count-kg', '5', 'Kilo taken');
    });

    testWidgets('a count opens the dustbins', (w) async {
      await begin(w, 'CLEANER', set: (f) => f.bins[21] = {'result': 'COLLECTED', 'bags': 3, 'grams': 4200});
      await tap(w, 'count-kg');
      expect(find.text('3 bags, 4.2 kg'), findsOneWidget);
      await tap(w, 'job-7');
      expect(k('scan'), findsOneWidget);
    });
  });

  group('hub manager', () {
    testWidgets('sees schools, waste to give, stock, team and problems', (w) async {
      await begin(w, 'MANAGER', desk: (o) => o.attends = true);
      shows('count-trip', '2/4', 'Schools done today');
      shows('count-waste', '3', 'Waste jobs to give');
      shows('count-stock', '35,400', 'Pads in stock');
      shows('count-team', '3/4', 'Team present');
      expect(find.text('2 problems open'), findsOneWidget);
      await tap(w, 'count-trip');
      expect(find.text('6,520 pads on the vehicle now'), findsOneWidget);
      await tap(w, 'back');
      await tap(w, 'give');
      expect(k('request-1'), findsOneWidget);
      await tap(w, 'nav-stock');
      expect(find.text('Batch DEMO-1'), findsOneWidget);
      await tap(w, 'nav-today');
      await tap(w, 'count-team');
      expect(find.text('3 of 4 came'), findsOneWidget);
    });

    testWidgets('without attendance the team is counted; without problems none is red', (w) async {
      await begin(w, 'MANAGER', desk: (o) => o.openProblems = []);
      shows('count-team', '4', 'Team');
      expect(find.text('No open problems'), findsOneWidget);
      await tap(w, 'count-team');
      expect(k('member-31'), findsOneWidget);
    });

    testWidgets('a late trip is not counted as today, but named', (w) async {
      await begin(w, 'MANAGER', desk: (o) => o.tripDays = ['2026-12-29', '2026-12-30']);
      shows('count-trip', '2/4', 'Schools done today');
      expect(find.text('Late, 29-12-2026'), findsOneWidget);
    });

    testWidgets('two trips on one day are counted together and chosen from a list', (w) async {
      await begin(w, 'MANAGER', desk: (o) => o.tripDays = ['2026-12-30', '2026-12-30']);
      shows('count-trip', '4/8', 'Schools done today');
      await tap(w, 'count-trip');
      await tap(w, 'trip-6');
      expect(find.text('6,520 pads on the vehicle now'), findsOneWidget);
    });
  });

  group('school', () {
    testWidgets('sees pads of the month, dustbins, receipts and problems', (w) async {
      await begin(w, 'SCHOOL_STAFF', desk: (o) => o
        ..deliveries = [FakeOffice.delivery(4), FakeOffice.delivery(3, status: 'DIFFERENCE', confirmed: 3000), {...FakeOffice.delivery(2, status: 'CONFIRMED', confirmed: 3424), 'givenOn': '2026-11-28'}]
        ..problems = [{'id': 1, 'details': 'x', 'reportedAt': '2026-12-30T04:00:00Z', 'status': 'OPEN', 'closingNote': null}, {'id': 2, 'details': 'y', 'reportedAt': '2026-12-20T04:00:00Z', 'status': 'CLOSED', 'closingNote': 'ok'}]
        ..wasteWaiting = {...o.wasteWaiting!, 'bins': 3, 'answered': 1});
      shows('count-pads', '6,424', 'Pads this month'); // 3,424 just given and 3,000 confirmed
      shows('count-bins', '2', 'Sanitary Bins left');
      shows('count-receipts', '2', 'Receipts');
      shows('count-problems', '1', 'Problems open');
      await tap(w, 'count-receipts');
      expect(k('delivery-3'), findsOneWidget);
      await tap(w, 'nav-today');
      await tap(w, 'count-bins');
      expect(find.text('Santosh Kamble will come'), findsOneWidget);
      await tap(w, 'nav-today');
      await tap(w, 'count-problems');
      expect(k('pBinBroken'), findsOneWidget);
    });

    testWidgets('answers from the first page: all came, or fewer', (w) async {
      await begin(w, 'PRINCIPAL', desk: (o) => o.deliveries = [FakeOffice.delivery(3)]);
      await tap(w, 'fewer-came');
      expect(find.text('How many packets came?'), findsOneWidget);
      await tap(w, 'back');
      await tap(w, 'back');
      await tap(w, 'check');
      expect(office.sent, isEmpty); // it cannot be changed afterwards, so it is asked once more
      await tap(w, 'all-came');
      expect(office.sent.single.$2, {'pads': 3424, 'version': 4});
    });

    testWidgets('a report from the tab leaves an empty form behind', (w) async {
      await begin(w, 'PRINCIPAL');
      await tap(w, 'nav-problem');
      await tap(w, 'pBinBroken');
      await tap(w, 'send');
      expect(find.text('The hub has your report'), findsOneWidget);
      await tap(w, 'go-on');
      expect(k('nav-problem'), findsOneWidget);
      expect(w.widget<ButtonStyleButton>(find.descendant(of: k('send'), matching: find.bySubtype<ButtonStyleButton>(), matchRoot: true).first).enabled, isFalse);
      await tap(w, 'nav-today');
      shows('count-problems', '1', 'Problems open');
    });
  });

  testWidgets('the next person starts on the first tab', (w) async {
    await begin(w, 'PRINCIPAL');
    await tap(w, 'nav-me');
    await tap(w, 'sign-out');
    expect(k('sign-in'), findsOneWidget);
    expect(s.tab.value.$1, 'today');
  });

  testWidgets('changes the language on the page of the person', (w) async {
    await begin(w, 'CLEANER');
    await tap(w, 'nav-me');
    await w.tap(find.text('मराठी'));
    await settle(w);
    expect(find.text('हजेरी'), findsNothing);
    expect(find.text('आज'), findsOneWidget);
  });

  for (final lang in Lang.values) {
    for (final role in ['DRIVER', 'MAITRIN', 'CLEANER', 'MANAGER', 'PRINCIPAL']) {
      testWidgets('all tabs fit a small phone with the largest text: $role ${lang.name}', (w) async {
        await begin(w, role, lang: lang, text: 2, size: const Size(320, 568), set: (f) {
          five(f);
          f.attends = true;
        }, desk: (o) => o
          ..attends = true
          ..tripDays = ['2026-12-29', '2026-12-30']
          ..deliveries = [FakeOffice.delivery(4), FakeOffice.delivery(3, status: 'DIFFERENCE', confirmed: 3000)]);
        expect(w.takeException(), isNull);
        final tabs = [for (final e in find.byWidgetPredicate((x) => '${x.key}'.contains("'nav-")).evaluate()) (e.widget.key! as ValueKey<String>).value];
        expect(tabs, hasLength(5));
        for (final name in tabs) {
          await tap(w, name);
          expect(w.takeException(), isNull, reason: name);
        }
      });
    }
  }
}
