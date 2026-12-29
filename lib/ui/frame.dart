import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/waste.dart' show kgText;
import '../i18n/texts.dart';
import 'entries_page.dart';
import 'language.dart';
import 'look.dart';
import 'services.dart';

Future<T?> open<T>(BuildContext c, Widget page) => Navigator.of(c).push<T>(MaterialPageRoute<T>(builder: (_) => page));

/// 1,00,000 as it is written in India.
String num3(int n) => n < 1000 ? '$n' : '${'${n ~/ 1000}'.replaceAllMapped(RegExp(r'\B(?=(\d\d)+$)'), (_) => ',')},${'${n % 1000}'.padLeft(3, '0')}';

String bagsText(Texts t, int bags, int grams) => [bags == 1 ? t('bagLine') : t('bagsLine', bags), if (grams > 0) t('kgLine', kgText(grams))].join(', ');
String binsText(Texts t, int n) => n == 1 ? t('binLine') : t('binsLine', n);

const roleTexts = {'DRIVER': 'driver', 'CLEANER': 'cleaner', 'MAITRIN': 'maitrin', 'PRINCIPAL': 'principal', 'SCHOOL_STAFF': 'schoolStaff', 'MANAGER': 'manager'};

/// The first page of everyone: who is signed in, the menu, the work, and one line at the bottom.
class HomeFrame extends StatelessWidget {
  const HomeFrame({super.key, required this.name, required this.children, this.trailing, this.foot, this.entries = false});
  final String name;
  final List<Widget> children;
  final Widget? trailing, foot;

  /// Whether this person keeps entries on the phone.
  final bool entries;

  Future<void> _signOut(BuildContext c, Services s) async {
    if (s.sync.entries.isNotEmpty) return say(c, s.t('signOutWait'));
    await s.api.signOut();
    s.sync.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t;
    return AnnotatedRegion(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
            body: SafeArea(
                child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 4, 6),
              child: Row(children: [
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t('hello')}, ${t(roleTexts[s.api.person?.role] ?? 'maitrin')}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, color: Look.quiet)),
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
                ])),
                ?trailing,
                PopupMenuButton<VoidCallback>(key: const Key('menu'), onSelected: (f) => f(), itemBuilder: (_) => [
                      PopupMenuItem(value: () => showDialog<void>(context: context, builder: (_) => AlertDialog(title: Text(t('language')), content: const LanguageChoice())),
                          child: Text(t('language'))),
                      if (entries) PopupMenuItem(value: () => unawaited(open<void>(context, const EntriesPage())), child: Text(t('entries'))),
                      PopupMenuItem(value: () => _signOut(context, s), child: Text(t('signOut'))),
                    ]),
              ])),
          Expanded(
              child: RefreshIndicator(
                  onRefresh: s.sync.run,
                  child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                      child: Center(
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children)))))),
          ?foot,
        ]))));
  }
}

class Chip2 extends StatelessWidget {
  const Chip2(this.text, {super.key, this.back = Look.yellow});
  final String text;
  final Color back;

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Look.ink)));
}

/// The big card with the next thing. [late] chips are white.
class PinkCard extends StatelessWidget {
  const PinkCard({super.key, required this.chips, required this.title, required this.lines, this.picture = false, this.trailing, this.onTap, this.titleSize = 27});
  final List<(String, bool)> chips;
  final String title;
  final List<String> lines;
  final bool picture;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double titleSize;

  @override
  Widget build(BuildContext context) => Material(
      color: Look.pink,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(32),
      child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, picture ? 12 : 18),
                child: Row(spacing: 12, children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                    Wrap(spacing: 8, runSpacing: 6, children: [for (final (text, late) in chips) Chip2(text, back: late ? Colors.white : Look.yellow)]),
                    const SizedBox(height: 2),
                    Text(title, style: TextStyle(color: Colors.white, fontSize: titleSize, height: 1.25, fontWeight: FontWeight.w700)),
                    for (final l in lines) Text(l, style: const TextStyle(color: Colors.white, fontSize: 17)),
                  ])),
                  ?trailing,
                ])),
            if (picture) ExcludeSemantics(child: Image.asset('assets/school.png', fit: BoxFit.fitWidth)),
          ])));
}

/// How much of the work is done.
class Ring extends StatelessWidget {
  const Ring(this.done, this.all, this.label, {super.key, this.size = 58, this.color = Look.green, this.back = Look.greenSoft, this.ink = Look.ink});
  final int done, all;
  final String label;
  final double size;
  final Color color, back, ink;

  @override
  Widget build(BuildContext context) => Semantics(
      label: label,
      excludeSemantics: true,
      child: SizedBox.square(
          dimension: size,
          child: Stack(fit: StackFit.expand, children: [
            Padding(
                padding: const EdgeInsets.all(4),
                child: CircularProgressIndicator(value: all == 0 ? 0 : done / all, strokeWidth: size / 8, strokeCap: StrokeCap.round, color: color, backgroundColor: back)),
            Center(
                child: SizedBox(
                    width: size * .58,
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text('$done/$all', style: TextStyle(fontSize: size / 4, fontWeight: FontWeight.w700, color: ink))))),
          ])));
}

/// A page with one job: its content, and the buttons for it at the bottom.
class WorkPage extends StatelessWidget {
  const WorkPage({super.key, required this.title, required this.children, this.bottom = const [], this.onBack});
  final String title;
  final List<Widget> children, bottom;

  /// To the question before this one; null leaves the page.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (left, _) {
        if (!left) onBack?.call();
      },
      child: Scaffold(
          appBar: AppBar(leading: BackButton(key: const Key('back'), onPressed: onBack), title: Text(title)),
          body: SafeArea(
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(
                            child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children))),
                        if (bottom.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: bottom)),
                      ]))))));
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
          color: on == true ? Look.pinkSoft : Look.tile,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: on == true ? Look.pink : Look.tile, width: 3)),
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
                    else if (on == true) const Icon(Icons.check, color: Look.pink, size: 28)
                    else if (on == null && onTap != null) const Icon(Icons.chevron_right, color: Look.pinkInk),
                  ])))));
}

/// A round sign: an icon, a number, or the first letter of a name.
class Dot extends StatelessWidget {
  const Dot({super.key, this.icon, this.text, this.back = Look.pink, this.ink = Colors.white, this.size = 46});
  Dot.of(String name, {super.key, this.size = 46}) : icon = null, text = name.isEmpty ? '' : name.characters.first, back = Look.pink, ink = Colors.white;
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
                          key: const Key('go-on'), style: FilledButton.styleFrom(backgroundColor: Look.yellow, foregroundColor: Look.ink),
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
