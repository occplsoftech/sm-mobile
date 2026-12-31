import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The label of a dustbin as it is printed: 63.5 by 72 mm, in tenths of a millimetre. Drawn, not written into the PDF, so that Marathi looks right.
class LabelPaper extends CustomPainter {
  const LabelPaper({required this.school, required this.udise, required this.washroom, required this.bin, required this.code, required this.grid});
  final String school, udise, washroom, bin, code;

  /// The QR code: a row of 1 (black) and 0 each.
  final List<String> grid;

  static const size = Size(635, 720);
  static const _side = 390.0, _top = 45.0;

  @override
  void paint(Canvas canvas, Size on) {
    canvas.scale(on.width / size.width, on.height / size.height);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final black = Path(), one = _side / grid.length, left = (size.width - _side) / 2;
    for (final (y, row) in grid.indexed) {
      for (var x = 0; x < row.length; x++) {
        if (row[x] == '1') black.addRect(Rect.fromLTRB(left + x * one, _top + y * one, left + (x + 1) * one, _top + (y + 1) * one));
      }
    }
    canvas.drawPath(black, Paint()..isAntiAlias = false);
    var y = _top + _side + 24;
    void line(String text, double high, {bool bold = false, int lines = 1}) {
      final p = TextPainter(
          text: TextSpan(text: text, style: TextStyle(fontSize: high, height: 1.18, color: Colors.black, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
          textAlign: TextAlign.center, textDirection: TextDirection.ltr, maxLines: lines, ellipsis: '…')
        ..layout(minWidth: size.width - 40, maxWidth: size.width - 40);
      p.paint(canvas, Offset(20, y));
      y += p.height;
      p.dispose();
    }

    line(school, 29, bold: true, lines: 2);
    line('UDISE $udise', 26);
    line(washroom, 26, lines: 2);
    line(bin, 26);
    line([for (var i = 0; i < code.length; i += 4) code.substring(i, i + 4 > code.length ? code.length : i + 4)].join(' '), 28, bold: true);
  }

  @override
  bool shouldRepaint(LabelPaper old) => old.code != code || old.bin != bin;
}

/// Sharp enough for a printer: about 500 points to an inch.
Future<Uint8List> labelPng(LabelPaper paper) async {
  const wide = 1270, high = 1440;
  final into = ui.PictureRecorder();
  paper.paint(Canvas(into), Size(wide.toDouble(), high.toDouble()));
  final drawn = into.endRecording(), picture = await drawn.toImage(wide, high);
  final png = await picture.toByteData(format: ui.ImageByteFormat.png);
  drawn.dispose();
  picture.dispose();
  return png!.buffer.asUint8List();
}
