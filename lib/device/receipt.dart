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
Future<void> receiptOut(String name, Uint8List png, {required bool print}) async {
  final pdf = await receiptPdf(png);
  if (print) {
    await Printing.layoutPdf(onLayout: (_) => pdf, name: name, format: PdfPageFormat.a4);
  } else {
    await Printing.sharePdf(bytes: pdf, filename: '$name.pdf');
  }
}
