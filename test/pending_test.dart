import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/i18n/texts.dart';

import 'bench.dart';
import 'fake_server.dart';

/// Work that cannot be done: a whole trip, and what is left at the end of the day. And what is asked before the first dustbin.
void main() {
  Future<void> come(Bench b) async {
    await b.tap('come');
    await b.tap('mark');
    await b.tap('go-on');
  }

  group('unable to deliver', () {
    testWidgets('stands beside the start and saves every waiting school with the reason', (w) async {
      final b = Bench(w);
      await b.begin('DRIVER', set: (f) => f.wasteGone = true);
      await b.tap('unable');
      expect(b.server.log, isEmpty); // nothing without a reason
      await b.tap('rBreakdown');
      expect(b.server.log.where((l) => l.startsWith('not-served')), containsAll(['not-served 11', 'not-served 12']));
      expect([for (final x in b.server.stops.values) (x['status'], x['reason'])], [('NOT_SERVED', 'Vehicle broke down'), ('NOT_SERVED', 'Vehicle broke down')]);
      expect(b.s.sync.entries, isEmpty);
      b.has('start', false);
      b.has('unable', false);
    });

    testWidgets('leaves a school that is served already as it is, and works from the page of the trip', (w) async {
      final b = Bench(w);
      await b.begin('MAITRIN', set: (f) => f.stops[11] = {'status': 'DELIVERED', 'givenPads': 80});
      await b.tap('nav-schools');
      await b.tap('trip-5');
      await b.tap('unable');
      await b.tap('rOther');
      await b.write('reason', 'Flood');
      await b.tap('save-reason');
      expect(b.server.stops[11]!['status'], 'DELIVERED');
      expect(b.server.stops[12]!['reason'], 'Flood');
    });

    testWidgets('before the pads are loaded the hub is told once, and the phone asks no more', (w) async {
      final b = Bench(w);
      await b.begin('MAITRIN', set: (f) => f.loaded = false);
      await b.online(false);
      await b.tap('unable');
      await b.tap('rRoad');
      b.has('unable', false);
      expect(b.s.sync.unsent, 1);
      await b.online(true);
      expect(b.server.notStarted, ['Road is blocked']);
      expect(b.s.sync.entries, isEmpty);
      await b.run();
      b.has('unable', false);
      b.has('day-done');
      await b.tap('nav-schools');
      await b.tap('trip-5');
      b.sees('Road is blocked');
      // the hub loads it after all: it is work again
      b.server.loaded = true;
      await b.run();
      b.has('start');
    });

    testWidgets('the hub loaded it meanwhile: then every school is answered with the same reason', (w) async {
      final b = Bench(w);
      await b.begin('MAITRIN', set: (f) => f.loaded = false);
      await b.online(false);
      await b.tap('unable');
      await b.tap('rRoad');
      b.server.loaded = true;
      await b.online(true);
      await b.settle();
      expect([for (final x in b.server.stops.values) x['reason']], ['Road is blocked', 'Road is blocked']);
      expect(b.s.sync.entries, isEmpty);
    });
  });

  group('the end of the day', () {
    for (final (role, out) in [('MAITRIN', false), ('DRIVER', false), ('MAITRIN', true), ('DRIVER', true)]) {
      testWidgets('a $role sees the button on the first page while work is left, trip under way: $out', (w) async {
        final b = Bench(w);
        await b.begin(role, set: (f) => f
          ..attends = true
          ..departed = out);
        b.has('end', false); // the day has not begun
        await come(b);
        b.has('end');
        await b.tap('end');
        b.sees('School 11');
        expect(w.widget<FilledButton>(b.k('end-yes')).onPressed, isNull);
        await b.tap('why-all');
        await b.tap('rTime');
        await b.tap('end-yes');
        expect([for (final x in b.server.stops.values) (x['status'], x['reason'])], [('NOT_SERVED', 'No time left today'), ('NOT_SERVED', 'No time left today')]);
        expect(b.server.presses.last.$1, 'out');
      });
    }

    testWidgets('wants a reason for every school that is left, and saves them before the end, also without network', (w) async {
      final b = Bench(w);
      await b.begin('MAITRIN', set: (f) => f.attends = true);
      await come(b);
      await b.online(false);
      b.now = DateTime(2026, 12, 30, 17);
      await b.tap('nav-attend');
      await b.tap('end');
      b.sees('School 11');
      b.sees('School 12');
      expect(w.widget<FilledButton>(b.k('end-yes')).onPressed, isNull);
      await b.tap('why-stop-11');
      await b.tap('rClosed');
      expect(w.widget<FilledButton>(b.k('end-yes')).onPressed, isNull);
      await b.tap('why-stop-12');
      await b.tap('rTime');
      b.sees('No time left today');
      await b.tap('end-yes');
      expect([for (final e in b.s.sync.entries) e.kind], [EntryKind.notServed, EntryKind.notServed, EntryKind.leave]);
      b.server.log.clear();
      await b.online(true);
      final log = b.server.log;
      expect(log.last, 'attendance out');
      expect(log.where((l) => l.startsWith('not-served')).toSet(), {'not-served 11', 'not-served 12'});
      expect((b.server.stops[11]!['reason'], b.server.stops[12]!['reason']), ('School is closed', 'No time left today'));
      expect(b.s.sync.entries, isEmpty);
    });

    testWidgets('one reason can be given to all, and leaving the page ends nothing', (w) async {
      final b = Bench(w);
      await b.begin('CLEANER', set: (f) => f.attends = true);
      await come(b);
      await b.tap('nav-attend');
      await b.tap('end');
      b.sees('Sanitary Bin 1');
      await b.back();
      expect(b.server.presses, hasLength(1));
      await b.tap('end');
      await b.tap('why-all');
      await b.tap('rBreakdown');
      await b.tap('end-yes');
      expect([for (final f in b.server.forms) (f['result'], f['reason'], f['binId'])],
          [('NOT_COLLECTED', 'Vehicle broke down', '21'), ('NOT_COLLECTED', 'Vehicle broke down', '22')]);
      expect(b.server.presses.last.$1, 'out');
    });

    testWidgets('a trip that is not loaded counts as one thing', (w) async {
      final b = Bench(w);
      await b.begin('MAITRIN', set: (f) => f
        ..attends = true
        ..loaded = false);
      await come(b);
      await b.tap('nav-attend');
      await b.tap('end');
      b.has('why-stop-11', false);
      await b.tap('why-trip-5');
      await b.tap('rHub');
      await b.tap('end-yes');
      expect(b.server.notStarted, ['The hub did not load the pads']);
      expect(b.server.presses.last.$1, 'out');
    });

    testWidgets('waste that is due on a later day is not asked about', (w) async {
      final b = Bench(w);
      await b.begin('CLEANER', set: (f) => f
        ..attends = true
        ..due = '2027-01-02');
      await come(b);
      b.now = DateTime(2026, 12, 30, 17);
      await b.tap('nav-attend');
      await b.tap('end');
      b.has('why-all', false);
      await b.tap('end-yes');
      expect(b.server.presses.last.$1, 'out');
    });
  });

  group('gloves and mask', () {
    testWidgets('are confirmed before the scanner opens, once a day, and sent with every dustbin', (w) async {
      final b = Bench(w);
      await b.begin('CLEANER');
      await b.tap('go');
      b.has('camera', false);
      expect(w.widget<FilledButton>(b.k('safe-yes')).onPressed, isNull);
      await b.tap('gloves');
      expect(w.widget<FilledButton>(b.k('safe-yes')).onPressed, isNull);
      await b.tap('mask');
      await b.tap('safe-yes');
      b.has('camera');
      await b.read(labelText(codes[21]!));
      await b.tap('noWaste');
      await b.tap('next');
      await b.tap('save');
      expect((b.server.forms.single['gloves'], b.server.forms.single['mask']), ('true', 'true'));
      await b.tap('go-on'); // the next dustbin
      b.has('camera');
      await b.back();
      b.now = DateTime(2026, 12, 31, 9);
      await b.run();
      await b.tap('go');
      b.has('camera', false);
      b.has('gloves');
    });

    testWidgets('typing the code asks for them too', (w) async {
      final b = Bench(w);
      await b.begin('CLEANER');
      await b.tap('nav-bins');
      await b.tap('job-7');
      await b.tap('type');
      b.has('code', false);
      await b.tap('gloves');
      await b.tap('mask');
      await b.tap('safe-yes');
      b.has('code');
    });

    testWidgets('a dustbin that was not reached says nothing about them', (w) async {
      final b = Bench(w);
      await b.begin('CLEANER');
      await b.tap('nav-bins');
      await b.tap('job-7');
      await b.tap('missed-21');
      await b.tap('wClosed');
      expect(b.server.forms.single.containsKey('gloves'), isFalse);
    });
  });

  for (final lang in Lang.values) {
    testWidgets('fits a small phone with the largest text: ${lang.label}', (w) async {
      final b = Bench(w);
      await b.begin('DRIVER', lang: lang, text: 2, size: const Size(320, 568), set: (f) => f.attends = true);
      await come(b);
      await b.tap('nav-attend');
      await b.tap('end');
      await b.tap('why-all');
      await b.tap('rTime');
      expect(w.takeException(), isNull);
      await b.back();
      await b.tap('nav-today');
      await b.tap('count-bins');
      await b.tap('job-7');
      await b.tap('scan');
      await b.tap('mask');
      expect(w.takeException(), isNull);
    });
  }
}
