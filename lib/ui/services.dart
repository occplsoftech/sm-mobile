import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../data/local_db.dart';
import '../data/sync.dart';
import '../device/photos.dart';
import '../device/place.dart';
import '../device/scanner.dart';
import '../i18n/texts.dart';

/// What the screens work with; tests give their own.
class Services {
  Services(
      {required this.api, required this.db, required this.sync, required this.t, required this.place, required this.camera, required this.scanner,
      required this.newId, required this.openLink, required this.phoneName, required this.appVersion, DateTime Function()? now})
      : now = now ?? DateTime.now;

  final ApiClient api;
  final LocalDb db;
  final Sync sync;
  final Texts t;
  final Place place;
  final Camera camera;
  final ScannerView scanner;
  final String Function() newId;

  /// Calls a number or shows a place; false when the phone has no app for it.
  final Future<bool> Function(Uri) openLink;
  final String phoneName, appVersion;
  final DateTime Function() now;

  static Services of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<ServicesScope>()!.services;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required super.child});
  final Services services;

  @override
  bool updateShouldNotify(ServicesScope old) => services != old.services;
}

/// Built again when the language, the trips or the entries change.
class Live extends StatelessWidget {
  const Live({super.key, required this.builder});
  final Widget Function(BuildContext, Services) builder;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(listenable: Listenable.merge([s.sync, s.t]), builder: (c, _) => builder(c, s));
  }
}

void say(BuildContext c, String text) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(text, style: const TextStyle(fontSize: 16))));

/// To call the school and to find the way to it.
List<Widget> contactButtons(BuildContext c, Services s, String? phone, double? lat, double? lng, {bool short = false}) {
  Future<void> open(Uri link) async {
    final done = await s.openLink(link);
    if (!done && c.mounted) say(c, s.t('cannotOpen'));
  }

  return [
    if (phone != null)
      OutlinedButton.icon(key: const Key('call'), onPressed: () => open(Uri(scheme: 'tel', path: phone)),
          icon: const Icon(Icons.call), label: Text(short ? s.t('call') : '${s.t('call')} $phone')),
    if (lat != null && lng != null)
      OutlinedButton.icon(key: const Key('directions'), onPressed: () => open(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng')),
          icon: const Icon(Icons.directions), label: Text(s.t('directions'))),
  ];
}

String two(int n) => '$n'.padLeft(2, '0');
String isoDay(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

/// 30-12-2026 from 2026-12-30.
String dayText(String iso) => iso.split('-').reversed.join('-');
String whenText(DateTime at) {
  final d = at.toLocal();
  return '${two(d.day)}-${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
}
