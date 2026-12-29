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

/// How many schools of the day are done, of how many.
(int, int) progress(Sync sync, String today) {
  final stops = [
    for (final t in sync.hasTrips ? sync.trips?.all ?? const <Trip>[] : const <Trip>[])
      if (t.day.compareTo(today) <= 0) for (final x in t.stops) if (x.status != StopStatus.skipped) x,
  ];
  final jobs = sync.hasWaste ? sync.waste?.jobs ?? const <WasteJob>[] : const <WasteJob>[];
  return (stops.where((x) => sync.view(x).status != StopStatus.waiting).length + jobs.where(sync.finished).length, stops.length + jobs.length);
}
