import 'dart:convert';

import 'package:crypto/crypto.dart';

/// The waste requests of a collector, as the server sent them and the phone stores them.
class Waste {
  Waste(this.json);
  final Map<String, dynamic> json;

  /// Those that wait, by their day, and those finished today.
  late final List<WasteJob> jobs = [for (final r in json['requests'] as List? ?? const []) WasteJob(r as Map<String, dynamic>)];

  WasteJob? job(int id) => jobs.where((j) => j.id == id).firstOrNull;

  /// The same list with this request as the server last told it; its labels stay.
  Waste withRequest(Map<String, dynamic> newer) => Waste({
        'requests': [
          for (final r in json['requests'] as List? ?? const [])
            r is Map && (r['request'] as Map)['id'] == newer['id'] ? {...r, 'request': newer} : r,
        ],
      });
}

class WasteJob {
  WasteJob(this._whole);
  final Map<String, dynamic> _whole;
  late final json = _whole['request'] as Map<String, dynamic>;

  int get id => json['id'] as int;
  String get requestNo => json['requestNo'] as String;
  String get school => json['schoolName'] as String;
  String? get address => json['address'] as String?;
  String get dueOn => json['dueOn'] as String;
  bool get waiting => json['status'] == 'WAITING';
  String? get opens => json['opens'] as String?;
  String? get closes => json['closes'] as String?;
  double? get lat => (json['lat'] as num?)?.toDouble();
  double? get lng => (json['lng'] as num?)?.toDouble();
  String? get contactName => json['contactName'] as String?;
  String? get contactPhone => json['contactPhone'] as String?;
  late final List<WasteBin> bins = [for (final b in json['bins'] as List? ?? const []) WasteBin(b as Map<String, dynamic>)];

  /// Every dustbin of the school with a label, also those that are not marked as fitted.
  late final List<BinLabel> labels = [for (final l in _whole['labels'] as List? ?? const []) BinLabel(l as Map<String, dynamic>)];

  BinLabel? labelled(String code) {
    final mark = '${sha256.convert(ascii.encode(code))}';
    return labels.where((l) => l.mark == mark).firstOrNull;
  }

  /// The dustbin's number and washroom.
  (int, String)? place(int binId) {
    final b = bins.where((b) => b.id == binId).firstOrNull;
    if (b != null) return (b.no, b.washroom);
    final l = labels.where((l) => l.binId == binId).firstOrNull;
    return l == null ? null : (l.no, l.washroom);
  }
}

enum BinResult { collected, noWaste, notCollected }

BinResult? _result(Object? name) => switch (name) {
      'COLLECTED' => BinResult.collected,
      'NO_WASTE' => BinResult.noWaste,
      'NOT_COLLECTED' => BinResult.notCollected,
      _ => null,
    };

class WasteBin {
  WasteBin(this.json);
  final Map<String, dynamic> json;
  int get id => json['binId'] as int;
  int get no => json['binNo'] as int;
  String get washroom => json['washroom'] as String;

  /// What was done; null while it waits.
  BinResult? get result => _result(json['result']);
  int get bags => json['bags'] as int? ?? 0;
  int? get grams => json['grams'] as int?;
  String? get reason => json['reason'] as String?;

  /// As an entry of this phone says it.
  WasteBin answered(Map<String, dynamic> body) => WasteBin({
        'binId': id, 'binNo': no, 'washroom': washroom,
        for (final k in ['result', 'bags', 'grams', 'reason']) k: body[k],
      });
}

/// A label that hangs at a dustbin. The phone knows only the [mark] of its code: the code itself is to be read at the dustbin.
class BinLabel {
  BinLabel(this.json);
  final Map<String, dynamic> json;
  int get binId => json['binId'] as int;
  int get no => json['binNo'] as int;
  String get washroom => json['washroom'] as String;
  String get mark => json['mark'] as String;
}

const _letters = '[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]';
final _scanned = RegExp('^SM1\\.($_letters{12})\\.$_letters{16}\$'), _typed = RegExp('^$_letters{12}\$');

/// The code in a scanned label, or the one a person typed from below it; null when it is neither.
String? labelCode(String text) {
  final t = text.trim();
  return _scanned.firstMatch(t)?[1] ?? _typed.stringMatch(t.replaceAll(RegExp(r'[\s-]'), '').toUpperCase());
}

const mostBags = 99, mostGrams = 500000;

/// Grams from kilograms as typed, "1.25" or "1,25"; null when it is no weight that can be saved.
int? gramsOf(String kg) {
  if (!RegExp(r'^\d{1,3}([.,]\d{1,3})?$').hasMatch(kg.trim())) return null;
  final g = (double.parse(kg.trim().replaceAll(',', '.')) * 1000).round();
  return g < 1 || g > mostGrams ? null : g;
}

/// "1.25" from 1250.
String kgText(int grams) => (grams / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
