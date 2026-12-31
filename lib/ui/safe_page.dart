import 'package:flutter/material.dart';

import 'frame.dart';
import 'look.dart';
import 'services.dart';

String _name(Services s) => 'safe:${s.api.person!.mobile}';

/// Whether the person confirmed gloves and mask today.
Future<bool> isSafe(Services s) async => await s.db.setting(_name(s)) == isoDay(s.now());

/// What goes with an entry of a dustbin: only what was confirmed.
Future<Map<String, dynamic>> worn(Services s) async => await isSafe(s) ? {'gloves': true, 'mask': true} : {};

/// Asks for gloves and mask before the first dustbin of the day.
class SafePage extends StatefulWidget {
  const SafePage(this.onSafe, {super.key});
  final VoidCallback onSafe;

  @override
  State<SafePage> createState() => _SafePageState();
}

class _SafePageState extends State<SafePage> {
  final _on = <String>{};

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t;
        return WorkPage(title: t('safeFirst'), bottom: [
          FilledButton.icon(
              key: const Key('safe-yes'), icon: const Icon(Icons.qr_code_scanner), label: Text(t('nextStep')),
              onPressed: _on.length < 2 ? null : () async {
                await s.db.setSetting(_name(s), isoDay(s.now()));
                if (mounted) widget.onSafe();
              }),
        ], children: [
          Question(t('safeHelp')),
          for (final (key, icon) in const [('gloves', Icons.back_hand_outlined), ('mask', Icons.masks_outlined)])
            PickTile(
                key: Key(key), lead: Dot(icon: icon, size: 64, back: _on.contains(key) ? Look.green : Look.orange), title: t(key), on: _on.contains(key),
                onTap: () => setState(() => _on.contains(key) ? _on.remove(key) : _on.add(key))),
        ]);
      });
}
