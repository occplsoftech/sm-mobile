import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_maitrin/api/api_client.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'api_client_test.dart' show MemorySecrets, json;

const locked = 'Someone else is changing this right now. Try again.';

/// The field addresses as the server has them: versions, request keys and refusals included.
/// The label of a dustbin, as it is scanned.
String labelText(String code) => 'SM1.$code.ABCDEFGHJKLMNPQR';
const codes = {21: 'AAAABBBB2222', 22: 'AAAABBBB3333', 23: 'AAAABBBB4444'};

class FakeServer {
  String role = 'MAITRIN';

  /// What was done at the dustbins of request 7. Number 3 (23) is not marked as fitted.
  final Map<int, Map<String, dynamic>> bins = {21: {}, 22: {}, 23: {}};

  /// The dustbins whose labels the phone is told.
  Set<int> told = {21, 22, 23};
  bool wasteGone = false;
  String due = '2026-12-30';

  /// The reasons with which the hub was told that the trip is not done.
  final List<String> notStarted = [];

  Map<String, dynamic> request() {
    final waiting = bins.entries.any((b) => b.key != 23 && b.value.isEmpty);
    return {
      'id': 7, 'requestNo': 'WR-2026-0007', 'udise': '27960000011', 'schoolName': 'School 11', 'address': 'Kurla, 400070', 'hubName': 'Kurla School',
      'dueOn': due, 'overdue': false, 'status': waiting ? 'WAITING' : 'COLLECTED', 'opens': '08:00', 'closes': '17:00', 'lat': 19.07, 'lng': 72.88,
      'contactName': 'Mrs. Naik', 'contactPhone': '9820000001',
      'bins': [
        for (final b in bins.entries)
          if (b.key != 23 || b.value.isNotEmpty) {'binId': b.key, 'binNo': b.key - 20, 'washroom': 'Washroom ${b.key - 20}', 'result': null, ...b.value},
      ],
    };
  }

  Map<String, dynamic> carry() => {
        'requests': [
          if (!wasteGone)
            {'request': request(), 'labels': [
              for (final b in told) {'binId': b, 'binNo': b - 20, 'washroom': 'Washroom ${b - 20}', 'mark': '${sha256.convert(ascii.encode(codes[b]!))}'},
            ]},
        ],
      };

  // ---- attendance, by the rules of the server; off for an older server

  bool attends = false, selfie = true;
  String dayNow = '2026-12-30';
  String? forgot;
  String todayState = 'WAITING';

  /// What was marked: day, and the moments of its start and end.
  final Map<String, Map<String, String>> marked = {};
  final List<(String, Map<String, String>, bool)> presses = [];
  List<Map<String, dynamic>> leaves = [];
  final List<String> leaveKeys = [];

  Map<String, dynamic> attendDay(String day) {
    final m = marked[day] ?? const {}, start = m['in'], end = m['out'];
    Map<String, dynamic>? mark(String? at) => at == null ? null : {'at': at, 'sentLater': false, 'byHand': false, 'distanceM': 40, 'place': 'Kurla hub', 'near': true};
    final minutes = start == null || end == null ? null : DateTime.parse(end).difference(DateTime.parse(start)).inMinutes;
    final state = minutes != null ? (minutes >= 360 ? 'PRESENT' : minutes >= 180 ? 'HALF' : 'SHORT') : start != null ? 'WORKING' : day == dayNow ? todayState
        : day.compareTo(dayNow) > 0 ? 'NONE' : const {'2026-12-06', '2026-12-13', '2026-12-20', '2026-12-27'}.contains(day) ? 'OFF' : day == '2026-12-09' ? 'ABSENT' : day == '2026-12-17' ? 'HALF' : 'PRESENT';
    return {'day': day, 'state': state, 'late': false, 'minutes': minutes, 'in': mark(start), 'out': mark(end), 'holiday': null, 'photoFileId': null, 'looks': <String>[], 'version': m.length};
  }

  Map<String, dynamic> mine(String month) => {
        'month': month, 'today': attendDay(dayNow), 'forgot': forgot, 'start': '09:00', 'selfie': selfie,
        'days': [for (var i = 1; i <= DateTime(int.parse(month.substring(0, 4)), int.parse(month.substring(5)) + 1, 0).day; i++) attendDay('$month-${'$i'.padLeft(2, '0')}')],
        'sums': {'present': 19, 'half': 1, 'absent': 1, 'leave': 2, 'extra': 0, 'late': 2, 'unclear': 0, 'minutes': 9480}, 'leaves': leaves,
      };

  http.Response _attend(http.Request r) {
    final path = r.url.path;
    if (!attends) return json({'message': 'Not found'}, 404);
    if (path.endsWith('/mine')) return json(mine(r.url.queryParameters['month'] ?? '2026-12'));
    final no = refuseWith;
    if (no != null) return json({'message': no}, refuseStatus);
    if (path.endsWith('/leave')) {
      leaveKeys.add(r.headers['X-Request-Key']!);
      final b = jsonDecode(r.body) as Map<String, dynamic>;
      leaves = [{...b, 'id': 4, 'days': 2, 'status': 'WAITING', 'note': null, 'answeredBy': null, 'createdAt': '2026-12-30T04:00:00Z', 'version': 0}, ...leaves];
      return json(leaves.first, 201);
    }
    if (path.endsWith('/back')) {
      leaves = [for (final l in leaves) path.contains('/${l['id']}/') ? {...l, 'status': 'BACK'} : l];
      return json(leaves.first);
    }
    final f = formOf(r), what = r.url.pathSegments.last, at = DateTime.parse(f['takenAt']!), day = '${at.toLocal()}'.substring(0, 10);
    presses.add((what, f, latin1.decode(r.bodyBytes).contains('name="photo"')));
    log.add('attendance $what');
    (marked[day] ??= {}).update(what, (old) => what == 'in' ? old : f['takenAt']!, ifAbsent: () => f['takenAt']!);
    if (loseAnswer) {
      loseAnswer = false;
      throw http.ClientException('Connection closed before full header was received');
    }
    return json(attendDay(day));
  }

  static Map<String, String> formOf(http.Request r) => {
        for (final m in RegExp(r'name="(\w+)"\r\n\r\n(.*?)\r\n', dotAll: true).allMatches(latin1.decode(r.bodyBytes))) m[1]!: m[2]!,
      };

  Map<String, dynamic>? startBody;
  bool online = true, pinNeeded = false, loaded = true, departed = false;

  /// The person's trip is on the next day.
  bool tomorrow = false;

  /// The next change is saved but its answer never arrives.
  bool loseAnswer = false;
  int version = 3, pads = 80, perCarton = 48;

  /// The trip went to somebody else.
  bool moved = false;

  /// Trips of other days, newest first; null from a server that has no such list.
  List<Map<String, dynamic>>? earlier = [];
  String? refuseWith;

  /// Null as from a server that does not tell it.
  double? hubLat, hubLng;
  int refuseStatus = 400;
  Future<void> Function()? onTrips;
  final Map<int, Map<String, dynamic>> stops = {
    11: {'status': 'WAITING'}, 12: {'status': 'WAITING'},
  };
  final Map<String, String> keys = {};
  final List<String> log = [];
  final List<Map<String, String>> forms = [];

  Map<String, dynamic> trip() => {
        'id': 5, 'day': '2026-12-30', 'status': 'STARTED', 'routeName': 'North route', 'hubName': 'Kurla School', 'hubLat': ?hubLat, 'hubLng': ?hubLng, 'vehicleRegNo': 'MH01AB1234',
        'driverName': 'Ramesh', 'staffName': 'Asha', 'loaded': loaded, 'departedAt': departed ? '2026-12-30T03:30:00Z' : null,
        'answered': false, 'tripVersion': version, 'totalPads': pads * 2, 'padsPerPacket': 8, 'padsPerCarton': perCarton, 'totalCartons': (pads * 2 / perCarton).ceil(),
        'stops': [
          for (final s in stops.entries)
            {'stopId': s.key, 'orderNo': 'OR-2026-000${s.key}', 'seq': s.key - 10, 'udise': '279600000${s.key}', 'name': 'School ${s.key}',
              'address': 'Kurla, 400070', 'expectedAt': '09:30', 'opens': '08:00', 'closes': '17:00', 'girls': 5, 'pads': pads,
              'packets': pads ~/ 8, 'cartons': (pads / perCarton).ceil(), 'lat': 19.07, 'lng': 72.88, 'contactName': 'Mrs. Naik', 'contactPhone': '9820000001', ...s.value},
        ],
      };

  late final MockClient client = MockClient((r) async {
    if (!online) throw http.ClientException('off');
    final path = r.url.path;
    if (path.startsWith('/api/app/auth/')) {
      if (pinNeeded && path.endsWith('/refresh')) return json({'message': 'Session expired'}, 401);
      final mobile = path.endsWith('/pin') ? (jsonDecode(r.body) as Map)['mobile'] : '9833300001';
      return json({'accessToken': 'a', 'refreshToken': 'r', 'name': 'Asha', 'role': role, 'mobile': mobile, 'hubName': 'Kurla'});
    }
    if (pinNeeded) return http.Response('', 401);
    if (path.contains('/attendance/') || path.contains('/smart/leave')) return _attend(r);
    if (path.endsWith('/mine/carry')) return role == 'MAITRIN' ? json({'message': 'Not allowed'}, 403) : json(carry());
    if (path.endsWith('/check')) {
      final code = (jsonDecode(r.body) as Map)['label'] as String;
      final bin = codes.entries.where((c) => labelText(c.value) == code || c.value == code).firstOrNull?.key;
      told = {...told, ?bin};
      const no = 'This is not the code of a dustbin of this school. Check it and try again.';
      return bin == null ? json({'message': 'Invalid input', 'fieldErrors': {'label': no}}, 400)
          : json({'binId': bin, 'binNo': bin - 20, 'washroom': 'Washroom ${bin - 20}'});
    }
    if (path.endsWith('/field/history')) {
      final page = int.parse(r.url.queryParameters['page'] ?? '0'), all = earlier;
      return all == null ? json({'message': 'Not found'}, 404) : json({'items': all.skip(page * 20).take(20).toList(), 'total': all.length, 'page': page, 'size': 20});
    }
    if (path.endsWith('/trips')) {
      if (role == 'CLEANER') return json({'message': 'Not allowed'}, 403);
      final now = json({'day': '2026-12-30', 'trips': [if (!tomorrow && !moved) trip()], 'next': tomorrow ? {...trip(), 'day': '2026-12-31'} : null});
      await onTrips?.call();
      return now;
    }
    final id = int.parse(r.url.pathSegments[r.url.pathSegments.length - 2]);
    log.add('${r.url.pathSegments.last} $id');
    final refused = refuseWith;
    if (refused != null) return json({'message': refused}, refuseStatus);
    final answer = _change(r, id);
    if (loseAnswer && answer.statusCode < 300) {
      loseAnswer = false;
      throw http.ClientException('Connection closed before full header was received');
    }
    return answer;
  });

  http.Response _change(http.Request r, int id) {
    final what = r.url.pathSegments.last;
    if (what == 'start') {
      startBody = jsonDecode(r.body) as Map<String, dynamic>;
      departed = true;
      return json(trip());
    }
    http.Response no(String m) => json({'message': m}, 409);
    if (what == 'not-started') {
      if (loaded) return no('This trip is loaded. Answer each school of it.');
      if (notStarted.isEmpty) notStarted.add((jsonDecode(r.body) as Map)['reason'] as String);
      return json(trip());
    }
    if (what == 'not-served') {
      final b = jsonDecode(r.body) as Map;
      if (b['tripVersion'] != version) return no('Someone else changed this. Reload and try again.');
      if (stops[id]!['status'] == 'DELIVERED') return no('This school is no longer waiting on this trip.');
      stops[id] = {'status': 'NOT_SERVED', 'reason': b['reason']};
      version++;
      return json(trip());
    }
    final form = formOf(r);
    final contents = '$id $form', key = r.headers['X-Request-Key']!;
    if (what == 'bins') {
      if (keys.containsKey(key)) return json(request());
      final bin = form['binId'] == null ? codes.entries.firstWhere((c) => labelText(c.value) == form['label'] || c.value == form['label']).key : int.parse(form['binId']!);
      if (bins[bin]!.isNotEmpty) return no('This dustbin is already entered.');
      keys[key] = contents;
      forms.add(form);
      bins[bin] = {'result': form['result'], 'bags': int.tryParse(form['bags'] ?? ''), 'grams': int.tryParse(form['grams'] ?? ''), 'reason': form['reason']};
      return json(request());
    }
    if (keys.containsKey(key)) {
      return keys[key] == contents ? json(trip(), 201) : no('This request was already used for something else. Reload and try again.');
    }
    if (form['tripVersion'] != '$version') return no('Someone else changed this. Reload and try again.');
    if (stops[id]!['status'] == 'DELIVERED') return no('This school is no longer waiting on this trip.');
    keys[key] = contents;
    forms.add(form);
    stops[id] = {'status': 'DELIVERED', 'givenPads': int.parse(form['givenPads']!), 'leftPads': int.parse(form['leftPads']!)};
    return json(trip(), 201);
  }

  ApiClient api([MemorySecrets? secrets]) => ApiClient(base: 'http://x', web: client, secrets: secrets ?? MemorySecrets());
}

Future<LocalDb> memoryDb() {
  sqfliteFfiInit();
  return LocalDb.open(inMemoryDatabasePath, factory: createDatabaseFactoryFfi(noIsolate: true));
}

Future<void> signIn(ApiClient api, [String mobile = '9833300001']) =>
    api.signIn(mobile, '482915', phoneName: 'Redmi', appVersion: '1', newId: () => 'p1');
