import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import 'come_first.dart';
import 'counts.dart';
import 'frame.dart';
import 'from_server.dart';
import 'look.dart';
import 'services.dart';

typedef _Json = Map<String, dynamic>;
List<_Json> _list(Object? x) => [for (final i in x as List? ?? const []) i as _Json];

/// The stock of the own hub: what is there, what is on its way, and the pads of the own trips.
class FieldStockPage extends StatefulWidget {
  const FieldStockPage({super.key});

  @override
  State<FieldStockPage> createState() => _FieldStockPageState();
}

class _FieldStockPageState extends State<FieldStockPage> with FromServer {
  @override
  String get address => '/api/smart/field/stock';

  Future<void> _open(Widget page) async {
    await open<void>(context, Services.of(context).sync.mustCome ? const ComeFirstPage() : page);
    if (mounted) unawaited(load());
  }

  void _receive(Services s, _Json x) => unawaited(_open(CountPadsPage(
      title: x['transferNo'] as String, question: s.t('howManyArrived'), button: s.t('receivePads'), done: s.t('receivePads'),
      lines: [for (final l in _list(x['lines'])) (id: l['id'] as int, name: s.t('batchNo', l['batchNo']), pads: l['sentPads'] as int)],
      send: (api, n) => api.post('/api/smart/field/stock/transfers/${x['id']}/receive', {
            'version': x['version'], 'lines': [for (final e in n.entries) {'lineId': e.key, 'pads': e.value}],
          }))));

  void _trip(Services s, _Json x) => unawaited(_open(switch (x['state']) {
        'TO_LOAD' => LoadPage(x['tripId'] as int),
        'TO_RETURN' => CountPadsPage(
            title: s.t('toReturn'), question: s.t('howManyBack'), button: s.t('returnPads'), done: s.t('padsBack'), none: s.t('nothingBack'),
            lines: [for (final l in _list(x['onVehicle'])) (id: l['batchId'] as int, name: s.t('batchNo', l['batchNo']), pads: l['pads'] as int)],
            send: (api, n) => api.post('/api/smart/field/trips/${x['tripId']}/return', {
                  'version': x['loadVersion'], 'lines': [for (final e in n.entries) {'batchId': e.key, 'pads': e.value}],
                })),
        _ => WorkPage(title: s.t('isOut'), children: [
            Fact(s.t('date'), dayText(x['day'] as String)),
            Fact(s.t('vehicle'), x['vehicleRegNo'] as String? ?? s.t('noVehicle')),
            if (_list(x['onVehicle']).isEmpty) Note(s.t('nothingBack'), Tone.plain),
            for (final l in _list(x['onVehicle'])) _batch(s, l),
          ]),
      }));

  static Widget _batch(Services s, _Json b) => PickTile(
      lead: Dot(icon: Icons.inventory_2_outlined, back: b['expired'] == true ? Look.red : Look.green),
      title: s.t('batchNo', b['batchNo']), sub: s.t('useBy', num3(b['pads'] as int), dayText(b['expiresOn'] as String)));

  static Widget _head(String text) => Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700));

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, x = answer as _Json?;
        final trips = _list(x?['trips']), coming = _list(x?['transfers']), batches = _list(x?['batches']);
        final old = batches.where((b) => b['expired'] == true).fold(0, (n, b) => n + (b['pads'] as int));
        return WorkPage(title: t('stock'), children: [
          ...state,
          if (x != null) ...[
            Container(
                padding: const EdgeInsets.all(20),
                decoration: Look.box(Look.blue),
                child: Row(children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x['hubName'] as String, style: const TextStyle(fontSize: 16, color: Colors.white)),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(num3(x['pads'] as int), style: const TextStyle(fontSize: 46, height: 1.2, color: Colors.white, fontWeight: FontWeight.w700))),
                    Text(t('padsAndPackets', num3(x['packets'] as int)), style: const TextStyle(fontSize: 16, color: Colors.white)),
                  ])),
                  CircleAvatar(radius: 48, backgroundColor: Colors.white, child: ExcludeSemantics(child: Image.asset('assets/pack.png', width: 66))),
                ])),
            if (trips.isNotEmpty) _head(t('myTrips')),
            for (final trip in trips)
              PickTile(
                  key: Key('trip-${trip['tripId']}'), lead: Dot(icon: Icons.local_shipping, back: trip['state'] == 'OUT' ? Look.green : Look.orange),
                  title: t(switch (trip['state']) { 'TO_LOAD' => 'toLoad', 'TO_RETURN' => 'toReturn', _ => 'isOut' }),
                  sub: [
                    [dayText(trip['day'] as String), ?trip['routeName'], ?trip['vehicleRegNo']].join(', '),
                    if (trip['state'] == 'TO_LOAD') [t('pads', num3(trip['totalPads'] as int)), ?cartonsText(t, trip['totalCartons'] as int?)].join(', ')
                    else t('onVehicle', num3(_list(trip['onVehicle']).fold(0, (n, b) => n + (b['pads'] as int)))),
                  ].join('\n'),
                  onTap: () => _trip(s, trip)),
            if (coming.isNotEmpty) _head(t('comingPads')),
            for (final i in coming)
              PickTile(
                  key: Key('transfer-${i['id']}'), lead: const Dot(icon: Icons.train_outlined, back: Look.orange), title: t('pads', num3(i['sentPads'] as int)),
                  sub: [[i['transferNo'], ?i['stationName'], ?i['carrier']].join(', '), t('receiveThem')].join('\n'), onTap: () => _receive(s, i)),
            _head(t('atHub')),
            if (old > 0) Note(t('expiredPads', num3(old)), Tone.bad, icon: Icons.warning_amber_rounded),
            if (batches.isEmpty) Note(t('noStockYet'), Tone.plain),
            for (final b in batches) _batch(s, b),
          ],
        ]);
      });
}

/// Asks how many pads of every batch there are: those that arrived, or those that come back.
class CountPadsPage extends StatefulWidget {
  const CountPadsPage({super.key, required this.title, required this.question, required this.button, required this.done, required this.lines, required this.send, this.none});
  final String title, question, button, done;

  /// Instead of the question when there is no batch.
  final String? none;
  final List<({int id, String name, int pads})> lines;
  final Future<void> Function(ApiClient, Map<int, int>) send;

  @override
  State<CountPadsPage> createState() => _CountPadsPageState();
}

class _CountPadsPageState extends State<CountPadsPage> with Sending {
  late final _fields = {for (final l in widget.lines) l.id: TextEditingController(text: '${l.pads}')};
  bool _checked = false;

  @override
  void dispose() {
    for (final f in _fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  int? _number(({int id, String name, int pads}) l) {
    final n = int.tryParse(_fields[l.id]!.text);
    return n == null || n > l.pads ? null : n;
  }

  Future<void> _save() async {
    setState(() => _checked = true);
    if (widget.lines.any((l) => _number(l) == null)) return;
    final nav = Navigator.of(context), counted = {for (final l in widget.lines) l.id: _number(l)!};
    if (await send((api) => widget.send(api, counted))) {
      unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => OkPage(widget.done, Services.of(nav.context).t('pads', num3(counted.values.fold(0, (a, b) => a + b)))))));
    }
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, missing = widget.lines.fold(0, (n, l) => n + l.pads - (_number(l) ?? l.pads));
        return WorkPage(title: widget.title, bottom: [
          ...problem,
          FilledButton.icon(key: const Key('count-save'), onPressed: busy ? null : _save, icon: const Icon(Icons.check), label: Text(widget.button)),
        ], children: [
          if (widget.lines.isEmpty) Note(widget.none ?? '', Tone.plain) else Question(widget.question),
          for (final l in widget.lines)
            TextField(
                key: Key('n-${l.id}'), controller: _fields[l.id], keyboardType: TextInputType.number, maxLength: 7, textAlign: TextAlign.center, enabled: !busy,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700), onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: l.name, counterText: '', errorText: _checked && _number(l) == null ? t('between0', num3(l.pads)) : null)),
          if (missing > 0) Note(t('padsMissing', num3(missing)), Tone.watch, icon: Icons.warning_amber_rounded),
        ]);
      });
}

/// What goes into the vehicle for a trip, school by school, and the press that says it is there.
class LoadPage extends StatefulWidget {
  const LoadPage(this.tripId, {super.key});
  final int tripId;

  @override
  State<LoadPage> createState() => _LoadPageState();
}

class _LoadPageState extends State<LoadPage> with FromServer, Sending {
  @override
  String get address => '/api/smart/field/trips/${widget.tripId}/load';

  Future<void> _load(Services s, _Json x) async {
    final nav = Navigator.of(context), line = '${s.t('pads', num3(x['totalPads'] as int))}, ${(x['trip'] as _Json)['vehicleRegNo'] ?? ''}';
    if (await send((api) => api.post(address, {'tripVersion': x['tripVersion']}))) {
      unawaited(nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => OkPage(s.t('loadedNow'), line))));
    } else if (mounted) {
      await load();
    }
  }

  @override
  Widget build(BuildContext context) => Live(builder: (c, s) {
        final t = s.t, x = answer as _Json?, trip = x?['trip'] as _Json?;
        final cartons = s.sync.trips?.trip(widget.tripId)?.cartons, enough = x?['enough'] != false;
        return WorkPage(title: t('toLoad'), bottom: [
          ...problem,
          if (x != null && x['status'] == null)
            FilledButton.icon(key: const Key('load'), onPressed: busy || !enough ? null : () => _load(s, x), icon: const Icon(Icons.check), label: Text(t('loadIt'))),
        ], children: [
          ...state,
          if (x != null && trip != null) ...[
            Question([t('pads', num3(x['totalPads'] as int)), ?cartonsText(t, cartons)].join(', ')),
            Fact(t('vehicle'), trip['vehicleRegNo'] as String? ?? t('noVehicle')),
            Fact(t('date'), dayText(trip['day'] as String)),
            if (x['status'] != null) Note(t('loadedNow'), Tone.good, icon: Icons.check)
            else if (!enough) Note(t('notEnoughHub', num3(x['atHub'] as int? ?? 0)), Tone.bad, icon: Icons.warning_amber_rounded),
            Lines([
              for (final i in _list(x['stops']))
                ListLine(
                    lead: Dot(icon: Icons.school, back: i['skipped'] == null ? Look.blue : Look.orange, size: 42), title: i['name'] as String,
                    lines: [i['skipped'] != null ? t('skipped') : '${t('pads', num3(i['plannedPads'] as int))}, ${t('packets', num3(i['packets'] as int))}']),
            ]),
          ],
        ]);
      });
}
