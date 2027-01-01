import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

/// Where the phone was, and within how many metres it is sure of that.
class Fix {
  const Fix({required this.lat, required this.lng, required this.accuracy, required this.at, this.mocked = false});
  final double lat, lng, accuracy;
  final DateTime at;

  /// The location came from another app, not from the phone itself.
  final bool mocked;

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'accuracy': accuracy, 'at': at.toUtc().toIso8601String(), 'mocked': mocked};
  static Fix of(Map<String, dynamic> j) => Fix(
      lat: (j['lat'] as num).toDouble(), lng: (j['lng'] as num).toDouble(), accuracy: (j['accuracy'] as num).toDouble(),
      at: DateTime.parse(j['at'] as String), mocked: j['mocked'] == true);
}

enum PlaceProblem { off, denied, deniedForever, notFound }

class PlaceUnknown implements Exception {
  const PlaceUnknown(this.problem);
  final PlaceProblem problem;
}

abstract class Place {
  /// Throws [PlaceUnknown].
  Future<Fix> find();

  /// The place again and again as the phone moves, after [find] was allowed to.
  Stream<Fix> follow();

  /// That place in words, or null: without network the phone does not know it.
  Future<String?> address(Fix fix);

  /// Opens the setting that helps against this problem.
  Future<void> openSettings(PlaceProblem p);
}

class PhonePlace implements Place {
  /// Long, as without network the first fix can take most of a minute.
  static const limit = Duration(seconds: 60), stillGood = Duration(minutes: 10);

  @override
  Future<Fix> find() async {
    if (!await Geolocator.isLocationServiceEnabled()) throw const PlaceUnknown(PlaceProblem.off);
    var allowed = await Geolocator.checkPermission();
    if (allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
    if (allowed == LocationPermission.deniedForever) throw const PlaceUnknown(PlaceProblem.deniedForever);
    if (allowed == LocationPermission.denied) throw const PlaceUnknown(PlaceProblem.denied);
    try {
      return _fix(await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(accuracy: LocationAccuracy.high, timeLimit: limit)));
    } on LocationServiceDisabledException {
      throw const PlaceUnknown(PlaceProblem.off);
    } on Exception {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && DateTime.now().difference(last.timestamp) < stillGood) return _fix(last);
      throw const PlaceUnknown(PlaceProblem.notFound);
    }
  }

  @override
  Stream<Fix> follow() =>
      Geolocator.getPositionStream(locationSettings: AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: 10)).map(_fix);

  static const _words = MethodChannel('smartmaitrin/address');

  @override
  Future<String?> address(Fix fix) async {
    try {
      final line = await _words.invokeMethod<String>('at', {'lat': fix.lat, 'lng': fix.lng}).timeout(const Duration(seconds: 20));
      return line == null || line.trim().isEmpty ? null : line.trim();
    } on Exception {
      return null;
    }
  }

  static Fix _fix(Position p) =>
      Fix(lat: p.latitude, lng: p.longitude, accuracy: p.accuracy, at: p.timestamp, mocked: p.isMocked);

  @override
  Future<void> openSettings(PlaceProblem p) async {
    p == PlaceProblem.off ? await Geolocator.openLocationSettings() : await Geolocator.openAppSettings();
  }
}

/// For entries that may go without a location: waits a moment for it, then gives null.
Future<Fix?> soon(Future<Fix> finding, [Duration limit = const Duration(seconds: 8)]) async {
  try {
    return await finding.timeout(limit);
  } on PlaceUnknown {
    return null;
  } on TimeoutException {
    return null;
  }
}

/// Metres between two places on the earth.
double metres(double lat1, double lng1, double lat2, double lng2) {
  double rad(double d) => d * pi / 180;
  final a = pow(sin(rad(lat2 - lat1) / 2), 2) + cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(rad(lng2 - lng1) / 2), 2);
  return 2 * 6371008.8 * asin(min(1, sqrt(a)));
}
