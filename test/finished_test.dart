import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/i18n/texts.dart';

import 'bench.dart';
import 'fake_server.dart';

/// What a driver or Maitrin can look at after the work, and how many cartons there are.
void main() {
  void done(FakeServer f) {
    f.departed = true;
    f.stops[11] = {'status': 'DELIVERED', 'givenPads': 80, 'leftPads': 0, 'deliveryNo': 'DL-1', 'deliveredAt': '2026-12-30T05:12:00Z'};
    f.stops[12] = {'status': 'NOT_SERVED', 'reason': 'School is closed'};
  }

  testWidgets('the card of the finished day opens what was done: schools, pads, time, route and vehicle', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN', set: done);
    await b.tap('day-done');
    for (final text in ['School 11', '80 pads given', TimeOfDay.fromDateTime(DateTime.utc(2026, 12, 30, 5, 12).toLocal()).minute.toString(), 'DL-1', 'School 12', 'School is closed', 'North route', 'MH01AB1234']) {
      b.sees(text);
    }
  });

  testWidgets('earlier trips come from the server page by page, and one opens', (w) async {
    final b = Bench(w);
    await b.begin('DRIVER', set: (f) {
      done(f);
      f.earlier = [for (var n = 1; n <= 25; n++) {...f.trip(), 'id': 100 + n, 'day': '2026-11-${'${n + 4}'.padLeft(2, '0')}', 'status': 'DONE', 'routeName': 'Route $n'}].reversed.toList();
    });
    await b.tap('nav-schools');
    await b.tap('history');
    b.sees('Route 25');
    b.has('past-105', false);
    await b.tap('more-trips');
    await b.tap('past-101');
    b.sees('Route 1');
    b.sees('School 11');
    b.sees('05-11-2026');
  });

  testWidgets('without network today is still there, and it says that earlier trips need the network', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN', set: done);
    b.server.online = false;
    await b.tap('nav-schools');
    await b.tap('history');
    b.sees('School 11');
    b.sees('Check the network');
    b.server.online = true;
    b.server.earlier = [{...b.server.trip(), 'id': 90, 'day': '2026-12-01'}];
    await b.tap('again');
    b.has('past-90');
  });

  testWidgets('an older server without the list of earlier trips is no error', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN', set: (f) {
      done(f);
      f.earlier = null;
    });
    await b.tap('day-done');
    b.sees('School 11');
    b.seesNot('Not found');
  });

  testWidgets('says the cartons of the next school, of a school and of the trip', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN');
    b.sees('4 cartons'); // the whole trip
    await b.tap('start');
    b.sees('2 cartons');
    await b.tap('go');
    b.sees('2 cartons');
    await b.back();
    await b.tap('nav-schools');
    await b.tap('trip-5');
    b.sees('4 cartons');
    await b.tap('stop-11');
    b.sees('2 cartons');
  });

  testWidgets('a trip the server no longer sends goes from the phone', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN');
    b.has('start');
    b.server.moved = true;
    await b.run();
    b.has('start', false);
    b.sees('You have no trip today');
    await b.tap('nav-schools');
    b.has('trip-5', false);
    final kept = await w.runAsync(() => b.db.trips('9833300001'));
    expect(kept!.$1.all, isEmpty);
  });

  for (final lang in Lang.values) {
    testWidgets('fits a small phone with the largest text: ${lang.label}', (w) async {
      final b = Bench(w);
      await b.begin('DRIVER', lang: lang, text: 2, size: const Size(320, 568), set: (f) {
        done(f);
        f.wasteGone = true;
        f.earlier = [{...f.trip(), 'id': 90, 'day': '2026-12-01'}];
      });
      await b.tap('day-done');
      await b.tap('past-90');
      expect(w.takeException(), isNull);
    });
  }
}
