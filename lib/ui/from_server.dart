import 'package:flutter/material.dart';

import '../api/api_client.dart';
import 'look.dart';
import 'services.dart';

/// A page that shows one answer of the server and keeps nothing on the phone.
mixin FromServer<W extends StatefulWidget> on State<W> {
  Object? answer;
  String? _why;
  bool _asked = false;

  String get address;

  /// It goes on alone when the page opens.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    load();
  }

  Future<void> load() async {
    final s = Services.of(context), of = address;
    String? why;
    Object? found;
    try {
      found = await s.api.get(of);
    } on TryLater {
      why = s.t('noAnswer');
    } on SignInNeeded {
      why = s.t('signInAgain');
    } on Refused catch (e) {
      why = s.t.answer(e.reason);
    }
    if (!mounted || of != address) return;
    setState(() {
      answer = found ?? answer;
      _why = why;
    });
  }

  /// Instead of the answer while it is not there, and above an old one when a new one did not come.
  List<Widget> get state => [
        if (_why != null) ...[
          Note(_why!, Tone.watch, icon: Icons.cloud_off_outlined),
          OutlinedButton.icon(key: const Key('again'), onPressed: load, icon: const Icon(Icons.refresh), label: Text(Services.of(context).t('tryAgain'))),
        ] else if (answer == null) const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator())),
      ];
}
