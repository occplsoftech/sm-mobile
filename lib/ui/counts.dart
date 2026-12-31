import 'package:flutter/material.dart';

import 'look.dart';

/// A number that can be read from a distance, on a colour that says what it is about. A touch opens what was counted.
class Count extends StatelessWidget {
  const Count({super.key, required this.color, required this.icon, required this.number, required this.label, this.onTap});
  final Color color;
  final IconData icon;
  final String number, label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _Coloured(
      color: color, onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Icon(icon, color: Colors.white, size: 34),
          if (onTap != null) const Icon(Icons.chevron_right, color: Colors.white, size: 26),
        ]),
        const SizedBox(height: 4),
        FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(number, style: const TextStyle(color: Colors.white, fontSize: 42, height: 1.2, fontWeight: FontWeight.w700))),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, height: 1.25, fontWeight: FontWeight.w700)),
      ]));
}

/// The same across the whole width, with a line of text.
class WideCount extends StatelessWidget {
  const WideCount({super.key, required this.color, required this.icon, required this.title, this.line, this.onTap});
  final Color color;
  final IconData icon;
  final String title;
  final String? line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _Coloured(
      color: color, onTap: onTap,
      child: Row(spacing: 14, children: [
        Icon(icon, color: Colors.white, size: 36),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 20, height: 1.3, fontWeight: FontWeight.w700)),
          if (line != null) Text(line!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15)),
        ])),
        if (onTap != null) const Icon(Icons.chevron_right, color: Colors.white, size: 26),
      ]));
}

class _Coloured extends StatelessWidget {
  const _Coloured({required this.color, required this.child, this.onTap});
  final Color color;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
      button: onTap != null,
      child: Material(
          color: color, borderRadius: Look.corners, clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.fromLTRB(16, 16, 12, 14), child: child))));
}

/// Two counts beside each other; one that is left over takes the whole width.
class Counts extends StatelessWidget {
  const Counts(this.all, {super.key});
  final List<Widget> all;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        for (var i = 0; i < all.length; i += 2)
          IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [for (final x in all.skip(i).take(2)) Expanded(child: x)])),
      ]);
}

/// The next thing: its picture, what it is, and the buttons for it.
class NextCard extends StatelessWidget {
  const NextCard({super.key, this.picture, this.over, this.tags = const [], required this.title, this.lines = const [], this.children = const [], this.onTap, this.titleSize = 21});
  final String? picture, over;
  final List<Widget> tags;
  final String title;
  final List<String> lines;
  final List<Widget> children;
  final VoidCallback? onTap;
  final double titleSize;

  @override
  Widget build(BuildContext context) => Material(
      color: Look.tile, shape: Look.frame, clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                Row(spacing: 14, children: [
                  if (picture != null) ExcludeSemantics(child: Image.asset(picture!, width: 56, height: 64, fit: BoxFit.contain)),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                    if (tags.isNotEmpty) Wrap(spacing: 6, runSpacing: 4, children: tags),
                    if (over != null) Text(over!, style: const TextStyle(fontSize: 16, color: Look.quiet)),
                    Text(title, style: TextStyle(fontSize: titleSize, height: 1.25, fontWeight: FontWeight.w700)),
                    for (final l in lines) Text(l, style: const TextStyle(fontSize: 16, color: Look.quiet)),
                  ])),
                  if (onTap != null) const Icon(Icons.chevron_right, color: Look.main),
                ]),
                ...children,
              ]))));
}

/// The parts of a list, with how many are in each. One is chosen.
class Parts extends StatelessWidget {
  const Parts(this.all, this.chosen, this.onTap, {super.key});

  /// Key, name and number of each part.
  final List<(String, String, int)> all;
  final String chosen;
  final void Function(String key) onTap;

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(color: Look.soft, borderRadius: Look.corners),
      child: Row(children: [
        for (final (key, name, n) in all)
          Expanded(
              child: Semantics(
                  button: true, selected: key == chosen,
                  child: Material(
                      color: key == chosen ? Look.main : Colors.transparent, borderRadius: BorderRadius.circular(16), clipBehavior: Clip.antiAlias,
                      child: InkWell(
                          key: Key(key), onTap: () => onTap(key),
                          child: Container(
                              height: 52, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('$name $n', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: key == chosen ? Colors.white : Look.ink)))))))),
      ]));
}

/// Lines of one list in one white card.
class Lines extends StatelessWidget {
  const Lines(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
      color: Look.tile, shape: Look.frame, clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, x) in children.indexed) ...[if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: Look.line), x],
      ]));
}

/// One line of it: a sign, a name, a few words, and how it stands. The state goes under the words when the text is large.
class ListLine extends StatelessWidget {
  const ListLine({super.key, required this.lead, required this.title, this.lines = const [], this.tags = const [], this.onTap});
  final Widget lead;
  final String title;
  final List<String> lines;
  final List<Widget> tags;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final beside = tags.length == 1 && MediaQuery.textScalerOf(context).scale(1) < 1.25;
    return InkWell(
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(spacing: 12, children: [
              lead,
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Text(title, style: const TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w700)),
                for (final l in lines) Text(l, style: const TextStyle(fontSize: 16, color: Look.quiet)),
                if (!beside && tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Wrap(spacing: 6, runSpacing: 4, children: tags)),
              ])),
              if (beside) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: tags.single),
            ])));
  }
}

/// A name and a big number under a list.
class Total extends StatelessWidget {
  const Total(this.name, this.value, {super.key});
  final String name, value;

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(color: Look.soft, borderRadius: Look.corners),
      child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
      ]));
}
