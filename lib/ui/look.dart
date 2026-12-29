import 'package:flutter/material.dart';

/// The colours of the packet.
abstract final class Look {
  static const pink = Color(0xffd4006f), pinkDark = Color(0xffa80058), green = Color(0xff118040), yellow = Color(0xffffe500);
  static const ink = Color(0xff2b1220), quiet = Color(0xff6d4a5c), line = Color(0xffe9c6d7), page = Color(0xfffff6fa);
  static const greenSoft = Color(0xffe3f5e9), yellowSoft = Color(0xfffff6b8), pinkSoft = Color(0xffffe3f0);
  static const greenInk = Color(0xff0b5a2c), yellowInk = Color(0xff5c4600), pinkInk = Color(0xffa80058);

  static ThemeData theme() {
    final scheme = ColorScheme.fromSeed(seedColor: pink).copyWith(
        primary: pink, onPrimary: Colors.white, secondary: green, onSecondary: Colors.white, surface: Colors.white, onSurface: ink,
        onSurfaceVariant: quiet, error: const Color(0xffb3001b), outline: quiet, outlineVariant: line);
    const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12)));
    const big = Size.fromHeight(52), text = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
    return ThemeData(
        colorScheme: scheme, scaffoldBackgroundColor: page,
        appBarTheme: const AppBarTheme(backgroundColor: pink, foregroundColor: Colors.white, elevation: 0),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: big, shape: shape, textStyle: text)),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(minimumSize: big, shape: shape, textStyle: text, backgroundColor: Colors.white, side: const BorderSide(color: pink))),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: text)),
        inputDecorationTheme: const InputDecorationTheme(
            filled: true, fillColor: Colors.white, errorMaxLines: 4, helperMaxLines: 4,
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)))),
        cardTheme: const CardThemeData(
            color: Colors.white, elevation: 0, margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(side: BorderSide(color: line), borderRadius: BorderRadius.all(Radius.circular(16)))));
  }

  static final green52 = FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white);
}

enum Tone { good, watch, bad, plain }

(Color, Color) tones(Tone t) => switch (t) {
      Tone.good => (Look.greenSoft, Look.greenInk),
      Tone.watch => (Look.yellowSoft, Look.yellowInk),
      Tone.bad => (Look.pinkSoft, Look.pinkInk),
      Tone.plain => (const Color(0xfff4e9ee), Look.quiet),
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
