import '../api/models.dart';
import '../api/waste.dart';
import '../data/sync.dart';
import '../device/place.dart' show metres;
import '../i18n/texts.dart';

/// How a school stands on the map: [next] is the first one that waits.
enum PointState { done, missed, next, waiting }

/// One school of the day's way, in the order it is visited.
class MapPoint {
  const MapPoint({required this.no, required this.name, required this.state, this.lat, this.lng, this.phone, this.stop, this.job});
  final int no;
  final String name;
  final PointState state;
  final double? lat, lng;
  final String? phone;

  /// One of the two: a school of a trip, or a school whose waste is collected.
  final Stop? stop;
  final WasteJob? job;

  bool get placed => lat != null && lng != null;
  bool get finished => state == PointState.done || state == PointState.missed;

  double metresFrom(double fromLat, double fromLng) => metres(fromLat, fromLng, lat!, lng!);
}

/// The schools of a trip, without those that get nothing. A number is the school's own number on the trip.
List<MapPoint> tripPoints(Sync sync, Trip trip) {
  final views = [for (final x in trip.stops) if (sync.view(x).status != StopStatus.skipped) (x, sync.view(x).status)];
  final next = views.where((v) => v.$2 == StopStatus.waiting).firstOrNull?.$1.id;
  return [
    for (final (x, status) in views)
      MapPoint(no: x.seq, name: x.name, lat: x.lat, lng: x.lng, phone: x.contactPhone, stop: x, state: switch (status) {
        StopStatus.delivered => PointState.done,
        StopStatus.notServed => PointState.missed,
        _ => x.id == next ? PointState.next : PointState.waiting,
      }),
  ];
}

/// The schools whose waste is collected, in the order of the work.
List<MapPoint> wastePoints(Sync sync) {
  final jobs = sync.waste?.jobs ?? const <WasteJob>[], next = jobs.where((j) => !sync.finished(j)).firstOrNull?.id;
  return [
    for (final (i, j) in jobs.indexed)
      MapPoint(no: i + 1, name: j.school, lat: j.lat, lng: j.lng, phone: j.contactPhone, job: j,
          state: sync.finished(j) ? PointState.done : j.id == next ? PointState.next : PointState.waiting),
  ];
}

/// The lines from place to place: first those already travelled, then those still ahead. They show the order, not the road.
(List<List<(double, double)>>, List<List<(double, double)>>) mapLines((double, double)? hub, List<MapPoint> points) {
  final behind = <List<(double, double)>>[], ahead = <List<(double, double)>>[];
  var from = hub;
  for (final p in points.where((p) => p.placed)) {
    final to = (p.lat!, p.lng!);
    if (from != null) (p.finished ? behind : ahead).add([from, to]);
    from = to;
  }
  return (behind, ahead);
}

/// "450 m" or "115.76 km", as the crow flies. Metres only under a kilometre, and not finer than [step].
String farText(Texts t, double metres, {int step = 10}) {
  final m = (metres / step).round() * step;
  return m < 1000 ? t('mFar', m) : t('kmFar', (metres / 1000).toStringAsFixed(2));
}
