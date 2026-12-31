import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'look.dart';
import 'services.dart';

/// One of the tabs at the bottom. [page] gets the part of its list that was asked for, if any.
class TabPage {
  const TabPage(this.name, this.icon, this.label, this.page);
  final String name, label;
  final IconData icon;
  final Widget Function(String? show) page;
}

/// Tells a page that it stands in a tab: there is nothing to go back to.
class InTab extends InheritedWidget {
  const InTab({super.key, required super.child});
  static bool of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<InTab>() != null;

  @override
  bool updateShouldNotify(InTab old) => false;
}

/// The first page of everyone: one tab is open, the others wait at the bottom. Only the open one lives, so that the map looks
/// for the phone's place no longer than it is seen. Pages for one job open above it, without tabs.
class TabShell extends StatelessWidget {
  const TabShell(this.tabs, {super.key});
  final List<TabPage> tabs;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ValueListenableBuilder(
        valueListenable: s.tab,
        builder: (c, at, _) {
          final now = tabs.where((x) => x.name == at.$1).firstOrNull ?? tabs.first;
          return PopScope(
              canPop: now == tabs.first,
              onPopInvokedWithResult: (left, _) {
                if (!left) s.go(tabs.first.name);
              },
              child: AnnotatedRegion(
                  value: SystemUiOverlayStyle.dark,
                  child: Scaffold(
                      body: InTab(child: KeyedSubtree(key: ValueKey((now.name, at.$2)), child: now.page(at.$2))),
                      bottomNavigationBar: _Bar(tabs, now))));
        });
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.tabs, this.now);
  final List<TabPage> tabs;
  final TabPage now;

  @override
  Widget build(BuildContext context) => Material(
      color: Colors.white,
      shape: const Border(top: BorderSide(color: Look.line)),
      child: SafeArea(
          top: false,
          child: Row(children: [for (final x in tabs) Expanded(child: _button(context, x, x == now))])));

  Widget _button(BuildContext c, TabPage x, bool on) {
    final ink = on ? Look.main : Look.quiet;
    return Semantics(
        button: true, selected: on,
        child: InkResponse(
            key: Key('nav-${x.name}'), containedInkWell: true, highlightShape: BoxShape.rectangle,
            onTap: on ? null : () => Services.of(c).go(x.name),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
                  Container(
                      width: 56, height: 32,
                      decoration: BoxDecoration(color: on ? Look.soft : null, borderRadius: BorderRadius.circular(16)),
                      child: Icon(x.icon, color: ink, size: 26)),
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(x.label, maxLines: 1, textScaler: MediaQuery.textScalerOf(c).clamp(maxScaleFactor: 1.3),
                          style: TextStyle(fontSize: 13, color: ink, fontWeight: on ? FontWeight.w700 : FontWeight.w600))),
                ]))));
  }
}
