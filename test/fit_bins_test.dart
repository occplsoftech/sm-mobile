import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/device/receipt.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/label_paper.dart';

import 'bench.dart';
import 'fake_server.dart';

/// The dustbins of the hub's schools on the phone of a Maitrin.
void main() {
  Future<Bench> school(WidgetTester w) async {
    final b = Bench(w);
    await b.begin('MAITRIN');
    await b.tap('nav-me');
    await b.tap('fit-bins');
    await b.tap('school-27960000011');
    return b;
  }

  testWidgets('a driver has no page for dustbins', (w) async {
    final b = Bench(w);
    await b.begin('DRIVER');
    await b.tap('nav-me');
    b.has('stock');
    b.has('fit-bins', false);
  });

  testWidgets('lists the schools of the hub, and those where dustbins wait', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN');
    await b.tap('nav-me');
    await b.tap('fit-bins');
    b.sees('1 of 3 fitted');
    b.has('school-27960000012');
    await b.tap('show-waiting');
    b.has('school-27960000011');
    b.has('school-27960000012', false);
  });

  testWidgets('a dustbin is marked as fitted today, and gets a photo', (w) async {
    final b = await school(w);
    await b.tap('bin-31');
    await b.tap('fit');
    expect('${b.server.binCalls}', '[(fit, 31, {fittedOn: 2026-12-30, version: 1})]');
    b.sees('Fitted on 30-12-2026');
    b.has('fit', false);
    await b.tap('bin-photo');
    for (var n = 0; b.server.binCalls.length < 2 && n < 20; n++) {
      await b.settle(); // the file is read
    }
    expect(b.server.binCalls.last, ('photo', 31, null));
    b.sees('Photo saved');
    await b.back();
    b.sees('2 of 3 fitted');
  });

  testWidgets('a broken dustbin needs a note, and then cannot be marked as fitted', (w) async {
    final b = await school(w);
    await b.tap('bin-32');
    await b.tap('broken');
    await b.tap('bLid');
    expect('${b.server.binCalls.single}', '(broken, 32, {note: The lid is broken, version: 1})');
    b.sees('The lid is broken');
    b.sees('Your manager');
    b.has('fit', false);
    b.has('broken', false);
  });

  testWidgets('a new label is made with a reason', (w) async {
    final b = await school(w);
    await b.tap('bin-32');
    await b.tap('new-label');
    await b.tap('lTorn');
    expect('${b.server.binCalls.single}', '(label, 32, {reason: The label is torn, version: 1})');
    b.sees('Print the new label');
  });

  testWidgets('says what the server refuses, in words of the person', (w) async {
    final b = await school(w);
    await b.tap('bin-31');
    b.server.refuseWith = 'This dustbin is already marked as fitted.';
    b.server.refuseStatus = 409;
    await b.tap('fit');
    b.sees('This sanitary bin is already marked as fitted.');
  });

  testWidgets('the labels are shown, printed and sent, one picture each', (w) async {
    final b = await school(w);
    await b.tap('labels');
    b.sees('3 labels');
    for (final (i, button) in ['print', 'send-pdf'].indexed) {
      await b.tap(button);
      for (var n = 0; b.papers.length <= i && n < 20; n++) {
        await b.settle(); // the pictures are drawn
      }
    }
    expect(b.papers, [('Labels 27960000011', 3, true), ('Labels 27960000011', 3, false)]);
  });

  testWidgets('a label is checked by scanning: right, cancelled, unknown', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN');
    await b.tap('nav-me');
    await b.tap('fit-bins');
    await b.tap('check-label');
    b.has('camera');
    await b.read(labelText('AAAABBBB2222'));
    b.sees('School 11');
    b.sees('Sanitary Bin 1');
    b.has('camera', false);
    await b.tap('scan-next');
    await b.read(labelText('AAAABBBB9999'));
    b.sees('cancelled');
    await b.tap('scan-next');
    await b.read('hello');
    b.sees('not the label of a sanitary bin of your hub');
  });

  testWidgets('a camera that is not allowed is told', (w) async {
    final b = Bench(w);
    await b.begin('MAITRIN');
    await b.tap('nav-me');
    await b.tap('fit-bins');
    await b.tap('check-label');
    b.scanner.onFailed();
    await b.settle();
    b.sees('camera');
    b.has('scan-next');
  });

  testWidgets('the paper has the size of the labels of the portal, and twelve to a page', (w) async {
    await w.runAsync(() async {
      final png = await labelPng(const LabelPaper(school: 'जिल्हा परिषद शाळा', udise: '27960000011', washroom: 'मुलींचे', bin: 'कचरापेटी 1', code: 'AAAABBBB2222', grid: ['101', '010', '111']));
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
      final (_, pages) = await labelsPdf([for (var i = 0; i < 13; i++) png]);
      expect(pages, 2);
    });
  });

  for (final lang in Lang.values) {
    testWidgets('fits a small phone with the largest text: ${lang.label}', (w) async {
      final b = Bench(w);
      await b.begin('MAITRIN', lang: lang, text: 2, size: const Size(320, 568));
      await b.tap('nav-me');
      await b.tap('fit-bins');
      await b.tap('school-27960000011');
      await b.tap('labels');
      await b.back();
      await b.tap('bin-31');
      await b.back();
      await b.back();
      await b.tap('check-label');
      await b.read(labelText('AAAABBBB2222'));
      expect(w.takeException(), isNull);
    });
  }
}
