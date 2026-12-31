import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../api/models.dart';
import '../device/place.dart';
import 'collect_page.dart';
import 'frame.dart';
import 'look.dart';
import 'map_points.dart';
import 'services.dart';
import 'stop_page.dart';
import 'tabs.dart';
import 'work.dart';

const _blue = Color(0xff1a73e8);

/// Opens the map of a trip, or of the waste work when [trip] is null.
Widget mapButton(BuildContext c, Services s, Trip? trip) => OutlinedButton.icon(
    key: const Key('map'), icon: const Icon(Icons.map_outlined), label: Text(s.t('map')),
    onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => MapPage(tripId: trip?.id))));

/// The map in its tab: the way of the work that is left.
class MapTab extends StatelessWidget {
  const MapTab({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final sync = s.sync, trip = mapTrip(sync, isoDay(s.now()));
        if (trip == null && (sync.waste?.jobs ?? const []).isEmpty) {
          final none = sync.hasTrips ? (sync.trips == null ? 'noTripsYet' : 'noTrips') : (sync.waste == null ? 'noWasteYet' : 'noWork');
          return WorkPage(title: s.t('todaysMap'), children: [Note(s.t(none), Tone.plain, icon: Icons.map_outlined)]);
        }
        return MapPage(key: ValueKey(trip?.id), tripId: trip?.id);
      });
}

/// The schools of the day on a map, and the same schools as a list when the map cannot be shown.
class MapPage extends StatefulWidget {
  const MapPage({super.key, this.tripId});

  /// The trip; null for the waste work.
  final int? tripId;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  /// So long the map may stay empty before the list comes instead.
  static const patience = Duration(seconds: 25);

  final _map = MapController();
  late final _life = AppLifecycleListener(onHide: () {
    _away = true;
    _rest();
  }, onShow: () {
    _away = false;
    unawaited(_locate());
  });
  Timer? _wait;
  StreamSubscription<Fix>? _following;
  bool _started = false, _shown = false, _noMap = false, _slow = false, _finding = false, _away = false;

  /// The school the person touched; the next one while there is none.
  int? _chosen;
  Fix? _me;
  PlaceProblem? _problem;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _life;
    _waitForMap();
    unawaited(_locate());
  }

  @override
  void dispose() {
    _life.dispose();
    _wait?.cancel();
    _rest();
    _map.dispose();
    super.dispose();
  }

  void _waitForMap() {
    _wait?.cancel();
    _wait = Timer(patience, () => _failed(slow: true));
  }

  void _onShown() {
    _shown = true;
    _wait?.cancel();
  }

  /// A piece that is missing at the edge does no harm; without any piece there is no map.
  void _failed({bool slow = false}) {
    if (!mounted || _shown || _noMap) return;
    _wait?.cancel();
    setState(() {
      _noMap = true;
      _slow = slow;
    });
  }

  void _again(Services s) {
    setState(() => _noMap = _shown = false);
    _waitForMap();
    unawaited(s.sync.run());
  }

  /// The place stays on this phone, and is looked for only while this page is on the screen.
  Future<void> _locate() async {
    if (_finding || _following != null) return;
    _finding = true;
    final place = Services.of(context).place;
    try {
      final fix = await place.find();
      if (!mounted) return;
      _set(fix, null);
      if (_away) return;
      _following = place.follow().listen((f) {
        if (mounted) setState(() => _me = f);
      }, onError: (Object _) {
        _rest();
        if (mounted) _set(null, PlaceProblem.off);
      });
    } on PlaceUnknown catch (e) {
      if (mounted) _set(null, e.problem);
    } finally {
      _finding = false;
    }
  }

  void _set(Fix? me, PlaceProblem? problem) => setState(() {
        _me = me;
        _problem = problem;
      });

  void _rest() {
    unawaited(_following?.cancel());
    _following = null;
  }

  Future<void> _toMe(Services s) async {
    if (_me == null) await _locate();
    if (!mounted) return;
    final me = _me;
    if (me != null) {
      _map.move(LatLng(me.lat, me.lng), max(_map.camera.zoom, 15));
    } else if (_problem != null) {
      say(context, _problemText(s));
    }
  }

  String _problemText(Services s) =>
      s.t(switch (_problem!) { PlaceProblem.off => 'placeOff', PlaceProblem.notFound => 'placeNotFound', _ => 'placeDenied' });

  void _openSchool(MapPoint p) =>
      unawaited(open<void>(context, p.job != null ? CollectPage(p.job!.id) : StopPage(widget.tripId!, p.stop!.id)));

  String? _far(Services s, MapPoint p) => _me == null || !p.placed ? null : farText(s.t, p.metresFrom(_me!.lat, _me!.lng));

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, id = widget.tripId, trip = id == null ? null : s.sync.trips?.trip(id);
        if (id != null && trip == null) return Scaffold(appBar: AppBar(), body: Sheet(children: [Note(t('sNotYours'), Tone.watch)]));
        final points = trip == null ? wastePoints(s.sync) : tripPoints(s.sync, trip);
        final nowhere = !points.any((p) => p.placed);
        return Scaffold(
            appBar: AppBar(titleSpacing: InTab.of(c) ? 20 : null, title: Text(t('todaysMap'))),
            body: _noMap || nowhere ? _list(s, points, nowhere) : _whole(s, trip, points));
      });

  // ---- the map

  Widget _whole(Services s, Trip? trip, List<MapPoint> points) {
    final t = s.t, placed = points.where((p) => p.placed).toList(), lost = points.where((p) => !p.placed).toList();
    final hub = trip?.hubLat == null || trip?.hubLng == null ? null : (trip!.hubLat!, trip.hubLng!);
    final (behind, ahead) = mapLines(hub, points);
    final next = points.where((p) => p.state == PointState.next).firstOrNull;
    final chosen = points.where((p) => p.no == _chosen).firstOrNull, shown = chosen ?? next;
    LatLng at((double, double) p) => LatLng(p.$1, p.$2);

    // the one that matters is drawn last, so that nothing covers it
    final order = [...placed]..sort((a, b) => _rank(a, chosen).compareTo(_rank(b, chosen)));
    final markers = [
      if (hub != null)
        Marker(point: at(hub), width: 48, height: 52, alignment: Alignment.topCenter, child: Semantics(label: '${t('hub')}, ${trip!.hubName}', excludeSemantics: true, child: const _Pin.hub())),
      for (final p in order) _marker(s, p, placed, p == chosen),
    ];
    return LayoutBuilder(
        builder: (c, box) => Column(children: [
              Expanded(
                  child: Stack(children: [
                FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                        initialCameraFit: CameraFit.coordinates(
                            coordinates: [if (hub != null) at(hub), for (final p in placed) LatLng(p.lat!, p.lng!)],
                            padding: const EdgeInsets.fromLTRB(48, 84, 84, 40), maxZoom: 16),
                        minZoom: 4, maxZoom: 19, backgroundColor: const Color(0xffe6e8ec),
                        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                        onTap: (_, _) => setState(() => _chosen = null)),
                    children: [
                      s.tiles(onShown: _onShown, onFailed: _failed),
                      PolylineLayer(polylines: [
                        for (final l in behind) Polyline(points: l.map(at).toList(), color: Look.green, strokeWidth: 5),
                        for (final l in ahead) Polyline(points: l.map(at).toList(), color: Look.main, strokeWidth: 5, pattern: const StrokePattern.dotted(spacingFactor: 2)),
                      ]),
                      if (_me != null)
                        CircleLayer(circles: [
                          CircleMarker(point: LatLng(_me!.lat, _me!.lng), radius: _me!.accuracy, useRadiusInMeter: true, color: _blue.withValues(alpha: .18)),
                        ]),
                      MarkerLayer(markers: markers),
                      if (_me != null)
                        MarkerLayer(markers: [
                          Marker(point: LatLng(_me!.lat, _me!.lng), width: 24, height: 24,
                              child: IgnorePointer(child: Semantics(label: t('youAreHere'), child: Container(
                                  key: const Key('me'),
                                  decoration: BoxDecoration(
                                      color: _blue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4),
                                      boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4)]))))),
                        ]),
                    ]),
                Positioned(
                    left: 12, top: 12, right: 76,
                    child: IgnorePointer(child: Align( // a pin under it can still be touched
                        alignment: Alignment.topLeft,
                        child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(color: Look.main, borderRadius: BorderRadius.circular(14)),
                            child: Text(t('workDone', points.where((p) => p.finished).length, points.length),
                                textScaler: MediaQuery.textScalerOf(c).clamp(maxScaleFactor: 1.4),
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)))))),
                Positioned(
                    right: 12, top: 12,
                    child: Material(
                        color: Colors.white, elevation: 3, borderRadius: BorderRadius.circular(16),
                        child: IconButton(
                            key: const Key('to-me'), onPressed: () => unawaited(_toMe(s)), tooltip: t('showMe'),
                            constraints: const BoxConstraints(minWidth: 52, minHeight: 52), icon: const Icon(Icons.my_location, color: Look.main)))),
                Positioned(
                    right: 0, bottom: 0,
                    child: GestureDetector(
                        key: const Key('credit'),
                        onTap: () => openLink(context, s, Uri.https('www.openstreetmap.org', '/copyright')),
                        child: Container(
                            color: const Color(0xccffffff), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            child: const Text('© OpenStreetMap contributors', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 12, color: Colors.black))))),
              ])),
              ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * .6),
                  child: SafeArea(
                      top: false,
                      child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, spacing: 10, children: [
                            if (_problem != null) _place(s),
                            if (shown == null) Note(t(trip == null ? 'dayDone' : 'allDone'), Tone.good, icon: Icons.check_circle_outline)
                            else ..._card(s, shown, chosen != null),
                            if (lost.isNotEmpty) ...[
                              Text(t('notOnMap'), style: const TextStyle(fontSize: 16, color: Look.quiet)),
                              for (final p in lost) _row(s, p),
                            ],
                          ])))),
            ]));
  }

  static int _rank(MapPoint p, MapPoint? chosen) => p == chosen ? 2 : p.state == PointState.next ? 1 : 0;

  Marker _marker(Services s, MapPoint p, List<MapPoint> all, bool chosen) {
    final big = p.state == PointState.next, size = big ? 64.0 : 48.0;
    // schools in one building stand side by side instead of one above the other
    final before = all.takeWhile((x) => x != p).where((x) => metres(x.lat!, x.lng!, p.lat!, p.lng!) < 5).length;
    return Marker(
        point: LatLng(p.lat!, p.lng!), width: size, height: size + 8, alignment: Alignment(before * 1.8, -1),
        child: Semantics(
            button: true, label: '${p.no}. ${p.name}, ${s.t(_word(p))}', excludeSemantics: true,
            child: GestureDetector(
                key: Key('pin-${p.no}'), behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _chosen = p.no), child: _Pin(p, size: size, chosen: chosen))));
  }

  Widget _place(Services s) {
    final set = _problem == PlaceProblem.off || _problem == PlaceProblem.deniedForever;
    return Note(_problemText(s), Tone.watch, icon: Icons.location_off_outlined, action: s.t(set ? 'openSettings' : 'tryAgain'),
        onAction: () => set ? unawaited(s.place.openSettings(_problem!)) : unawaited(_locate()));
  }

  /// The next school with its one button; for a touched one everything the person may want.
  List<Widget> _card(Services s, MapPoint p, bool chosen) {
    final t = s.t, far = _far(s, p), stop = p.stop;
    final about = chosen && stop != null && stop.pads > 0 ? '${t('pads', num3(stop.pads))}, ${t('packets', num3(stop.packets))}' : null;
    final way = p.placed
        ? FilledButton.icon(
            key: const Key('directions'), icon: const Icon(Icons.directions), label: Text(t('directions')),
            onPressed: () => openLink(context, s, navigate([(p.lat!, p.lng!)])))
        : null;
    final call = chosen && p.phone != null
        ? OutlinedButton.icon(
            key: const Key('call'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(64)), icon: const Icon(Icons.call), label: Text(t('call')),
            onPressed: () => openLink(context, s, Uri(scheme: 'tel', path: p.phone)))
        : null;
    return [
      Row(spacing: 12, children: [
        _Number(p),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!chosen) Text(t('nextSchool'), style: const TextStyle(fontSize: 15, color: Look.quiet)),
          Text(p.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          for (final line in [about, if (far != null) t('straight', far)].nonNulls) Text(line, style: const TextStyle(fontSize: 15, color: Look.quiet)),
          if (chosen) Padding(padding: const EdgeInsets.only(top: 4), child: _tag(s, p)),
        ])),
      ]),
      if (call != null && way != null) _Pair(call, way) else ?(way ?? call),
      if (chosen) TextButton(key: const Key('open-school'), onPressed: () => _openSchool(p), child: Text(t('openSchool'))),
    ];
  }

  // ---- the list

  Widget _list(Services s, List<MapPoint> points, bool nowhere) {
    final t = s.t;
    return Sheet(children: [
      Note(t(nowhere ? 'noPlaces' : _slow ? 'slowMap' : 'noMap'), Tone.watch, icon: nowhere ? Icons.location_off_outlined : Icons.wifi_off),
      for (final p in points) _row(s, p),
      if (!nowhere)
        OutlinedButton.icon(key: const Key('map-again'), onPressed: () => _again(s), icon: const Icon(Icons.my_location), label: Text(t('mapAgain'))),
    ]);
  }

  Widget _row(Services s, MapPoint p) {
    final far = _far(s, p);
    return InkWell(
        key: Key('school-${p.no}'), onTap: () => _openSchool(p),
        child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Look.line))),
            child: Row(spacing: 12, children: [
              _Number(p),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Text(p.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                if (far != null) Text(s.t('straight', far), style: const TextStyle(fontSize: 15, color: Look.quiet)),
                _tag(s, p),
              ])),
              const Icon(Icons.chevron_right, color: Look.main),
            ])));
  }

  static String _word(MapPoint p) => switch (p.state) {
        PointState.done => p.job == null ? 'delivered' : 'finishedTag',
        PointState.missed => 'notServed',
        _ => 'waiting',
      };

  Widget _tag(Services s, MapPoint p) =>
      Tag(s.t(_word(p)), switch (p.state) { PointState.done => Tone.good, PointState.missed => Tone.bad, _ => Tone.watch });
}

/// Two buttons beside each other, or one above the other when the letters are large.
class _Pair extends StatelessWidget {
  const _Pair(this.a, this.b);
  final Widget a, b;

  @override
  Widget build(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 13
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [b, a])
      : Row(spacing: 12, children: [Expanded(child: a), Expanded(child: b)]);
}

(Color, Color) _colours(PointState p) => switch (p) {
      PointState.done => (Look.green, Colors.white),
      PointState.missed => (Look.orange, Colors.white),
      PointState.next => (Look.main, Colors.white),
      PointState.waiting => (Colors.white, Look.main),
    };

Widget _sign(MapPoint p, double size, Color ink) => switch (p.state) {
      PointState.done => Icon(Icons.check, color: ink, size: size),
      PointState.missed => Icon(Icons.close, color: ink, size: size),
      _ => Text('${p.no}', textScaler: TextScaler.noScaling, style: TextStyle(color: ink, fontSize: size * .9, fontWeight: FontWeight.w700)),
    };

class _Number extends StatelessWidget {
  const _Number(this.p);
  final MapPoint p;

  @override
  Widget build(BuildContext context) {
    final (back, ink) = _colours(p.state);
    return CircleAvatar(radius: 20, backgroundColor: p.state == PointState.waiting ? Look.soft : back, child: _sign(p, 20, ink));
  }
}

/// A round head with a point under it that stands on the place.
class _Pin extends StatelessWidget {
  const _Pin(MapPoint this.p, {required this.size, required this.chosen});
  const _Pin.hub() : p = null, size = 44, chosen = false;
  final MapPoint? p;
  final double size;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final p = this.p;
    final (back, ink) = p == null ? (Look.ink, Colors.white) : _colours(p.state);
    final edge = chosen ? Look.yellow : p?.state == PointState.waiting ? Look.main : Colors.white;
    return Stack(alignment: Alignment.topCenter, children: [
      Positioned(bottom: 0, child: CustomPaint(size: const Size(18, 14), painter: _Tip(p?.state == PointState.waiting ? Look.main : back))),
      Container(
          width: size, height: size, alignment: Alignment.center,
          decoration: BoxDecoration(
              color: back, border: Border.all(color: edge, width: chosen ? 5 : 3),
              borderRadius: BorderRadius.circular(p == null ? 12 : size / 2),
              boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 4, offset: Offset(0, 1))]),
          child: p == null
              ? const Text('H', textScaler: TextScaler.noScaling, style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700))
              : _sign(p, size * .42, ink)),
    ]);
  }
}

class _Tip extends CustomPainter {
  const _Tip(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size s) =>
      c.drawPath(Path()..moveTo(0, 0)..lineTo(s.width, 0)..lineTo(s.width / 2, s.height)..close(), Paint()..color = color);

  @override
  bool shouldRepaint(_Tip old) => old.color != color;
}
