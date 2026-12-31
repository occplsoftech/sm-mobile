import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../api/attend.dart';
import '../api/models.dart';
import '../api/waste.dart';

/// [bin]: what was done at one dustbin. [come], [leave]: the start and the end of the person's own day.
/// [notStarted]: the whole trip is not done, before its pads were loaded.
enum EntryKind { start, deliver, notServed, bin, come, leave, notStarted }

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

  bool get attendance => kind == EntryKind.come || kind == EntryKind.leave;

  /// The trip and the school on it; for a dustbin the waste request and the dustbin; 0 for attendance.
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
  Draft({required this.stopId, this.given = '', this.photos = const {}, this.taking, this.fix});
  final int stopId;
  final String given;
  final Map<String, String> photos;

  /// The picture the camera was opened for, or null.
  final String? taking;

  /// Where the handover photo was taken.
  final Map<String, dynamic>? fix;
}

/// The same for a dustbin.
class BinDraft {
  BinDraft({required this.requestId, required this.binId, required this.label, this.empty = false, this.bags = 0, this.kg = '', this.photo, this.taking = false});
  final int requestId, binId;

  /// 0 while nothing was chosen.
  final int bags;

  /// As it was read or typed at the dustbin.
  final String label, kg;
  final bool empty, taking;
  final String? photo;
}

class LocalDb {
  LocalDb(this._db);
  final Database _db;

  static Future<LocalDb> open(String path, {DatabaseFactory? factory}) async {
    final db = await (factory ?? databaseFactory).openDatabase(path, options: OpenDatabaseOptions(version: 5, onCreate: (db, _) async {
      await db.execute('CREATE TABLE trips (mobile TEXT PRIMARY KEY, json TEXT NOT NULL, fetched_at TEXT NOT NULL)');
      await db.execute('CREATE TABLE entry (id INTEGER PRIMARY KEY AUTOINCREMENT, entry_key TEXT NOT NULL UNIQUE, mobile TEXT NOT NULL,'
          ' kind TEXT NOT NULL, trip_id INTEGER NOT NULL, stop_id INTEGER, school TEXT, body TEXT NOT NULL, photos TEXT NOT NULL,'
          ' made_at TEXT NOT NULL, state TEXT NOT NULL, error TEXT)');
      await db.execute('CREATE TABLE draft (mobile TEXT NOT NULL, stop_id INTEGER NOT NULL, given TEXT NOT NULL, pads_left TEXT NOT NULL,'
          ' photos TEXT NOT NULL, taking TEXT, place TEXT, PRIMARY KEY (mobile, stop_id))');
      await db.execute('CREATE TABLE setting (name TEXT PRIMARY KEY, value TEXT NOT NULL)');
      await _addWaste(db);
      await _addDesk(db);
      await _addAttend(db);
    }, onUpgrade: (db, from, _) async {
      if (from < 2) await _addWaste(db);
      if (from < 3) await _addDesk(db);
      if (from < 4) await _addAttend(db);
      if (from < 5) await db.execute('ALTER TABLE draft ADD COLUMN place TEXT');
    }));
    return LocalDb(db);
  }

  static Future<void> _addWaste(Database db) async {
    await db.execute('CREATE TABLE waste (mobile TEXT PRIMARY KEY, json TEXT NOT NULL, fetched_at TEXT NOT NULL)');
    await db.execute('CREATE TABLE bin_draft (mobile TEXT NOT NULL, request_id INTEGER NOT NULL, bin_id INTEGER NOT NULL, label TEXT NOT NULL,'
        ' empty INTEGER NOT NULL, bags INTEGER NOT NULL, kg TEXT NOT NULL, photos TEXT NOT NULL, taking INTEGER NOT NULL,'
        ' PRIMARY KEY (mobile, request_id, bin_id))');
  }

  static Future<void> _addDesk(Database db) => db.execute('CREATE TABLE desk (mobile TEXT PRIMARY KEY, json TEXT NOT NULL, fetched_at TEXT NOT NULL)');

  static Future<void> _addAttend(Database db) => db.execute('CREATE TABLE attend (mobile TEXT PRIMARY KEY, json TEXT NOT NULL, fetched_at TEXT NOT NULL)');

  // ---- the own attendance

  Future<(Mine, DateTime)?> attend(String mobile) async {
    final r = await _db.query('attend', where: 'mobile = ?', whereArgs: [mobile]);
    if (r.isEmpty) return null;
    return (Mine(jsonDecode(r.first['json'] as String) as Map<String, dynamic>), DateTime.parse(r.first['fetched_at'] as String));
  }

  Future<void> saveAttend(String mobile, Mine m, DateTime at) => _saveAttend(_db, mobile, m, at);

  static Future<void> _saveAttend(DatabaseExecutor db, String mobile, Mine m, DateTime at) => db.insert(
      'attend', {'mobile': mobile, 'json': jsonEncode(m.json), 'fetched_at': at.toUtc().toIso8601String()},
      conflictAlgorithm: ConflictAlgorithm.replace);

  // ---- what a school or a hub manager last saw

  Future<(Map<String, dynamic>, DateTime)?> desk(String mobile) async {
    final r = await _db.query('desk', where: 'mobile = ?', whereArgs: [mobile]);
    return r.isEmpty ? null : (jsonDecode(r.first['json'] as String) as Map<String, dynamic>, DateTime.parse(r.first['fetched_at'] as String));
  }

  Future<void> saveDesk(String mobile, Map<String, dynamic> json, DateTime at) => _db.insert(
      'desk', {'mobile': mobile, 'json': jsonEncode(json), 'fetched_at': at.toUtc().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.replace);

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

  // ---- waste requests

  Future<(Waste, DateTime)?> waste(String mobile) async {
    final r = await _db.query('waste', where: 'mobile = ?', whereArgs: [mobile]);
    if (r.isEmpty) return null;
    return (Waste(jsonDecode(r.first['json'] as String) as Map<String, dynamic>), DateTime.parse(r.first['fetched_at'] as String));
  }

  Future<void> saveWaste(String mobile, Waste w, DateTime at) => _saveWaste(_db, mobile, w, at);

  static Future<void> _saveWaste(DatabaseExecutor db, String mobile, Waste w, DateTime at) => db.insert(
      'waste', {'mobile': mobile, 'json': jsonEncode(w.json), 'fetched_at': at.toUtc().toIso8601String()},
      conflictAlgorithm: ConflictAlgorithm.replace);

  // ---- entries

  Future<List<Entry>> entries(String mobile) async =>
      [for (final r in await _db.query('entry', where: 'mobile = ?', whereArgs: [mobile], orderBy: 'id')) Entry.of(r)];

  /// Saves the entry and ends the draft it was made from, both or neither. [instead]: a refused one it takes the place of.
  Future<void> add(Entry e, {int? instead}) => addAll([e], instead: {?instead});

  /// The same for more than one, all or none.
  Future<void> addAll(List<Entry> all, {Set<int> instead = const {}}) => _db.transaction((tx) async {
        for (final id in instead) {
          await tx.delete('entry', where: 'id = ?', whereArgs: [id]);
        }
        for (final e in all) {
          await tx.insert('entry', e.toRow());
          if (e.kind == EntryKind.bin) {
            await tx.delete('bin_draft', where: 'mobile = ? AND request_id = ? AND bin_id = ?', whereArgs: [e.mobile, e.tripId, e.stopId]);
          } else if (e.stopId != null) {
            await tx.delete('draft', where: 'mobile = ? AND stop_id = ?', whereArgs: [e.mobile, e.stopId]);
          }
        }
      });

  /// The server has it: the entry goes and the trip or the waste request is as the server told, both or neither.
  Future<void> sent(Entry e, DateTime at, {FieldTrips? trips, Waste? waste, Mine? attend}) => _db.transaction((tx) async {
        await tx.delete('entry', where: 'id = ?', whereArgs: [e.id]);
        if (trips != null) await _saveTrips(tx, e.mobile, trips, at);
        if (waste != null) await _saveWaste(tx, e.mobile, waste, at);
        if (attend != null) await _saveAttend(tx, e.mobile, attend, at);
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
      stopId: r['stop_id'] as int, given: r['given'] as String,
      photos: (jsonDecode(r['photos'] as String) as Map).cast<String, String>(), taking: r['taking'] as String?,
      fix: r['place'] == null ? null : jsonDecode(r['place'] as String) as Map<String, dynamic>);

  Future<void> saveDraft(String mobile, Draft d) => _db.insert('draft', {
        'mobile': mobile, 'stop_id': d.stopId, 'given': d.given, 'pads_left': '', 'photos': jsonEncode(d.photos), 'taking': d.taking,
        'place': d.fix == null ? null : jsonEncode(d.fix),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<BinDraft?> binDraft(String mobile, int requestId, int binId) =>
      _binDraft('mobile = ? AND request_id = ? AND bin_id = ?', [mobile, requestId, binId]);

  Future<BinDraft?> binDraftTaking(String mobile) => _binDraft('mobile = ? AND taking = 1', [mobile]);

  Future<BinDraft?> _binDraft(String where, List<Object> args) async {
    final r = (await _db.query('bin_draft', where: where, whereArgs: args, limit: 1)).firstOrNull;
    return r == null ? null : BinDraft(
        requestId: r['request_id'] as int, binId: r['bin_id'] as int, label: r['label'] as String, empty: r['empty'] == 1,
        bags: r['bags'] as int, kg: r['kg'] as String, photo: (jsonDecode(r['photos'] as String) as Map)['photo'] as String?, taking: r['taking'] == 1);
  }

  Future<void> saveBinDraft(String mobile, BinDraft d) => _db.insert('bin_draft', {
        'mobile': mobile, 'request_id': d.requestId, 'bin_id': d.binId, 'label': d.label, 'empty': d.empty ? 1 : 0, 'bags': d.bags, 'kg': d.kg,
        'photos': jsonEncode({if (d.photo != null) 'photo': d.photo}), 'taking': d.taking ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Every picture that is still needed, of all people of this phone.
  Future<Set<String>> photosInUse() async => {
        for (final t in ['entry', 'draft', 'bin_draft'])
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
