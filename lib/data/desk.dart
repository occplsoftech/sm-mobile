import '../api/api_client.dart';

/// People who look after a school or a hub: they see what the server knows, and what they do needs the network.
const deskRoles = {'PRINCIPAL', 'SCHOOL_STAFF', 'MANAGER'};

/// Everything their pages show, in one piece, so that the phone can show it again without network.
Future<Map<String, dynamic>> loadDesk(ApiClient api, String role, DateTime now) => role == 'MANAGER' ? _hub(api, now) : _school(api);

Future<Map<String, dynamic>> _school(ApiClient api) async {
  try {
    final all = await Future.wait([api.get('/api/smart/my-school'), api.get('/api/smart/my-school/waste-requests')]);
    return {'school': all[0], 'waste': all[1]};
  } on Refused catch (e) {
    if (e.status != 409) rethrow;
    return {'blocked': e.reason};
  }
}

Future<Map<String, dynamic>> _hub(ApiClient api, DateTime now) async {
  String day(DateTime d) => d.toIso8601String().substring(0, 10);
  final today = day(now), months = {today.substring(0, 7), day(DateTime(now.year, now.month, now.day - 1)).substring(0, 7)};
  final all = await Future.wait<Object?>([
    _trips(api, months, today),
    api.get('/api/smart/stock'),
    api.get('/api/smart/stock/hubs'),
    _pages(api, '/api/smart/collect/requests?status=WAITING'),
    api.get('/api/smart/collect/requests?status=COLLECTED&page=0'),
    api.get('/api/smart/team'),
    api.get('/api/smart/problems?status=OPEN&page=0'),
    _known(api, '/api/smart/attendance/day'),
    _known(api, '/api/smart/leave?waiting=true'),
    _known(api, '/api/smart/leave?waiting=false'),
  ]);
  return {'trips': all[0], 'stock': all[1], 'hubs': all[2], 'waiting': all[3], 'collected': all[4], 'team': all[5], 'problems': all[6],
    'attend': all[7], 'leaveWaiting': all[8], 'leaveDone': all[9]};
}

/// Null from a server that does not have this address yet.
Future<Object?> _known(ApiClient api, String path) async {
  try {
    return await api.get(path);
  } on Refused catch (r) {
    if (r.status == 404) return null;
    rethrow;
  }
}

/// Today's trips and those of earlier days that are still out, with what is on the vehicle; and the day of the next one.
Future<Map<String, dynamic>> _trips(ApiClient api, Set<String> months, String today) async {
  final found = [
    for (final m in await Future.wait([for (final m in months) api.get('/api/smart/trips?month=$m')])) ...(m as List).cast<Map<String, dynamic>>(),
  ].where((t) => t['status'] != 'CANCELLED').toList()..sort((a, b) => (a['day'] as String).compareTo(b['day'] as String));
  int by(Map<String, dynamic> t) => (t['day'] as String).compareTo(today);
  final now = [for (final t in found) if (by(t) == 0 || (by(t) < 0 && t['status'] == 'STARTED')) t];
  return {
    'now': await Future.wait([for (final t in now) api.get('/api/smart/trips/${t['id']}/load').then((l) => {'trip': t, 'load': l})]),
    'next': found.where((t) => by(t) > 0).firstOrNull?['day'],
  };
}

/// All pages of a list; it ends when a page brings nothing, however much the total says.
Future<List<dynamic>> _pages(ApiClient api, String path) async {
  final all = <dynamic>[];
  for (var page = 0;; page++) {
    final p = await api.get('$path&page=$page') as Map<String, dynamic>, items = p['items'] as List;
    all.addAll(items);
    if (items.isEmpty || all.length >= (p['total'] as int)) return all;
  }
}
