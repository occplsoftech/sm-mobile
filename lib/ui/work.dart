import '../api/models.dart';
import '../api/waste.dart';
import '../data/sync.dart';

/// One thing to do: start a trip, serve a school of it, or empty the dustbins of a school.
class Work {
  const Work.start(Trip this.trip) : stop = null, job = null;
  const Work.stop(Trip this.trip, Stop this.stop) : job = null;
  const Work.waste(WasteJob this.job) : trip = null, stop = null;
  final Trip? trip;
  final Stop? stop;
  final WasteJob? job;

  String get day => job?.dueOn ?? trip!.day;

  /// The school, or null for the start of a trip.
  String? get school => job?.school ?? stop?.name;
}

/// What is left to do, the next thing first: the trips up to [today], then the waste. A trip whose pads are not loaded
/// cannot be started, so it does not stand in the way of other work.
List<Work> todo(Sync sync, String today) {
  final ready = <Work>[], later = <Work>[];
  for (final t in sync.hasTrips ? sync.trips?.all ?? const <Trip>[] : const <Trip>[]) {
    if (t.day.compareTo(today) > 0) continue;
    final stops = [for (final x in t.stops) if (sync.view(x).status == StopStatus.waiting) Work.stop(t, x)];
    if (stops.isEmpty) continue;
    final out = sync.departed(t);
    (t.loaded || out ? ready : later).addAll([if (!out) Work.start(t), ...stops]);
  }
  final waste = [for (final j in sync.hasWaste ? sync.waste?.jobs ?? const <WasteJob>[] : const <WasteJob>[]) if (!sync.finished(j)) Work.waste(j)];
  return [...ready, ...waste, ...later];
}

/// The schools of the trips up to [today], without those that get nothing.
List<(Trip, Stop)> daySchools(Sync sync, String today) => [
      for (final t in sync.hasTrips ? sync.trips?.all ?? const <Trip>[] : const <Trip>[])
        if (t.day.compareTo(today) <= 0) for (final x in t.stops) if (x.status != StopStatus.skipped) (t, x),
    ];

/// What the first page counts for schools; a school that could not be served is done too.
({int done, int left, int pads}) countSchools(Sync sync, String today) {
  final all = daySchools(sync, today), left = all.where((x) => sync.view(x.$2).status == StopStatus.waiting);
  return (done: all.length - left.length, left: left.length, pads: left.fold(0, (n, x) => n + x.$2.pads));
}

/// What it counts for dustbins, also what was not sent yet.
({int done, int left, int bags, int grams}) countBins(Sync sync) {
  var done = 0, left = 0, bags = 0, grams = 0;
  for (final j in sync.hasWaste ? sync.waste?.jobs ?? const <WasteJob>[] : const <WasteJob>[]) {
    for (final b in sync.bins(j)) {
      if (b.done) {
        done++;
        bags += b.bin.bags;
        grams += b.bin.grams ?? 0;
      } else if (j.waiting) {
        left++;
      }
    }
  }
  return (done: done, left: left, bags: bags, grams: grams);
}

/// The trip whose way the map shows: the one with the next work, else the last one of the day. Null for the waste work.
Trip? mapTrip(Sync sync, String today) {
  final next = todo(sync, today).firstOrNull;
  if (next != null) return next.trip;
  return daySchools(sync, today).lastOrNull?.$1;
}
