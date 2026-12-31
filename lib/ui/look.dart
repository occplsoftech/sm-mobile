import 'package:flutter/material.dart';

/// Dark blue is what one touches. A strong colour always means the same: green is done, orange is left, blue is pads and bags, red is a problem.
abstract final class Look {
  static const main = Color(0xff1c2b4a), soft = Color(0xffe8ebf2);
  static const green = Color(0xff1f7a36), orange = Color(0xffa84a00), blue = Color(0xff155f9e), red = Color(0xffb3261e), purple = Color(0xff5a2ca0);
  static const ink = Color(0xff172033), quiet = Color(0xff535d70), line = Color(0xffdde1ea), page = Color(0xfff5f6f9), tile = Colors.white, dark = Color(0xff12161f);
  static const greenSoft = Color(0xffe0f2e4), yellowSoft = Color(0xfffff0c9), badSoft = Color(0xfffde4de);
  static const greenInk = Color(0xff17602a), yellowInk = Color(0xff6b4700), badInk = Color(0xffa5311a);

  /// Only for what must be seen on a photo or a map: the frame of the scanner, the touched school.
  static const yellow = Color(0xffffe500);

  static const corners = BorderRadius.all(Radius.circular(20));
  static const frame = RoundedRectangleBorder(borderRadius: corners, side: BorderSide(color: line));

  /// A white card with a thin line, or one of a soft colour.
  static BoxDecoration box([Color? back]) =>
      BoxDecoration(color: back ?? tile, borderRadius: corners, border: Border.all(color: back ?? line));

  /// The one button of a page that is itself coloured.
  static final onColour = FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: main);

  static ThemeData theme() {
    final scheme = ColorScheme.fromSeed(seedColor: main).copyWith(
        primary: main, onPrimary: Colors.white, secondary: green, onSecondary: Colors.white, surface: Colors.white, onSurface: ink, secondaryContainer: main, onSecondaryContainer: Colors.white,
        onSurfaceVariant: quiet, error: red, outline: quiet, outlineVariant: line);
    const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20)));
    const big = Size.fromHeight(64), soft = Size.fromHeight(54), text = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);
    return ThemeData(
        colorScheme: scheme, scaffoldBackgroundColor: page,
        appBarTheme: const AppBarTheme(
            backgroundColor: page, foregroundColor: ink, elevation: 0, scrolledUnderElevation: 0, titleSpacing: 4,
            titleTextStyle: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w700)),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: big, shape: shape, textStyle: text.copyWith(fontSize: 20))),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
                minimumSize: soft, shape: shape, textStyle: text, backgroundColor: Colors.white, foregroundColor: main, side: const BorderSide(color: main, width: 1.5))),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: text)),
        inputDecorationTheme: const InputDecorationTheme(
            filled: true, fillColor: Colors.white, errorMaxLines: 4, helperMaxLines: 4,
            helperStyle: TextStyle(fontSize: 15, color: quiet), errorStyle: TextStyle(fontSize: 15),
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(20)))),
        cardTheme: const CardThemeData(
            color: tile, elevation: 0, margin: EdgeInsets.zero,
            shape: frame));
  }
}

enum Tone { good, watch, bad, plain }

(Color, Color) tones(Tone t) => switch (t) {
      Tone.good => (Look.greenSoft, Look.greenInk),
      Tone.watch => (Look.yellowSoft, Look.yellowInk),
      Tone.bad => (Look.badSoft, Look.badInk),
      Tone.plain => (Look.soft, Look.main),
    };

class Tag extends StatelessWidget {
  const Tag(this.text, this.tone, {super.key});
  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (back, ink) = tones(tone);
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(12)),
        child: Text(text, style: TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 14)));
  }
}

class Note extends StatelessWidget {
  const Note(this.text, this.tone, {super.key, this.icon, this.action, this.onAction});
  final String text;
  final Tone tone;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final (back, ink) = tones(tone);
    return Semantics(
        liveRegion: true,
        child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (icon != null) Padding(padding: const EdgeInsets.only(right: 10, top: 1), child: Icon(icon, color: ink, size: 22)),
                Expanded(child: Text(text, style: TextStyle(color: ink, fontSize: 16, height: 1.35))),
              ]),
              if (action != null)
                Align(alignment: Alignment.centerRight, child: TextButton(onPressed: onAction, child: Text(action!))),
            ])));
  }
}

/// A page with room at its sides that scrolls when the text is large.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.children, this.controller});
  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children)))));
}

class Lotus extends StatelessWidget {
  const Lotus({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: ClipOval(child: Image.asset('assets/lotus.png', width: size, height: size)));
}
