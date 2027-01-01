import 'attend.dart';

/// What a school sees, as the server sent it.
class SchoolDesk {
  SchoolDesk(this.json);
  final Map<String, dynamic> json;

  /// Why there is nothing to see, or null.
  String? get blocked => json['blocked'] as String?;
  late final _school = json['school'] as Map<String, dynamic>? ?? const {}, _waste = json['waste'] as Map<String, dynamic>? ?? const {};

  late final Arriving? arriving = _school['arriving'] == null ? null : Arriving(_school['arriving'] as Map<String, dynamic>);
  String? get nextDay => (_school['nextDelivery'] as Map?)?['day'] as String?;
  late final List<Given> deliveries = [for (final d in _school['deliveries'] as List? ?? const []) Given(d as Map<String, dynamic>)];
  late final List<Report> reports = [for (final p in _school['problems'] as List? ?? const []) Report(p as Map<String, dynamic>)];

  /// What came in the month of [day]: as the school confirmed it, or as it was given while that is open.
  int padsOfMonth(String day) => deliveries.where((d) => d.day.startsWith(day.substring(0, 7))).fold(0, (n, d) => n + (d.confirmed ?? d.pads));
  int get receipts => deliveries.where((d) => !d.waiting && d.pads > 0).length;
  int get openReports => reports.where((r) => r.open).length;
  /// The classes of the school, and whether this person may send new numbers of girls.
  late final List<int> classes = [for (final c in _school['classes'] as List? ?? const []) c as int];
  bool get mayCount => _school['canPropose'] == true;

  /// The numbers that count now, those that wait for approval, and the last ones when they were refused.
  late final Girls? girls = _girls('approved'), girlsWaiting = _girls('pending'), girlsRefused = _girls('lastRejected');
  Girls? _girls(String name) => _school[name] == null ? null : Girls(_school[name] as Map<String, dynamic>);

  late final WasteVisit? waiting = _waste['waiting'] == null ? null : WasteVisit(_waste['waiting'] as Map<String, dynamic>);
  late final List<WasteVisit> done = [for (final d in _waste['done'] as List? ?? const []) WasteVisit(d as Map<String, dynamic>)];
}

/// A number of girls for each class.
class Girls {
  Girls(this._j);
  final Map<String, dynamic> _j;
  late final Map<int, int> of = {
    for (final c in ((_j['girls'] as Map).keys.cast<String>().map(int.parse).toList()..sort())) c: (_j['girls'] as Map)['$c'] as int,
  };
  int get total => of.values.fold(0, (a, b) => a + b);
  String? get note => _j['note'] as String?;
}

class Arriving {
  Arriving(this._j);
  final Map<String, dynamic> _j;
  String get day => _j['day'] as String;
  bool get today => _j['today'] == true;
  bool get onTheWay => _j['onTheWay'] == true;
  String? get expectedAt => _j['expectedAt'] as String?;
  int get pads => _j['pads'] as int;
  int get packets => _j['packets'] as int;
  String? get vehicle => _j['vehicleRegNo'] as String?;
  String? get driver => _j['driverName'] as String?;
  String? get staff => _j['staffName'] as String?;
}

/// A delivery as the school sees it.
class Given {
  Given(this._j);
  final Map<String, dynamic> _j;
  int get id => _j['id'] as int;
  String get no => _j['deliveryNo'] as String;
  String get day => _j['givenOn'] as String;
  int get pads => _j['givenPads'] as int;
  int get packets => _j['packets'] as int;
  int get perPacket => _j['padsPerPacket'] as int;
  int? get confirmed => _j['confirmedPads'] as int?;
  int get version => _j['version'] as int;
  bool get waiting => _j['status'] == 'WAITING';
  bool get short => (confirmed ?? pads) < pads;
}

class Report {
  Report(this._j);
  final Map<String, dynamic> _j;
  String get details => _j['details'] as String;
  DateTime get at => DateTime.parse(_j['reportedAt'] as String);
  bool get open => _j['status'] == 'OPEN';
  String? get answer => _j['closingNote'] as String?;
}

class WasteVisit {
  WasteVisit(this._j);
  final Map<String, dynamic> _j;
  String get dueOn => _j['dueOn'] as String;
  bool get late => _j['overdue'] == true;
  String? get who => _j['collectorName'] as String?;
  int get bins => _j['bins'] as int;

  /// Dustbins of it that nobody has been at yet.
  int get left => bins - (_j['answered'] as int? ?? 0);
  int get bags => _j['bags'] as int;
  int get grams => _j['grams'] as int;
  int get missed => _j['notCollected'] as int;
  String? get day => _j['day'] as String?;
}

/// What a hub manager sees.
class HubDesk {
  HubDesk(this.json);
  final Map<String, dynamic> json;

  late final _trips = json['trips'] as Map<String, dynamic>? ?? const {};
  late final List<HubTrip> trips = [for (final t in _trips['now'] as List? ?? const []) HubTrip(t as Map<String, dynamic>)];
  String? get nextTrip => _trips['next'] as String?;
  HubTrip? trip(int id) => trips.where((t) => t.id == id).firstOrNull;

  /// The numbers of the own hub, or null for someone without a hub.
  late final Map<String, dynamic>? stock = ((json['hubs'] as Map?)?['items'] as List?)?.cast<Map<String, dynamic>>().firstOrNull;
  int get perPacket => (json['hubs'] as Map?)?['padsPerPacket'] as int? ?? 1;
  late final List<Map<String, dynamic>> batches = [
    for (final p in (json['stock'] as Map?)?['places'] as List? ?? const [])
      if ((p as Map)['kind'] == 'HUB') ...(p['batches'] as List).cast<Map<String, dynamic>>(),
  ];

  late final List<HubRequest> waiting = [for (final r in json['waiting'] as List? ?? const []) HubRequest(r as Map<String, dynamic>)];
  late final List<HubRequest> toGive = [for (final r in waiting) if (!r.given) r], given = [for (final r in waiting) if (r.given) r];
  late final List<HubRequest> collected = [for (final r in (json['collected'] as Map?)?['items'] as List? ?? const []) HubRequest(r as Map<String, dynamic>)];
  int get collectedTotal => (json['collected'] as Map?)?['total'] as int? ?? 0;

  late final List<Member> team = [for (final m in json['team'] as List? ?? const []) Member(m as Map<String, dynamic>)];
  Member? member(int? id) => team.where((m) => m.id == id).firstOrNull;

  /// Who may be sent for waste.
  late final List<Member> collectors = [for (final m in team) if (m.active && const ['CLEANER', 'DRIVER'].contains(m.role)) m];
  int openJobs(Member m) => given.where((r) => r.collectorId == m.id).length;

  /// The team today; null while the server does not know attendance.
  late final TeamDay? attend = json['attend'] == null ? null : TeamDay(json['attend'] as Map<String, dynamic>);
  late final List<TeamLeave> leaveWaiting = _leave('leaveWaiting'), leaveDone = _leave('leaveDone');
  List<TeamLeave> _leave(String name) => [for (final l in json[name] as List? ?? const []) TeamLeave(l as Map<String, dynamic>)];

  late final List<HubProblem> problems = [for (final p in (json['problems'] as Map?)?['items'] as List? ?? const []) HubProblem(p as Map<String, dynamic>)];
  int get openProblems => (json['problems'] as Map?)?['total'] as int? ?? 0;
}

class HubTrip {
  HubTrip(Map<String, dynamic> j) : _trip = j['trip'] as Map<String, dynamic>, _load = j['load'] as Map<String, dynamic>;
  final Map<String, dynamic> _trip, _load;
  int get id => _trip['id'] as int;
  String get day => _trip['day'] as String;
  String? get vehicle => _trip['vehicleRegNo'] as String?;
  String? get driver => _trip['driverName'] as String?;
  String? get staff => _trip['staffName'] as String?;
  int? get driverId => _trip['driverId'] as int?;
  int? get staffId => _trip['staffId'] as int?;
  bool get loaded => _load['status'] != null;
  int get onVehicle => _load['openPads'] as int;

  /// Without the schools that need nothing.
  late final List<HubStop> stops = [
    for (final s in _load['stops'] as List)
      if ((s as Map)['skipped'] == null)
        HubStop(s.cast<String, dynamic>(), (_trip['stops'] as List).cast<Map>().where((x) => x['id'] == s['stopId']).firstOrNull?['arrive'] as String?),
  ];
  int get done => stops.where((s) => !s.waiting).length;
}

class HubStop {
  HubStop(this._j, this.arrive);
  final Map<String, dynamic> _j;
  final String? arrive;
  Map<String, dynamic>? get _given => _j['delivery'] as Map<String, dynamic>?;
  String get name => _j['name'] as String;
  int get pads => _given?['givenPads'] as int? ?? _j['plannedPads'] as int;
  String? get notServed => _j['notServed'] as String?;
  bool get waiting => _given == null && notServed == null;

  /// WAITING, CONFIRMED, DIFFERENCE, SETTLED or CLOSED once pads were given.
  String? get status => _given?['status'] as String?;
  int get missing => pads - (_given?['confirmedPads'] as int? ?? pads);
}

class HubRequest {
  HubRequest(this._j);
  final Map<String, dynamic> _j;
  int get id => _j['id'] as int;
  String get school => _j['schoolName'] as String;
  String get dueOn => _j['dueOn'] as String;
  bool get late => _j['overdue'] == true;
  int get bins => _j['bins'] as int;
  int? get collectorId => _j['collectorId'] as int?;
  String? get collector => _j['collectorName'] as String?;

  /// Someone who still collects for this hub has it.
  bool get given => collectorId != null && _j['collectorActive'] == true;
  int get bags => _j['bags'] as int;
  int get grams => _j['grams'] as int;
  DateTime? get finishedAt => _j['finishedAt'] == null ? null : DateTime.parse(_j['finishedAt'] as String);
}

class Member {
  Member(this._j);
  final Map<String, dynamic> _j;
  int get id => _j['id'] as int;
  String get name => _j['name'] as String;
  String get role => _j['role'] as String;
  String? get mobile => _j['mobile'] as String?;
  bool get active => _j['active'] == true;
  String? get phone => _j['phoneName'] as String?;
}

class HubProblem {
  HubProblem(this._j);
  final Map<String, dynamic> _j;

  /// The server ends the others itself, when what they are about is settled.
  static const _ownEnd = {'STOCK_DIFFERENCE', 'DELIVERY_DIFFERENCE', 'DELIVERY_NOT_CONFIRMED', 'WASTE_DIFFERENCE', 'WASTE_OVERNIGHT'};

  int get id => _j['id'] as int;
  int get version => _j['version'] as int;
  String get type => _j['type'] as String;
  String get typeLabel => _j['typeLabel'] as String;
  String? get school => _j['schoolName'] as String?;
  String get details => _j['details'] as String? ?? '';
  DateTime get at => DateTime.parse(_j['reportedAt'] as String);
  bool get closable => !_ownEnd.contains(type);
}
