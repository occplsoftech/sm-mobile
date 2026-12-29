import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../config.dart';
import 'language.dart';
import 'look.dart';
import 'services.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _mobile = TextEditingController(), _pin = TextEditingController();
  String? _mobileError, _pinError, _error;
  bool _busy = false;

  @override
  void dispose() {
    _mobile.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _signIn(Services s) async {
    final mobile = _mobile.text.trim(), pin = _pin.text.trim();
    setState(() {
      _error = null;
      _mobileError = RegExp(r'^[6-9]\d{9}$').hasMatch(mobile) ? null : 'mobileWrong';
      _pinError = RegExp(r'^\d{6}$').hasMatch(pin) ? null : 'pinWrong';
      _busy = _mobileError == null && _pinError == null;
    });
    if (!_busy) return;
    String? error;
    try {
      await s.api.signIn(mobile, pin, phoneName: s.phoneName, appVersion: s.appVersion, newId: s.newId);
    } on TryLater {
      error = s.t('noNetworkSignIn');
    } on Refused catch (e) {
      error = switch (e.status) {
        401 => s.t('signInWrong'),
        403 => s.t('notForRole'),
        409 => s.t('otherPhone'),
        429 => s.t('tooMany'),
        _ => e.reason,
      };
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
        _pin.clear();
      });
    }
    if (error == null) {
      await s.sync.open();
      await s.sync.run();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      body: Live(builder: (_, s) {
        final t = s.t;
        return Sheet(children: [
          const SizedBox(height: 12),
          const Center(child: Lotus(size: 96)),
          Text(t('appName'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Look.pink)),
          const Center(child: LanguageChoice()),
          if (testServer) Note(t('testApp'), Tone.watch),
          if (s.sync.signInNeeded) Note(t('signInAgain'), Tone.watch, icon: Icons.lock_outline),
          Text(t('signInHelp'), style: const TextStyle(fontSize: 17)),
          TextField(
              key: const Key('mobile'), controller: _mobile, keyboardType: TextInputType.phone, textInputAction: TextInputAction.next,
              maxLength: 10, inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: const TextStyle(fontSize: 20),
              decoration: InputDecoration(labelText: t('mobile'), counterText: '', errorText: _mobileError == null ? null : t(_mobileError!))),
          TextField(
              key: const Key('pin'), controller: _pin, keyboardType: TextInputType.number, obscureText: true, maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: const TextStyle(fontSize: 20),
              enableSuggestions: false, autocorrect: false, onSubmitted: _busy ? null : (_) => _signIn(s),
              decoration: InputDecoration(labelText: t('pin'), counterText: '', errorText: _pinError == null ? null : t(_pinError!))),
          if (_error != null) Note(_error!, Tone.bad, icon: Icons.error_outline),
          FilledButton(key: const Key('sign-in'), onPressed: _busy ? null : () => _signIn(s), child: Text(t('signIn'))),
        ]);
      }));
}
