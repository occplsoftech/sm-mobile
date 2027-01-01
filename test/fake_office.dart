import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'api_client_test.dart' show json;

/// The addresses of a school and of a hub manager as the server has them, refusals included.
class FakeOffice {
  FakeOffice(this.role);
  final String role;
  bool online = true, leftProgramme = false;

  /// What was changed: address and body.
  final List<(String, Map<String, dynamic>)> sent = [];

  /// Answers the next change with this refusal.
  (int, Map<String, dynamic>)? refuse;

  // ---- the school

  Map<String, dynamic>? arriving = {
    'day': '2026-12-30', 'today': true, 'onTheWay': false, 'orderNo': 'OR-2026-00001', 'expectedAt': '09:01', 'pads': 3424, 'packets': 428,
    'vehicleRegNo': 'MH00DM0001', 'driverName': 'Ganesh Patil', 'staffName': 'Sunita Shinde',
  };
  Map<String, dynamic>? nextDelivery;
  bool? canPropose = true;
  Map<String, dynamic>? approved = {'girls': {'8': 30, '9': 28}, 'total': 58, 'note': null}, pending, lastRejected;
  List<Map<String, dynamic>> deliveries = [];
  List<Map<String, dynamic>> problems = [];
  Map<String, dynamic>? wasteWaiting = {
    'requestNo': 'WR-2026-00004', 'dueOn': '2026-12-31', 'overdue': false, 'collectorName': 'Santosh Kamble', 'bins': 2, 'answered': 0, 'bags': 0,
    'grams': 0, 'bagsNotWeighed': 0, 'notCollected': 0, 'day': null,
  };
  List<Map<String, dynamic>> wasteDone = [
    {'requestNo': 'WR-2026-00001', 'dueOn': '2026-12-29', 'overdue': false, 'collectorName': 'Santosh Kamble', 'bins': 2, 'answered': 2, 'bags': 3,
      'grams': 1400, 'bagsNotWeighed': 0, 'notCollected': 0, 'day': '2026-12-29'},
  ];

  static Map<String, dynamic> delivery(int id, {String status = 'WAITING', int? confirmed}) => {
        'id': id, 'deliveryNo': 'DL-2026-0000$id', 'givenOn': '2026-12-30', 'givenPads': 3424, 'packets': 428, 'padsPerPacket': 8, 'leftPads': 0,
        'confirmedPads': confirmed, 'status': status, 'closedByRole': null, 'version': 4, 'atHub': false,
      };

  Map<String, dynamic> _school() => {
        'udise': '27960000010', 'name': 'Rajmata High School', 'hubName': 'Test Hub', 'nextDelivery': nextDelivery, 'arriving': arriving,
        'deliveries': deliveries, 'problems': problems, 'classes': [8, 9], 'canPropose': canPropose, 'approved': approved, 'pending': pending, 'lastRejected': lastRejected,
        'bins': [{'binNo': 1, 'washroom': 'Ground floor', 'status': 'FITTED'}],
      };

  Map<String, dynamic> _receipt(int id) => {
        'deliveryNo': 'DL-2026-0000$id', 'foundation': 'Aarogya ani Paryavaran Social Welfare Foundation', 'school': 'Rajmata High School',
        'udise': '27960000010', 'address': 'Kurla', 'hub': 'Test Hub', 'givenOn': '2026-12-30',
        'batches': [{'batchNo': 'DEMO-1', 'expiresOn': '2028-05-29', 'pads': 3424}], 'givenPads': 3424, 'packets': 428, 'padsPerPacket': 8,
        'leftPads': 0, 'confirmedPads': 3424, 'status': 'CONFIRMED', 'confirmedByRole': 'PRINCIPAL', 'confirmedAt': '2026-12-30T05:30:00Z',
        'closedByRole': null, 'closedAt': null, 'how': 'APP', 'atHub': false,
      };

  // ---- the hub

  String? loadStatus = 'LOADED';
  List<String> tripDays = ['2026-12-30'];

  static Map<String, dynamic> _given(String status, int given, int? confirmed) =>
      {'status': status, 'givenPads': given, 'confirmedPads': confirmed, 'openPads': given - (confirmed ?? 0)};

  List<Map<String, dynamic>> _trips(String month) => [
        for (final (i, d) in tripDays.indexed)
          if (d.startsWith(month))
            {
              'id': 5 + i, 'day': d, 'status': 'STARTED', 'routeName': null, 'hubName': 'Test Hub', 'vehicleRegNo': 'MH00DM0001',
              'driverName': 'Ganesh Patil', 'staffName': 'Sunita Shinde', 'driverId': 31, 'staffId': 32,
              'stops': [for (final (n, at) in const ['09:00', '09:20', '09:01', '09:21'].indexed) {'id': 51 + n, 'arrive': at}],
            },
      ];

  Map<String, dynamic> _load(int id) {
    Map<String, dynamic> stop(int n, String name, int pads, {Map<String, dynamic>? delivery, String? notServed, String? skipped}) =>
        {'stopId': 50 + n, 'name': name, 'plannedPads': pads, 'packets': pads ~/ 8, 'delivery': delivery, 'notServed': notServed, 'skipped': skipped, 'stopStatus': 'PENDING'};
    final out = loadStatus != null;
    return {
      'trip': {'id': id}, 'status': loadStatus, 'totalPads': 12608, 'openPads': out ? 6520 : 0,
      'stops': [
        stop(1, 'Savitribai School', 3152, delivery: out ? _given('DIFFERENCE', 3152, 3088) : null),
        stop(2, 'ZP Kanya School', 2920, delivery: out ? _given('CONFIRMED', 2920, 2920) : null),
        stop(3, 'Rajmata High School', 3424),
        stop(4, 'Adarsh School', 3104),
      ],
    };
  }

  static Map<String, dynamic> request(int id, String school, {int bins = 1, String due = '2026-12-31', int? to, String? name}) => {
        'id': id, 'requestNo': 'WR-2026-0000$id', 'schoolName': school, 'dueOn': due, 'overdue': due.compareTo('2026-12-30') < 0, 'status': 'WAITING', 'collectorId': to, 'collectorName': name,
        'collectorActive': to != null, 'bins': bins, 'answered': 0, 'bags': 0, 'grams': 0, 'bagsNotWeighed': 0, 'finishedAt': null, 'version': 0,
      };

  List<Map<String, dynamic>> waiting = [
    request(1, 'Zashi Rani School', bins: 2), request(2, 'Dnyandeep School'), request(3, 'Shantiniketan School', due: '2027-01-02'),
    request(4, 'Adarsh School', to: 33, name: 'Santosh Kamble'),
  ];

  static Map<String, dynamic> member(int id, String name, String role, {String? phone, bool active = true}) => {
        'id': id, 'name': name, 'role': role, 'mobile': '98200000$id', 'active': active, 'phoneName': phone, 'phoneSeenAt': null,
      };

  List<Map<String, dynamic>> team = [
    member(31, 'Ganesh Patil', 'DRIVER'), member(32, 'Sunita Shinde', 'MAITRIN', phone: 'Redmi 9A'), member(33, 'Santosh Kamble', 'CLEANER'),
    member(34, 'Mina Pawar', 'CLEANER'), member(35, 'Old Cleaner', 'CLEANER', active: false),
  ];
  List<Map<String, dynamic>> openProblems = [
    {'id': 9, 'type': 'SCHOOL_REPORT', 'typeLabel': 'Reported by the school', 'schoolName': 'Adarsh School', 'details': 'A dustbin is broken. The lid is off',
      'reportedBy': '9000000022', 'reportedAt': '2026-12-30T04:00:00Z', 'status': 'OPEN', 'version': 2},
    {'id': 8, 'type': 'DELIVERY_DIFFERENCE', 'typeLabel': 'Delivery difference', 'schoolName': 'Savitribai School', 'details': 'DL-2026-00001: 3,152 pads given, 3,088 confirmed',
      'reportedBy': 'Principal', 'reportedAt': '2026-12-30T04:10:00Z', 'status': 'OPEN', 'version': 0},
  ];

  // ---- attendance of the team; an older server has none

  bool attends = false;
  static Map<String, dynamic> dayOf(String day, String state, {String? start, String? end, bool late = false, List<String> looks = const [], int? metres, int version = 1}) {
    Map<String, dynamic>? mark(String? hm, int? far) => hm == null ? null
        : {'at': DateTime.parse('$day $hm:00').toUtc().toIso8601String(), 'sentLater': false, 'byHand': false, 'distanceM': far, 'place': far == null ? null : 'Test Hub', 'near': far == null ? null : far < 300};
    return {'day': day, 'state': state, 'late': late, 'minutes': null, 'in': mark(start, metres), 'out': mark(end, null), 'holiday': null, 'photoFileId': null, 'looks': looks, 'version': start == null ? 0 : version};
  }

  static Map<String, dynamic> person(int id, String name, String role, Map<String, dynamic> day, {bool onTrip = false}) =>
      {'id': id, 'name': name, 'role': role, 'mobile': '98200000$id', 'hubId': 1, 'hubName': 'Test Hub', 'day': day, 'onTrip': onTrip};

  late List<Map<String, dynamic>> present = [
    person(33, 'Santosh Kamble', 'CLEANER', dayOf('2026-12-30', 'WORKING', start: '09:41', late: true, looks: ['FAR'], metres: 2400)),
    person(31, 'Ganesh Patil', 'DRIVER', dayOf('2026-12-30', 'WORKING', start: '09:32', late: true, metres: 20)),
    person(32, 'Sunita Shinde', 'MAITRIN', dayOf('2026-12-30', 'WORKING', start: '08:52', metres: 20)),
    person(34, 'Mina Pawar', 'CLEANER', dayOf('2026-12-30', 'WAITING')),
  ];

  Map<String, dynamic> _teamDay(String day) {
    final people = day == '2026-12-30' ? present : [person(33, 'Santosh Kamble', 'CLEANER', dayOf(day, 'NO_END', start: '09:00', looks: ['NO_END']))];
    int of(String state) => people.where((p) => (p['day'] as Map)['state'] == state).length;
    return {'day': day, 'holiday': null, 'here': people.where((p) => (p['day'] as Map)['in'] != null).length, 'notYet': of('WAITING'), 'absent': of('ABSENT'), 'late': 2, 'leave': 0,
      'toCheck': 1, 'leaveWaiting': leaves.length, 'people': people};
  }

  static Map<String, dynamic> leave(int id, String name, String status) => {
        'personId': 32, 'name': name, 'role': 'MAITRIN', 'hubName': 'Test Hub',
        'leave': {'id': id, 'first': '2027-01-04', 'last': '2027-01-05', 'days': 2, 'kind': 'CASUAL', 'reason': 'A wedding at home', 'status': status, 'note': null, 'answeredBy': null,
          'createdAt': '2026-12-30T04:00:00Z', 'version': 3},
      };
  List<Map<String, dynamic>> leaves = [leave(1, 'Sunita Shinde', 'WAITING'), leave(2, 'Mina Pawar', 'WAITING')], leavesDone = [leave(3, 'Ganesh Patil', 'YES')];

  late final MockClient client = MockClient((r) async {
    if (!online) throw http.ClientException('off');
    final path = r.url.path, q = r.url.queryParameters;
    if (path.startsWith('/api/app/auth/')) {
      return json({'accessToken': 'a', 'refreshToken': 'r', 'name': role == 'MANAGER' ? 'Anil Kadam' : 'Mrs. Naik', 'role': role, 'mobile': '9000000021',
        'hubName': role == 'MANAGER' ? 'Test Hub' : null, 'schoolName': role == 'MANAGER' ? null : 'Rajmata High School'});
    }
    if (r.method != 'GET') {
      final body = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body) as Map<String, dynamic>, no = refuse;
      if (no != null) {
        refuse = null;
        return json(no.$2, no.$1);
      }
      sent.add((path, body));
      return _change(path, body);
    }
    if (role == 'MANAGER') {
      return switch (path) {
        '/api/smart/trips' => json(_trips(q['month']!)),
        '/api/smart/stock' => json({'places': [{'kind': 'HUB', 'id': 1, 'name': 'Test Hub', 'pads': 35400, 'packets': 4425,
          'batches': [{'batchNo': 'DEMO-1', 'expiresOn': '2028-05-29', 'pads': 35400, 'expiring': false, 'expired': false}]}], 'padsPerPacket': 8}),
        '/api/smart/stock/hubs' => json({'items': [{'hubId': 1, 'hubName': 'Test Hub', 'atHub': 35400, 'expiredPads': 0, 'coming': 0, 'inTransit': 2984,
          'deliveredMonth': 9616, 'needPads': 39264, 'shortPads': 5832}], 'month': '2026-12', 'padsPerPacket': 8}),
        '/api/smart/collect/requests' => q['status'] == 'WAITING'
            ? json({'items': waiting.skip(2 * int.parse(q['page']!)).take(2).toList(), 'total': waiting.length, 'page': 0, 'size': 2})
            : json({'items': [{...request(7, 'Rajmata High School', to: 33, name: 'Santosh Kamble'), 'status': 'COLLECTED', 'bags': 3, 'grams': 1400, 'finishedAt': '2026-12-29T06:00:00Z'}],
                'total': 3, 'page': 0, 'size': 50}),
        '/api/smart/attendance/day' when attends => json(_teamDay(q['day'] ?? '2026-12-30')),
        '/api/smart/leave' when attends => json(q['waiting'] == 'true' ? leaves : leavesDone),
        _ when path.contains('/attendance/people/') => json({'person': present.firstWhere((p) => path.contains('/${p['id']}/')), 'in': null, 'out': null, 'changes': <Object>[]}),
        '/api/smart/team' => json(team),
        '/api/smart/problems' => json({'items': openProblems, 'total': openProblems.length, 'page': 0, 'size': 50}),
        _ when path.endsWith('/load') => json(_load(int.parse(r.url.pathSegments[3]))),
        _ => json({'message': 'Not found'}, 404),
      };
    }
    if (leftProgramme) return json({'message': 'This school is not in the programme now'}, 409);
    return switch (path) {
      '/api/smart/my-school' => json(_school()),
      '/api/smart/my-school/waste-requests' => json({'waiting': wasteWaiting, 'done': wasteDone}),
      _ when path.endsWith('/receipt') => json(_receipt(int.parse(r.url.pathSegments[3]))),
      _ => json({'message': 'Not found'}, 404),
    };
  });

  http.Response _change(String path, Map<String, dynamic> body) {
    if (path.endsWith('/confirm')) {
      final id = int.parse(path.split('/')[5]), pads = body['pads'] as int;
      deliveries = [for (final d in deliveries) d['id'] == id ? {...d, 'confirmedPads': pads, 'status': pads == d['givenPads'] ? 'CONFIRMED' : 'DIFFERENCE'} : d];
      return json(deliveries.firstWhere((d) => d['id'] == id));
    }
    if (path.endsWith('/my-school/counts')) {
      pending = {'girls': body['girls'], 'total': 0, 'note': null};
      return json(pending, 201);
    }
    if (path.endsWith('/my-school/problems')) {
      problems = [{'id': 1, 'details': body['details'], 'reportedAt': '2026-12-30T04:00:00Z', 'status': 'OPEN', 'closingNote': null}, ...problems];
      return json(problems.first, 201);
    }
    if (path.endsWith('/assign')) {
      final ids = body['ids'] as List;
      waiting = [for (final w in waiting) ids.contains(w['id']) ? {...w, 'collectorId': body['collectorId'], 'collectorName': 'Mina Pawar', 'collectorActive': true} : w];
      return json({'assigned': ids.length});
    }
    if (path.contains('/attendance/people/')) {
      final id = int.parse(path.split('/')[5]), day = path.split('/')[6], start = body['in'] as String?;
      final old = present.firstWhere((p) => p['id'] == id), now = {...old, 'day': dayOf(day, start == null ? 'ABSENT' : 'WORKING', start: start, end: body['out'] as String?)};
      if (day == '2026-12-30') present = [for (final p in present) p == old ? now : p];
      return json({'person': now, 'in': null, 'out': null, 'changes': <Object>[]});
    }
    if (path.endsWith('/checked')) {
      final ids = body['people'] as List;
      present = [for (final p in present) ids.contains(p['id']) ? {...p, 'day': {...p['day'] as Map, 'looks': <String>[]}} : p];
      return http.Response('', 204);
    }
    if (path.endsWith('/answer')) {
      final l = leaves.firstWhere((l) => path.contains('/${(l['leave'] as Map)['id']}/'));
      leaves = [for (final x in leaves) if (x != l) x];
      leavesDone = [{...l, 'leave': {...l['leave'] as Map, 'status': body['yes'] == true ? 'YES' : 'NO'}}, ...leavesDone];
      return json(leavesDone.first);
    }
    if (path.endsWith('/close')) openProblems = [for (final p in openProblems) if (!path.contains('/${p['id']}/')) p];
    if (path.endsWith('/release')) team = [for (final m in team) path.contains('/${m['id']}/') ? {...m, 'phoneName': null} : m];
    return path.contains('/team/') ? http.Response('', 204) : json({});
  }
}
