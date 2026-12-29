import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_maitrin/api/api_client.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'api_client_test.dart' show MemorySecrets, json;

const locked = 'Someone else is changing this right now. Try again.';

/// The field addresses as the server has them: versions, request keys and refusals included.
class FakeServer {
  Map<String, dynamic>? startBody;
  bool online = true, pinNeeded = false, loaded = true, departed = false;

  /// The next change is saved but its answer never arrives.
  bool loseAnswer = false;
  int version = 3, pads = 80;
  String? refuseWith;
  int refuseStatus = 400;
  Future<void> Function()? onTrips;
  final Map<int, Map<String, dynamic>> stops = {
    11: {'status': 'WAITING'}, 12: {'status': 'WAITING'},
  };
  final Map<String, String> keys = {};
  final List<String> log = [];
  final List<Map<String, String>> forms = [];

  Map<String, dynamic> trip() => {
        'id': 5, 'day': '2026-12-30', 'status': 'STARTED', 'routeName': null, 'hubName': 'Kurla School', 'vehicleRegNo': 'MH01AB1234',
        'driverName': 'Ramesh', 'staffName': 'Asha', 'loaded': loaded, 'departedAt': departed ? '2026-12-30T03:30:00Z' : null,
        'answered': false, 'tripVersion': version, 'totalPads': pads * 2, 'padsPerPacket': 8,
        'stops': [
          for (final s in stops.entries)
            {'stopId': s.key, 'orderNo': 'OR-2026-000${s.key}', 'seq': s.key - 10, 'udise': '279600000${s.key}', 'name': 'School ${s.key}',
              'address': 'Kurla, 400070', 'expectedAt': '09:30', 'opens': '08:00', 'closes': '17:00', 'girls': 5, 'pads': pads,
              'packets': pads ~/ 8, 'lat': 19.07, 'lng': 72.88, 'contactName': 'Mrs. Naik', 'contactPhone': '9820000001', ...s.value},
        ],
      };

  late final MockClient client = MockClient((r) async {
    if (!online) throw http.ClientException('off');
    final path = r.url.path;
    if (path.startsWith('/api/app/auth/')) {
      if (pinNeeded && path.endsWith('/refresh')) return json({'message': 'Session expired'}, 401);
      final mobile = path.endsWith('/pin') ? (jsonDecode(r.body) as Map)['mobile'] : '9833300001';
      return json({'accessToken': 'a', 'refreshToken': 'r', 'name': 'Asha', 'role': 'MAITRIN', 'mobile': mobile, 'hubName': 'Kurla'});
    }
    if (pinNeeded) return http.Response('', 401);
    if (path.endsWith('/trips')) {
      final now = json({'day': '2026-12-30', 'trips': [trip()], 'next': null});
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
    if (what == 'not-served') {
      final b = jsonDecode(r.body) as Map;
      if (b['tripVersion'] != version) return no('Someone else changed this. Reload and try again.');
      if (stops[id]!['status'] == 'DELIVERED') return no('This school is no longer waiting on this trip.');
      stops[id] = {'status': 'NOT_SERVED', 'reason': b['reason']};
      version++;
      return json(trip());
    }
    final form = {
      for (final m in RegExp(r'name="(\w+)"\r\n\r\n(.*?)\r\n', dotAll: true).allMatches(latin1.decode(r.bodyBytes))) m[1]!: m[2]!,
    };
    final contents = '$id $form', key = r.headers['X-Request-Key']!;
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
