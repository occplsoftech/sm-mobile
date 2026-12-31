import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../data/local_db.dart';
import '../data/sync.dart';
import '../device/photos.dart';
import '../device/place.dart';
import '../device/scanner.dart';
import '../device/selfie.dart';
import '../device/tiles.dart';
import '../i18n/texts.dart';
import 'look.dart';

const firstTab = 'today';

/// What the screens work with; tests give their own.
class Services {
  Services(
      {required this.api, required this.db, required this.sync, required this.t, required this.place, required this.camera, required this.scanner, required this.selfie, required this.tiles,
      required this.newId, required this.openLink, required this.receiptOut, required this.labelsOut, required this.phoneName, required this.appVersion, DateTime Function()? now})
      : now = now ?? DateTime.now;

  final ApiClient api;
  final LocalDb db;
  final Sync sync;
  final Texts t;
  final Place place;
  final Camera camera;
  final ScannerView scanner;
  final SelfieView selfie;
  final TilesView tiles;

  final Map<int, Future<Uint8List?>> _pictures = {};

  /// A picture of the server, asked for once; again when it did not come.
  Future<Uint8List?> picture(int file) => _pictures[file] ??= api.file(file).then((p) {
        if (p == null) _pictures.remove(file);
        return p;
      });
  final String Function() newId;

  /// Calls a number or shows a place; false when the phone has no app for it.
  final Future<bool> Function(Uri) openLink;

  /// Sends or prints the picture of a receipt.
  final Future<void> Function(String name, Uint8List png, {required bool print}) receiptOut;

  /// The same for the labels of dustbins, a picture each.
  final Future<void> Function(String name, List<Uint8List> pngs, {required bool print}) labelsOut;
  final String phoneName, appVersion;
  final DateTime Function() now;

  /// The tab at the bottom that is open, and the part of its list that was asked for.
  final tab = ValueNotifier<(String, String?)>((firstTab, null));
  void go(String name, [String? show]) => tab.value = (name, show);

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

/// Back to the first page, and to the work of today on it.
void goHome(BuildContext c) {
  Navigator.of(c).popUntil((r) => r.isFirst);
  Services.of(c).go(firstTab);
}

void say(BuildContext c, String text) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(text, style: const TextStyle(fontSize: 16))));

/// Google Maps takes this many places at a time in a phone's browser and leaves out the others without a word.
const mapStops = 4;

/// Starts navigation from where the phone is, through [places] in this order.
Uri navigate(List<(double, double)> places) {
  final at = [for (final (lat, lng) in places) '$lat,$lng'];
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1', if (at.length > 1) 'waypoints': at.take(at.length - 1).join('|'), 'destination': at.last, 'travelmode': 'driving', 'dir_action': 'navigate',
  });
}

/// Opens a link, or says that the phone has no app for it.
Future<void> openLink(BuildContext c, Services s, Uri link) async {
  final done = await s.openLink(link);
  if (!done && c.mounted) say(c, s.t('cannotOpen'));
}

/// The way through the schools of the trip that still wait. For the last one its own button is enough.
List<Widget> routeButton(BuildContext c, Services s, Trip trip) {
  final all = [
    for (final x in trip.stops)
      if (s.sync.view(x).status == StopStatus.waiting && x.lat != null && x.lng != null) (x.lat!, x.lng!),
  ];
  final next = all.take(mapStops).toList();
  return [
    if (next.length > 1) ...[
      OutlinedButton.icon(key: const Key('route'), onPressed: () => openLink(c, s, navigate(next)), icon: const Icon(Icons.route), label: Text(s.t('route'))),
      Text(s.t(all.length > next.length ? 'routeMore' : 'routeHelp', next.length), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Look.quiet)),
    ],
  ];
}

/// To call the school and to find the way to it.
List<Widget> contactButtons(BuildContext c, Services s, String? phone, double? lat, double? lng, {bool short = false}) => [
      if (phone != null)
        OutlinedButton.icon(key: const Key('call'), onPressed: () => openLink(c, s, Uri(scheme: 'tel', path: phone)),
            icon: const Icon(Icons.call), label: Text(short ? s.t('call') : '${s.t('call')} $phone')),
      if (lat != null && lng != null)
        OutlinedButton.icon(key: const Key('directions'), onPressed: () => openLink(c, s, navigate([(lat, lng)])),
            icon: const Icon(Icons.directions), label: Text(s.t('directions'))),
    ];

/// 08:52
String timeText(DateTime at) {
  final d = at.toLocal();
  return '${two(d.hour)}:${two(d.minute)}';
}

String two(int n) => '$n'.padLeft(2, '0');
String isoDay(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

/// 30-12-2026 from 2026-12-30.
String dayText(String iso) => iso.split('-').reversed.join('-');
String whenText(DateTime at) {
  final d = at.toLocal();
  return '${two(d.day)}-${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
}
