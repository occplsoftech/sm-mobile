import 'dart:async';

import 'package:flutter/material.dart';

import '../data/local_db.dart';
import '../data/sync.dart';
import '../device/place.dart';
import 'attend_page.dart';
import 'frame.dart';
import 'look.dart';
import 'services.dart';

/// In words that fit the person: a Maitrin is a woman, a driver or cleaner may be either.
String cameText(Services s) => s.t(s.api.person?.role == 'MAITRIN' ? 'aCameShe' : 'aCame');

/// Asks whether the person has come. [small]: they went on to their work without answering.
class AttendAsk extends StatelessWidget {
  const AttendAsk(this.work, {super.key, this.small = false});
  final WorkDay work;
  final bool small;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, state = work.told?.state, title = t(state == 'OFF' ? 'aAskOff' : state == 'LEAVE' ? 'aAskLeave' : 'aAsk');
        void come() => unawaited(open<void>(c, const ComePage()));
        if (small) return Note(title, Tone.watch, icon: Icons.schedule, action: cameText(s), onAction: come);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              decoration: BoxDecoration(color: Look.yellowSoft, borderRadius: BorderRadius.circular(32)),
              child: Column(spacing: 6, children: [
                const Icon(Icons.schedule, size: 46, color: Look.yellowInk),
                Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w700)),
                if (state != 'OFF' && state != 'LEAVE') Text(t('aStartsAt', s.sync.attend!.start), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Look.yellowInk)),
              ])),
          FilledButton.icon(
              key: const Key('come'), onPressed: come, style: Look.green52.copyWith(minimumSize: const WidgetStatePropertyAll(Size.fromHeight(92))),
              icon: Icon(s.sync.attend!.selfie ? Icons.photo_camera_outlined : Icons.check, size: 30), label: Text(cameText(s), style: const TextStyle(fontSize: 28))),
        ]);
      });
}

/// Since when the person is at work, and how long that is.
class AttendStrip extends StatelessWidget {
  const AttendStrip(this.work, {super.key});
  final WorkDay work;

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, start = work.start, end = work.end, long = start == null ? null : (end ?? s.now()).difference(start).inMinutes, photo = work.told?.photo;
        return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Look.greenSoft, borderRadius: BorderRadius.circular(26)),
            child: Row(spacing: 14, children: [
              photo == null ? const Dot(icon: Icons.check, back: Look.green, size: 52) : Face(photo, s.api.person?.name ?? '', size: 52),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(start != null && end != null ? t('aFromTo', timeText(start), timeText(end)) : start != null ? t('aCameAt', timeText(start)) : '${t('aEnd')} ${timeText(end!)}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Look.greenInk)),
                if (long != null && long >= 0) Text(t.hours(long), style: const TextStyle(fontSize: 16, color: Look.greenInk)),
              ])),
            ]));
      });
}

/// The end of the day. Asks once more when work is left or the day has only begun.
class EndButton extends StatefulWidget {
  const EndButton(this.work, {super.key, required this.big});
  final WorkDay work;

  /// Nothing else is left to do.
  final bool big;

  @override
  State<EndButton> createState() => _EndButtonState();
}

class _EndButtonState extends State<EndButton> {
  bool _saving = false;

  Future<void> _end(Services s) async {
    final at = s.now(), t = s.t, start = widget.work.start;
    if (!widget.big || start == null || at.difference(start).inHours < 3) {
      final yes = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(scrollable: true, content: Text(t('aEndAsk', timeText(at)), style: const TextStyle(fontSize: 19)), actions: [
                TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
                TextButton(key: const Key('end-yes'), onPressed: () => Navigator.pop(d, true), child: Text(t('aEnd'))),
              ]));
      if (yes != true || !mounted) return;
    }
    setState(() => _saving = true);
    final fix = await soon(s.place.find(), placeWait), entry = attendEntry(s, EntryKind.leave, at, fix);
    await s.sync.add(entry);
    if (!mounted) return;
    setState(() => _saving = false);
    unawaited(open<void>(context, AttendDonePage(entry)));
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t, again = widget.work.end != null, press = _saving ? null : () => _end(s);
    final icon = _saving ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3)) : const Icon(Icons.home_outlined, size: 28);
    final text = Text(t(_saving ? 'aEnding' : again ? 'aEndAgain' : 'aEnd'));
    if (again) return TextButton(key: const Key('end'), onPressed: press, child: text);
    return widget.big
        ? FilledButton.icon(key: const Key('end'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(84), textStyle: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700)), onPressed: press, icon: icon, label: text)
        : OutlinedButton.icon(key: const Key('end'), onPressed: press, icon: icon, label: text);
  }
}

/// The way to the own month, at the bottom of the first page.
class MyMonthRow extends StatelessWidget {
  const MyMonthRow({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context), t = s.t;
    return InkWell(
        key: const Key('my-month'),
        onTap: () => unawaited(open<void>(context, const MyMonthPage())),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
            child: Row(spacing: 8, children: [
              Expanded(flex: 3, child: Text(t('aMine'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              Expanded(flex: 2, child: Text(t.one('aMonths', s.now().month - 1), textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, color: Look.quiet))),
              const Icon(Icons.chevron_right, color: Look.quiet),
            ])));
  }
}

/// The selfie of a person in a circle; the first letter of the name while it is not there.
class Face extends StatelessWidget {
  const Face(this.file, this.name, {super.key, this.size = 46});
  final int? file;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = Dot.of(name, size: size);
    return file == null
        ? letter
        : FutureBuilder(
            future: Services.of(context).picture(file!),
            builder: (_, p) => p.data == null
                ? letter
                : ExcludeSemantics(
                    child: ClipOval(
                        child: Image.memory(p.data!, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 400, errorBuilder: (_, _, _) => letter))));
  }
}
