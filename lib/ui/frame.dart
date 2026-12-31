import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/waste.dart' show kgText;
import '../config.dart';
import '../i18n/texts.dart';
import 'look.dart';
import 'services.dart';
import 'tabs.dart';

Future<T?> open<T>(BuildContext c, Widget page) => Navigator.of(c).push<T>(MaterialPageRoute<T>(builder: (_) => page));

/// 1,00,000 as it is written in India.
String num3(int n) => n < 1000 ? '$n' : '${'${n ~/ 1000}'.replaceAllMapped(RegExp(r'\B(?=(\d\d)+$)'), (_) => ',')},${'${n % 1000}'.padLeft(3, '0')}';

String bagsText(Texts t, int bags, int grams) => [bags == 1 ? t('bagLine') : t('bagsLine', bags), if (grams > 0) t('kgLine', kgText(grams))].join(', ');
String binsText(Texts t, int n) => n == 1 ? t('binLine') : t('binsLine', n);

/// 2 cartons; nothing from a server that does not tell it, and for a school that gets nothing.
String? cartonsText(Texts t, int? n) => n == null || n == 0 ? null : n == 1 ? t('carton1') : t('cartons', num3(n));

const roleTexts = {'DRIVER': 'driver', 'CLEANER': 'cleaner', 'MAITRIN': 'maitrin', 'PRINCIPAL': 'principal', 'SCHOOL_STAFF': 'schoolStaff', 'MANAGER': 'manager'};

/// The head of a page in a tab: a few quiet words, and what it is about.
class Head extends StatelessWidget {
  const Head(this.title, {super.key, this.over});
  final String title;
  final String? over;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (over != null) Text(over!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, color: Look.quiet)),
        Semantics(header: true, child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, height: 1.25, fontWeight: FontWeight.w700))),
      ]));
}

/// Hello, driver
String hello(Services s) => '${s.t('hello')}, ${s.t(roleTexts[s.api.person?.role] ?? 'maitrin')}';

/// Only in an app that is not for real work.
List<Widget> testNote(Services s) => [if (testServer) Text(s.t('testApp'), textAlign: TextAlign.center, style: const TextStyle(color: Look.quiet, fontSize: 14))];

/// A page with one job: its content, and the buttons for it at the bottom. In a tab it has a head instead of the way back.
class WorkPage extends StatelessWidget {
  const WorkPage({super.key, required this.title, this.over, required this.children, this.bottom = const [], this.onBack});
  final String title;

  /// A few words above the title; only in a tab.
  final String? over;
  final List<Widget> children, bottom;

  /// To the question before this one; null leaves the page.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final tab = InTab.of(context);
    // with large text the tabs and a button would leave a small phone no room for the list
    final under = tab && MediaQuery.textScalerOf(context).scale(1) > 1.4;
    Widget content = SingleChildScrollView(
        physics: tab ? const AlwaysScrollableScrollPhysics() : null,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [...children, if (under) ...bottom]));
    if (tab) content = RefreshIndicator(onRefresh: Services.of(context).sync.run, child: content);
    return PopScope(
        canPop: onBack == null,
        onPopInvokedWithResult: (left, _) {
          if (!left) onBack?.call();
        },
        child: Scaffold(
            appBar: tab ? null : AppBar(leading: BackButton(key: const Key('back'), onPressed: onBack), title: Text(title)),
            body: SafeArea(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (tab) Head(title, over: over),
                          Expanded(child: content),
                          if (bottom.isNotEmpty && !under)
                            Padding(
                                padding: EdgeInsets.fromLTRB(16, 4, 16, tab ? 12 : 16),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: bottom)),
                        ]))))));
  }
}

class Question extends StatelessWidget {
  const Question(this.text, {super.key, this.center = false});
  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) => Semantics(
      header: true,
      child: Text(text, textAlign: center ? TextAlign.center : null, style: const TextStyle(fontSize: 27, height: 1.3, fontWeight: FontWeight.w700)));
}

/// A line to tap: a sign, what it is, a few words, and a tick when it is chosen.
class PickTile extends StatelessWidget {
  const PickTile({super.key, required this.lead, required this.title, this.sub, this.onTap, this.on, this.trailing});
  final Widget lead;
  final String title;
  final String? sub;
  final VoidCallback? onTap;

  /// Chosen or not; null for a line that only opens a page.
  final bool? on;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
      button: onTap != null,
      selected: on,
      child: Material(
          color: on == true ? Look.soft : Look.tile,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: on == true ? Look.main : Look.line, width: on == true ? 2.5 : 1)),
          child: InkWell(
              onTap: onTap,
              child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: Row(spacing: 14, children: [
                    lead,
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w700)),
                      if (sub != null) Text(sub!, style: const TextStyle(fontSize: 15, color: Look.quiet)),
                    ])),
                    if (trailing != null) trailing!
                    else if (on == true) const Icon(Icons.check, color: Look.main, size: 28)
                    else if (on == null && onTap != null) const Icon(Icons.chevron_right, color: Look.main),
                  ])))));
}

/// A round sign: an icon, a number, or the first letter of a name.
class Dot extends StatelessWidget {
  const Dot({super.key, this.icon, this.text, this.back = Look.main, this.ink = Colors.white, this.size = 46});
  Dot.of(String name, {super.key, this.size = 46}) : icon = null, text = name.isEmpty ? '' : name.characters.first, back = Look.main, ink = Colors.white;
  final IconData? icon;
  final String? text;
  final Color back, ink;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CircleAvatar(
          radius: size / 2, backgroundColor: back,
          child: icon != null
              ? Icon(icon, color: ink, size: size * .55)
              : Text(text ?? '', textScaler: TextScaler.noScaling, style: TextStyle(color: ink, fontSize: size * .42, fontWeight: FontWeight.w700))));
}

/// A name and its value, with a thin line under it.
class Fact extends StatelessWidget {
  const Fact(this.name, this.value, {super.key});
  final String name, value;

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Look.line))),
      child: Row(spacing: 12, children: [
        Expanded(flex: 2, child: Text(name, style: const TextStyle(fontSize: 16, color: Look.quiet))),
        Expanded(flex: 3, child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
      ]));
}

/// Nothing arrived from the server on the last try: of when the page is.
class DeskState extends StatelessWidget {
  const DeskState({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (_, s) {
        final at = s.sync.fetchedAt;
        return s.sync.offline && at != null ? Note(s.t('offlineDesk', whenText(at)), Tone.watch, icon: Icons.cloud_off_outlined) : const SizedBox.shrink();
      });
}

/// The page after something was sent, with only the way home.
class OkPage extends StatelessWidget {
  const OkPage(this.title, this.line, {super.key});
  final String title, line;

  @override
  Widget build(BuildContext context) {
    const white = TextStyle(color: Colors.white, fontSize: 18);
    return AnnotatedRegion(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
            backgroundColor: Look.green,
            body: SafeArea(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(
                          child: Center(
                              child: SingleChildScrollView(
                                  child: Column(spacing: 14, children: [
                        const CircleAvatar(radius: 75, backgroundColor: Colors.white, child: Icon(Icons.check, size: 100, color: Look.green)),
                        Semantics(liveRegion: true, child: Text(title, textAlign: TextAlign.center, style: white.copyWith(fontSize: 32, fontWeight: FontWeight.w700))),
                        Text(line, textAlign: TextAlign.center, style: white),
                      ])))),
                      const SizedBox(height: 12),
                      FilledButton(
                          key: const Key('go-on'), style: Look.onColour,
                          onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst), child: Text(Services.of(context).t('ok'))),
                    ])))));
  }
}

/// For pages that send something at once: one request at a time, and the reason when it was not done.
mixin Sending<W extends StatefulWidget> on State<W> {
  bool busy = false;
  String? error;

  /// True when the server took it. What the pages show is loaded again in any case but no network: a refusal means it was old.
  Future<bool> send(Future<void> Function(ApiClient) work) async {
    final s = Services.of(context);
    if (busy) return false;
    setState(() {
      busy = true;
      error = null;
    });
    String? why;
    var again = true;
    try {
      await work(s.api);
    } on TryLater {
      why = s.t('noAnswer');
      again = false;
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      why = e.reason == staleAnswer ? s.t('sChangedNow') : s.t.answer(e.reason);
    }
    if (again) await s.sync.run();
    if (mounted) {
      setState(() {
        busy = false;
        error = why;
      });
    }
    return why == null;
  }

  List<Widget> get problem => [if (error != null) Note(error!, Tone.bad, icon: Icons.error_outline)];
}
