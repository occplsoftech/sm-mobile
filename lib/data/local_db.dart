import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../api/models.dart';

enum EntryKind { start, deliver, notServed }

/// [waiting]: to be sent. [refused]: the server said no; the person must look at it.
enum EntryState { waiting, refused }

/// Something the person did on the road, kept until the server has it.
class Entry {
  Entry(
      {this.id = 0, required this.key, required this.mobile, required this.kind, required this.tripId, this.stopId, this.school,
      this.body = const {}, this.photos = const {}, required this.madeAt, this.state = EntryState.waiting, this.error});

  final int id;

  /// Its own number, the same each time it is sent, so that the server saves it once.
  final String key;

  /// Whose it is. Entries are only shown to, and sent for, this person.
  final String mobile;
  final EntryKind kind;
  final int tripId;
  final int? stopId;
  final String? school;
  final Map<String, dynamic> body;

  /// Name of the field and the path of the picture.
  final Map<String, String> photos;
  final DateTime madeAt;
  final EntryState state;
  final String? error;

  Map<String, Object?> toRow() => {
        'entry_key': key, 'mobile': mobile, 'kind': kind.name, 'trip_id': tripId, 'stop_id': stopId, 'school': school,
        'body': jsonEncode(body), 'photos': jsonEncode(photos), 'made_at': madeAt.toUtc().toIso8601String(), 'state': state.name, 'error': error,
      };

  static Entry of(Map<String, Object?> r) => Entry(
      id: r['id'] as int, key: r['entry_key'] as String, mobile: r['mobile'] as String,
      kind: EntryKind.values.byName(r['kind'] as String), tripId: r['trip_id'] as int, stopId: r['stop_id'] as int?,
      school: r['school'] as String?, body: jsonDecode(r['body'] as String) as Map<String, dynamic>,
      photos: (jsonDecode(r['photos'] as String) as Map).cast<String, String>(), madeAt: DateTime.parse(r['made_at'] as String),
      state: EntryState.values.byName(r['state'] as String), error: r['error'] as String?);
}

/// A delivery that is being filled in, so that it survives when Android ends the app while the camera is open.
class Draft {
  Draft({required this.stopId, this.given = '', this.left = '', this.photos = const {}, this.taking});
  final int stopId;
  final String given, left;
  final Map<String, String> photos;

  /// The picture the camera was opened for, or null.
  final String? taking;
}

class LocalDb {
  LocalDb(this._db);
  final Database _db;

  static Future<LocalDb> open(String path, {DatabaseFactory? factory}) async {
    final db = await (factory ?? databaseFactory).openDatabase(path, options: OpenDatabaseOptions(version: 1, onCreate: (db, _) async {
      await db.execute('CREATE TABLE trips (mobile TEXT PRIMARY KEY, json TEXT NOT NULL, fetched_at TEXT NOT NULL)');
      await db.execute('CREATE TABLE entry (id INTEGER PRIMARY KEY AUTOINCREMENT, entry_key TEXT NOT NULL UNIQUE, mobile TEXT NOT NULL,'
          ' kind TEXT NOT NULL, trip_id INTEGER NOT NULL, stop_id INTEGER, school TEXT, body TEXT NOT NULL, photos TEXT NOT NULL,'
          ' made_at TEXT NOT NULL, state TEXT NOT NULL, error TEXT)');
      await db.execute('CREATE TABLE draft (mobile TEXT NOT NULL, stop_id INTEGER NOT NULL, given TEXT NOT NULL, pads_left TEXT NOT NULL,'
          ' photos TEXT NOT NULL, taking TEXT, PRIMARY KEY (mobile, stop_id))');
      await db.execute('CREATE TABLE setting (name TEXT PRIMARY KEY, value TEXT NOT NULL)');
    }));
    return LocalDb(db);
  }

  // ---- trips

  Future<(FieldTrips, DateTime)?> trips(String mobile) async {
    final r = await _db.query('trips', where: 'mobile = ?', whereArgs: [mobile]);
    if (r.isEmpty) return null;
    return (FieldTrips(jsonDecode(r.first['json'] as String) as Map<String, dynamic>), DateTime.parse(r.first['fetched_at'] as String));
  }

  Future<void> saveTrips(String mobile, FieldTrips t, DateTime at) => _saveTrips(_db, mobile, t, at);

  static Future<void> _saveTrips(DatabaseExecutor db, String mobile, FieldTrips t, DateTime at) => db.insert(
      'trips', {'mobile': mobile, 'json': jsonEncode(t.json), 'fetched_at': at.toUtc().toIso8601String()},
      conflictAlgorithm: ConflictAlgorithm.replace);

  // ---- entries

  Future<List<Entry>> entries(String mobile) async =>
      [for (final r in await _db.query('entry', where: 'mobile = ?', whereArgs: [mobile], orderBy: 'id')) Entry.of(r)];

  /// Saves the entry and ends the draft it was made from, both or neither. [instead]: a refused one it takes the place of.
  Future<void> add(Entry e, {int? instead}) => _db.transaction((tx) async {
        if (instead != null) await tx.delete('entry', where: 'id = ?', whereArgs: [instead]);
        await tx.insert('entry', e.toRow());
        if (e.stopId != null) await tx.delete('draft', where: 'mobile = ? AND stop_id = ?', whereArgs: [e.mobile, e.stopId]);
      });

  /// The server has it: the entry goes and the trip is as the server told, both or neither.
  Future<void> sent(Entry e, FieldTrips? newer, DateTime at) => _db.transaction((tx) async {
        await tx.delete('entry', where: 'id = ?', whereArgs: [e.id]);
        if (newer != null) await _saveTrips(tx, e.mobile, newer, at);
      });

  Future<void> refuse(Entry e, String reason) =>
      _db.update('entry', {'state': EntryState.refused.name, 'error': reason}, where: 'id = ?', whereArgs: [e.id]);

  Future<void> setBody(Entry e, Map<String, dynamic> body) =>
      _db.update('entry', {'body': jsonEncode(body)}, where: 'id = ?', whereArgs: [e.id]);

  Future<void> remove(Entry e) => _db.delete('entry', where: 'id = ?', whereArgs: [e.id]);

  // ---- drafts

  Future<Draft?> draft(String mobile, int stopId) async {
    final r = await _db.query('draft', where: 'mobile = ? AND stop_id = ?', whereArgs: [mobile, stopId]);
    return r.isEmpty ? null : _draft(r.first);
  }

  /// The one whose camera was open when the app ended.
  Future<Draft?> draftTaking(String mobile) async {
    final r = await _db.query('draft', where: 'mobile = ? AND taking IS NOT NULL', whereArgs: [mobile], limit: 1);
    return r.isEmpty ? null : _draft(r.first);
  }

  static Draft _draft(Map<String, Object?> r) => Draft(
      stopId: r['stop_id'] as int, given: r['given'] as String, left: r['pads_left'] as String,
      photos: (jsonDecode(r['photos'] as String) as Map).cast<String, String>(), taking: r['taking'] as String?);

  Future<void> saveDraft(String mobile, Draft d) => _db.insert('draft', {
        'mobile': mobile, 'stop_id': d.stopId, 'given': d.given, 'pads_left': d.left, 'photos': jsonEncode(d.photos), 'taking': d.taking,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Every picture that is still needed, of all people of this phone.
  Future<Set<String>> photosInUse() async => {
        for (final t in ['entry', 'draft'])
          for (final r in await _db.query(t, columns: ['photos'])) ...(jsonDecode(r['photos'] as String) as Map).values.cast<String>(),
      };

  // ---- settings

  Future<String?> setting(String name) async {
    final r = await _db.query('setting', where: 'name = ?', whereArgs: [name]);
    return r.isEmpty ? null : r.first['value'] as String;
  }

  Future<void> setSetting(String name, String value) =>
      _db.insert('setting', {'name': name, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> close() => _db.close();
}
