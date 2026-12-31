import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/i18n/texts.dart';

import 'bench.dart';

/// The stock on the phone of a driver or Maitrin.
void main() {
  Future<Bench> stock(WidgetTester w, {String role = 'MAITRIN', String state = 'TO_LOAD'}) async {
    final b = Bench(w);
    await b.begin(role, set: (f) => f
      ..tripState = state
      ..loaded = state != 'TO_LOAD');
    await b.tap('nav-me');
    await b.tap('stock');
    return b;
  }

  for (final role in ['MAITRIN', 'DRIVER']) {
    testWidgets('$role sees what the hub has, what comes, and the own trip', (w) async {
      final b = await stock(w, role: role);
      for (final text in ['Kurla School', '10,004', '1,250 packets', 'Batch B-1', 'Batch B-0', 'TR-2026-0004', '1,600 pads', 'North route']) {
        b.sees(text);
      }
    });
  }

  testWidgets('a cleaner has no stock', (w) async {
    final b = Bench(w);
    await b.begin('CLEANER');
    await b.tap('nav-me');
    b.has('stock', false);
    b.has('fit-bins', false);
  });

  testWidgets('pads that arrive are received, also fewer than were sent, but never more', (w) async {
    final b = await stock(w);
    await b.tap('transfer-4');
    await b.write('n-41', '1601');
    await b.tap('count-save');
    expect(b.server.received, isNull);
    b.sees('Enter 0 to 1,600');
    await b.write('n-41', '1500');
    b.sees('100 pads are missing');
    await b.tap('count-save');
    expect(b.server.received, {'version': 2, 'lines': [{'lineId': 41, 'pads': 1500}]});
    b.sees('Pads received');
    await b.tap('go-on');
    await b.tap('nav-me');
    await b.tap('stock');
    b.has('transfer-4', false);
  });

  testWidgets('the vehicle is loaded for the own trip, and then the trip can start', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN', set: (f) => f.loaded = false);
    await b.tap('to-load');
    await b.tap('trip-5');
    for (final text in ['School 11', '80 pads', '160 pads', '4 cartons', 'MH01AB1234']) {
      b.sees(text);
    }
    await b.tap('load');
    expect(b.server.loadBody, {'tripVersion': 3});
    await b.tap('go-on');
    b.has('start');
  });

  testWidgets('says why the vehicle cannot be loaded', (w) async {
    final b = await stock(w);
    b.server.refuseLoad = "Over the vehicle's 3 cartons by 1";
    await b.tap('trip-5');
    await b.tap('load');
    b.sees('The vehicle has room for 3 cartons. 1 too many.');
    b.has('load');
  });

  testWidgets('unused pads go back, batch by batch', (w) async {
    final b = await stock(w, state: 'TO_RETURN');
    await b.tap('trip-5');
    await b.write('n-8', '24');
    await b.tap('count-save');
    expect(b.server.returned, {'version': 6, 'lines': [{'batchId': 8, 'pads': 24}]});
    b.sees('Pads are back at the hub');
  });

  testWidgets('a trip on the way only shows what is on the vehicle', (w) async {
    final b = await stock(w, state: 'OUT');
    await b.tap('trip-5');
    b.sees('Batch B-1');
    b.sees('32 pads');
    b.has('count-save', false);
    b.has('load', false);
  });

  testWidgets('without network it says so and loads again', (w) async {
    final b = Bench(w);
    await b.begin('DRIVER');
    b.server.online = false;
    await b.tap('nav-me');
    await b.tap('stock');
    b.sees('Check the network');
    b.server.online = true;
    await b.tap('again');
    b.sees('10,004');
  });

  for (final lang in Lang.values) {
    testWidgets('fits a small phone with the largest text: ${lang.label}', (w) async {
      final b = Bench(w);
      await b.begin('MAITRIN', lang: lang, text: 2, size: const Size(320, 568), set: (f) => f.loaded = false);
      await b.tap('to-load');
      await b.tap('trip-5');
      await b.back();
      await b.tap('transfer-4');
      expect(w.takeException(), isNull);
    });
  }
}
