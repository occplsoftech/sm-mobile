import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../config.dart';

/// The picture under the pins. [onShown]: a piece of it is there. [onFailed]: a piece could not be loaded.
typedef TilesView = Widget Function({required VoidCallback onShown, required VoidCallback onFailed});

/// The pieces come from the map server and stay on the phone for as long as that server allows.
/// Only what is looked at is loaded: OpenStreetMap forbids loading ahead.
class PhoneTiles extends StatefulWidget {
  const PhoneTiles({super.key, required this.version, required this.onShown, required this.onFailed});
  final String version;
  final VoidCallback onShown, onFailed;

  @override
  State<PhoneTiles> createState() => _PhoneTilesState();
}

class _PhoneTilesState extends State<PhoneTiles> {
  // the server wants to know which app asks, not who
  late final _source = NetworkTileProvider(headers: {'User-Agent': 'SmartMaitrin/${widget.version} (org.aarogyaaniparyavaran.smartmaitrin)'});

  void _soon(VoidCallback f) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) f();
      });

  @override
  Widget build(BuildContext context) => TileLayer(
      urlTemplate: mapUrl, tileProvider: _source, maxNativeZoom: 19,
      errorTileCallback: (_, _, _) => _soon(widget.onFailed),
      tileBuilder: (_, tile, image) {
        if (image.imageInfo != null && !image.loadError) _soon(widget.onShown);
        return tile;
      });
}
