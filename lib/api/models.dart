/// What the server sends about trips. The JSON is kept as it came, because that is what the phone stores.
class FieldTrips {
  FieldTrips(this.json);
  final Map<String, dynamic> json;

  /// All trips known to the phone, in the order of their days: today's, late ones, and the next one.
  late final List<Trip> all = [
    for (final t in json['trips'] as List? ?? const []) Trip(t as Map<String, dynamic>),
    if (json['next'] != null) Trip(json['next'] as Map<String, dynamic>),
  ];

  Trip? trip(int id) => all.where((t) => t.id == id).firstOrNull;

  /// The same list with this trip as the server last told it.
  FieldTrips withTrip(Map<String, dynamic> newer) {
    Object? pick(Object? t) => t is Map && t['id'] == newer['id'] ? newer : t;
    return FieldTrips({...json, 'trips': [for (final t in json['trips'] as List? ?? const []) pick(t)], 'next': pick(json['next'])});
  }
}

class Trip {
  Trip(this.json);
  final Map<String, dynamic> json;

  int get id => json['id'] as int;
  String get day => json['day'] as String;
  String? get routeName => json['routeName'] as String?;
  String get hubName => json['hubName'] as String? ?? '';
  double? get hubLat => (json['hubLat'] as num?)?.toDouble();
  double? get hubLng => (json['hubLng'] as num?)?.toDouble();
  String? get vehicle => json['vehicleRegNo'] as String?;
  String? get driver => json['driverName'] as String?;
  String? get staff => json['staffName'] as String?;
  bool get loaded => json['loaded'] == true;
  bool get departed => json['departedAt'] != null;
  /// Why its people did not start it, as one of them said; null from an older server.
  String? get notStarted => json['notStarted'] as String?;
  DateTime? get departedAt => _at(json['departedAt']);
  int get version => json['tripVersion'] as int;
  int get totalPads => json['totalPads'] as int? ?? 0;
  /// Null from an older server.
  int? get cartons => json['totalCartons'] as int?;
  int get perPacket => json['padsPerPacket'] as int? ?? 1;
  late final List<Stop> stops = [for (final s in json['stops'] as List? ?? const []) Stop(s as Map<String, dynamic>)];

  Stop? stop(int id) => stops.where((s) => s.id == id).firstOrNull;
}

DateTime? _at(Object? iso) => iso == null ? null : DateTime.parse(iso as String).toLocal();

enum StopStatus { waiting, delivered, notServed, skipped }

class Stop {
  Stop(this.json);
  final Map<String, dynamic> json;

  int get id => json['stopId'] as int;
  String? get orderNo => json['orderNo'] as String?;
  int get seq => json['seq'] as int;
  String get udise => json['udise'] as String;
  String get name => json['name'] as String;
  String? get address => json['address'] as String?;
  String? get expectedAt => json['expectedAt'] as String?;
  String? get opens => json['opens'] as String?;
  String? get closes => json['closes'] as String?;
  int get girls => json['girls'] as int? ?? 0;
  int get pads => json['pads'] as int? ?? 0;
  int get packets => json['packets'] as int? ?? 0;

  /// Null from an older server.
  int? get cartons => json['cartons'] as int?;
  String? get reason => json['reason'] as String?;
  double? get lat => (json['lat'] as num?)?.toDouble();
  double? get lng => (json['lng'] as num?)?.toDouble();
  String? get contactName => json['contactName'] as String?;
  String? get contactPhone => json['contactPhone'] as String?;
  String? get deliveryNo => json['deliveryNo'] as String?;
  int? get givenPads => json['givenPads'] as int?;
  DateTime? get deliveredAt => _at(json['deliveredAt']);
  /// Where the handover photo was taken, in words; null when that is not known, and from an older server.
  String? get photoAddress => json['photoAddress'] as String?;
  bool? get locationOk => json['locationOk'] as bool?;

  StopStatus get status => switch (json['status']) {
        'DELIVERED' => StopStatus.delivered,
        'NOT_SERVED' => StopStatus.notServed,
        'SKIPPED' => StopStatus.skipped,
        _ => StopStatus.waiting,
      };
}
