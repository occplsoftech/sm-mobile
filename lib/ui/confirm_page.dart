import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/desk.dart';
import 'frame.dart';
import 'look.dart';
import 'school_page.dart';
import 'services.dart';
import 'step_page.dart';

enum _Step { all, count, look }

/// The school says how many of the given pads it got: all with one press, or the packets that came.
class ConfirmPage extends StatefulWidget {
  const ConfirmPage(this.given, {super.key, this.fewer = false});
  final Given given;

  /// The school said already that fewer came.
  final bool fewer;

  @override
  State<ConfirmPage> createState() => _ConfirmPageState();
}

class _ConfirmPageState extends State<ConfirmPage> with Sending {
  late final _packets = TextEditingController(text: '${widget.given.packets}');
  late var _step = widget.fewer ? _Step.count : _Step.all;

  /// As the phone knows it now: after a refusal it was loaded again.
  Given get d => schoolDesk(Services.of(context))?.deliveries.where((x) => x.id == widget.given.id).firstOrNull ?? widget.given;

  /// Null while it is no number, or more than was given.
  int? get _count {
    final n = int.tryParse(_packets.text);
    return n == null || n > d.packets ? null : n;
  }

  @override
  void dispose() {
    _packets.dispose();
    super.dispose();
  }

  Future<void> _confirm(int pads) async {
    final done = await send((api) => api.post('/api/smart/my-school/deliveries/${d.id}/confirm', {'pads': pads, 'version': d.version}));
    if (!done || !mounted) return;
    final t = Services.of(context).t;
    unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => OkPage(t('thanks'), t(pads == d.pads ? 'thanksAll' : 'thanksFewer', num3(pads))))));
  }

  void _to(_Step s) => setState(() {
        _step = s;
        error = null;
      });

  void _by(int n) => setState(() => _packets.text = '${((_count ?? d.packets) + n).clamp(0, d.packets)}');

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).t, n = _count, pads = (n ?? 0) * d.perPacket, gone = d.packets - (n ?? d.packets);
    const mid = TextStyle(fontSize: 19, fontWeight: FontWeight.w700), quiet = TextStyle(fontSize: 16, color: Look.quiet);
    final missing = gone == 1 ? t('missingPacket', num3(d.perPacket)) : t('missingPackets', num3(gone), num3(gone * d.perPacket));
    Widget round(String key, IconData icon, int by, bool strong) => IconButton.filled(
        key: Key(key), tooltip: t(key), onPressed: () => _by(by), icon: Icon(icon, size: 34),
        style: IconButton.styleFrom(fixedSize: const Size.square(70), backgroundColor: strong ? Look.main : Look.soft, foregroundColor: strong ? Colors.white : Look.main));
    return switch (_step) {
      _Step.all => WorkPage(title: t('padsReceived'), bottom: [
          ...problem,
          FilledButton.icon(key: const Key('all-came'), onPressed: busy ? null : () => _confirm(d.pads), icon: const Icon(Icons.check, size: 28), label: Text(t('yesAll'))),
          OutlinedButton(key: const Key('fewer'), onPressed: busy ? null : () => _to(_Step.count), child: Text(t('noFewer'))),
        ], children: [
          Center(child: ExcludeSemantics(child: Image.asset('assets/pack.png', width: 140))),
          Column(children: [
            Text(t('given'), style: quiet),
            Text(t('pads', num3(d.pads)), textAlign: TextAlign.center, style: const TextStyle(fontSize: 44, height: 1.2, fontWeight: FontWeight.w700)),
            Text(t('packets', num3(d.packets)), style: mid),
          ]),
          Question(t('didYouGet'), center: true),
          Text(t('noChange'), textAlign: TextAlign.center, style: quiet),
        ]),
      _Step.count => WorkPage(title: t('fewerCame'), onBack: () => _to(_Step.all), bottom: [NextButton(n == null || gone == 0 ? null : () => _to(_Step.look))], children: [
          Question(t('howManyPackets'), center: true),
          const SizedBox(height: 8),
          Row(spacing: 8, children: [
            round('less', Icons.remove, -1, false),
            Expanded(
                child: TextField(
                    key: const Key('packets'), controller: _packets, onChanged: (_) => setState(() {}), textAlign: TextAlign.center, keyboardType: TextInputType.number,
                    maxLength: 5, inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(counterText: '', contentPadding: const EdgeInsets.symmetric(vertical: 8), semanticCounterText: t('howManyPackets')))),
            round('more', Icons.add, 1, true),
          ]),
          if (n == null) Note(t('atMostPackets', num3(d.packets)), Tone.bad) else Text(t('pads', num3(pads)), textAlign: TextAlign.center, style: mid),
          if (gone > 0)
            Container(
                padding: const EdgeInsets.all(16), decoration: Look.box(Look.badSoft),
                child: Column(spacing: 4, children: [
                  Text(missing, textAlign: TextAlign.center, style: mid.copyWith(color: Look.badInk)),
                  Text(t('hubIsTold'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                ])),
        ]),
      _Step.look => WorkPage(title: t('fewerCame'), onBack: busy ? () {} : () => _to(_Step.count), bottom: [
          ...problem,
          FilledButton.icon(key: const Key('send'), onPressed: busy ? null : () => _confirm(pads), icon: const Icon(Icons.check, size: 28), label: Text(t('sendToHub'))),
        ], children: [
          Question(t('isRight')),
          Answer(t('given'), '${t('packets', num3(d.packets))}, ${t('pads', num3(d.pads))}', () => _to(_Step.count)),
          Answer(t('padsReceived'), '${t('packets', num3(n ?? 0))}, ${t('pads', num3(pads))}', () => _to(_Step.count)),
          Note(missing, Tone.bad),
          Text(t('noChange'), style: quiet),
        ]),
    };
  }
}
