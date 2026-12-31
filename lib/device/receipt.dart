import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// The picture of a receipt on one A4 page. As a picture, because the PDF writer cannot join Marathi letters.
Future<Uint8List> receiptPdf(Uint8List png) {
  final doc = pw.Document(), picture = pw.MemoryImage(png);
  doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(40),
      build: (_) => pw.Align(alignment: pw.Alignment.topCenter, child: pw.Image(picture, width: 380, fit: pw.BoxFit.contain))));
  return doc.save();
}

/// Opens the phone's own page to print or to send it, WhatsApp and mail included.
Future<void> receiptOut(String name, Uint8List png, {required bool print}) async => _out(name, await receiptPdf(png), print: print);

Future<void> labelsOut(String name, List<Uint8List> pngs, {required bool print}) async => _out(name, (await labelsPdf(pngs)).$1, print: print);

/// Labels of 63.5 by 72 mm, as the portal prints them: three beside each other, four rows on an A4 page. And the number of pages.
Future<(Uint8List, int)> labelsPdf(List<Uint8List> pngs) async {
  const wide = 63.5 * PdfPageFormat.mm, high = 72 * PdfPageFormat.mm, across = 3, onPage = 12;
  final doc = pw.Document(), pages = (pngs.length / onPage).ceil();
  for (var p = 0; p < pages; p++) {
    final all = pngs.sublist(p * onPage, min(pngs.length, (p + 1) * onPage));
    doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.symmetric(horizontal: 9.75 * PdfPageFormat.mm, vertical: 4 * PdfPageFormat.mm),
        build: (_) => pw.Stack(children: [
              for (final (i, png) in all.indexed)
                pw.Positioned(left: i % across * wide, top: i ~/ across * high, child: pw.Image(pw.MemoryImage(png), width: wide, height: high, fit: pw.BoxFit.fill)),
            ])));
  }
  return (await doc.save(), pages);
}

Future<void> _out(String name, Uint8List pdf, {required bool print}) async {
  if (print) {
    await Printing.layoutPdf(onLayout: (_) => pdf, name: name, format: PdfPageFormat.a4);
  } else {
    await Printing.sharePdf(bytes: pdf, filename: '$name.pdf');
  }
}
