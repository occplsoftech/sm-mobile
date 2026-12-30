// Attendance and leave as the server tells them. The JSON is kept as it came, because that is what the phone stores.

String _two(int n) => '$n'.padLeft(2, '0');

/// The day of a moment by the clock of the phone: 2026-12-30.
String dayOf(DateTime at) {
  final d = at.toLocal();
  return '${d.year}-${_two(d.month)}-${_two(d.day)}';
}

/// The day [by] days after this one.
String dayAfter(String day, [int by = 1]) {
  final d = DateTime.parse(day);
  return dayOf(DateTime(d.year, d.month, d.day + by));
}

/// Work that ends before this hour belongs to the day before.
const nightEnds = 4;

/// Someone's own month.
class Mine {
  Mine(this.json);
  final Map<String, dynamic> json;

  String get month => json['month'] as String;
  late final AttendDay today = AttendDay(json['today'] as Map<String, dynamic>);

  /// The last day on which the end was not marked.
  String? get forgot => json['forgot'] as String?;
  String get start => json['start'] as String;
  bool get selfie => json['selfie'] == true;
  late final List<AttendDay> days = [for (final d in json['days'] as List) AttendDay(d as Map<String, dynamic>)];
  int sum(String name) => (json['sums'] as Map)[name] as int;
  late final List<LeaveAsked> leaves = [for (final l in json['leaves'] as List) LeaveAsked(l as Map<String, dynamic>)];

  AttendDay? day(String iso) => today.day == iso ? today : days.where((d) => d.day == iso).firstOrNull;

  /// The same with this day as the server last told it.
  Mine withDay(Map<String, dynamic> newer) {
    Object? pick(Object? d) => d is Map && d['day'] == newer['day'] ? newer : d;
    return Mine({...json, 'today': pick(json['today']), 'days': [for (final d in json['days'] as List) pick(d)]});
  }
}

class AttendDay {
  AttendDay(this._j);
  final Map<String, dynamic> _j;
  String get day => _j['day'] as String;

  /// NONE, WAITING, WORKING, PRESENT, HALF, SHORT, NO_START, NO_END, EXTRA, OFF, LEAVE or ABSENT.
  String get state => _j['state'] as String;
  bool get late => _j['late'] == true;
  int? get minutes => _j['minutes'] as int?;
  late final AttendMark? start = _mark('in'), end = _mark('out');
  String? get holiday => _j['holiday'] as String?;
  int? get photo => _j['photoFileId'] as int?;

  /// What a manager should look at: FAR, NO_PLACE, FAKE_PLACE, CLOCK, NO_PHOTO, SHORT, NO_START, NO_END.
  List<String> get looks => (_j['looks'] as List? ?? const []).cast<String>();
  int get version => _j['version'] as int? ?? 0;

  AttendMark? _mark(String name) => _j[name] == null ? null : AttendMark(_j[name] as Map<String, dynamic>);
}

class AttendMark {
  AttendMark(this._j);
  final Map<String, dynamic> _j;
  DateTime get at => DateTime.parse(_j['at'] as String).toLocal();
  bool get sentLater => _j['sentLater'] == true;
  bool get byHand => _j['byHand'] == true;
  int? get metres => _j['distanceM'] as int?;
  String? get place => _j['place'] as String?;
  bool? get near => _j['near'] as bool?;
}

class LeaveAsked {
  LeaveAsked(this._j);
  final Map<String, dynamic> _j;
  int get id => _j['id'] as int;
  String get first => _j['first'] as String;
  String get last => _j['last'] as String;
  int get days => _j['days'] as int;

  /// CASUAL, SICK or OTHER.
  String get kind => _j['kind'] as String;
  String get reason => _j['reason'] as String;

  /// WAITING, YES, NO or BACK.
  String get status => _j['status'] as String;
  String? get note => _j['note'] as String?;
  int get version => _j['version'] as int;
}

/// The team of a hub on one day.
class TeamDay {
  TeamDay(this._j);
  final Map<String, dynamic> _j;
  String get day => _j['day'] as String;
  String? get holiday => _j['holiday'] as String?;
  int count(String name) => _j[name] as int;
  late final List<PersonDay> people = [for (final p in _j['people'] as List) PersonDay(p as Map<String, dynamic>)];
  PersonDay? person(int id) => people.where((p) => p.id == id).firstOrNull;
}

class PersonDay {
  PersonDay(this._j);
  final Map<String, dynamic> _j;
  int get id => _j['id'] as int;
  String get name => _j['name'] as String;
  String get role => _j['role'] as String;
  String? get mobile => _j['mobile'] as String?;
  late final AttendDay day = AttendDay(_j['day'] as Map<String, dynamic>);

  /// A trip of this person is out or done, though nothing was marked.
  bool get onTrip => _j['onTrip'] == true;
  bool get toLook => day.looks.isNotEmpty || onTrip;
}

/// A leave that someone of the team asked for.
class TeamLeave {
  TeamLeave(this._j);
  final Map<String, dynamic> _j;
  String get name => _j['name'] as String;
  late final LeaveAsked leave = LeaveAsked(_j['leave'] as Map<String, dynamic>);
}
