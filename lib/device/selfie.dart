import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

/// Takes the picture; null when that failed.
typedef TakeSelfie = Future<String?> Function();

/// Shows the person in the front camera. [onReady] gives the way to take the picture. [onFailed]: there is no camera, or it is not allowed.
typedef SelfieView = Widget Function({required void Function(TakeSelfie take) onReady, required VoidCallback onFailed});

class PhoneSelfie extends StatefulWidget {
  const PhoneSelfie({super.key, required this.folder, required this.newId, required this.onReady, required this.onFailed});
  final Directory folder;
  final String Function() newId;
  final void Function(TakeSelfie) onReady;
  final VoidCallback onFailed;

  @override
  State<PhoneSelfie> createState() => _PhoneSelfieState();
}

class _PhoneSelfieState extends State<PhoneSelfie> with WidgetsBindingObserver {
  CameraController? _camera;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_camera?.dispose());
    super.dispose();
  }

  /// Another app needs the camera while this one is away. Not at "inactive": that is also the question for permission.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _camera != null) {
      unawaited(_camera!.dispose());
      setState(() => _camera = null);
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    CameraController? camera;
    try {
      final all = await availableCameras();
      final front = all.where((c) => c.lensDirection == CameraLensDirection.front).firstOrNull ?? all.firstOrNull;
      if (front == null) throw CameraException('none', 'no camera');
      camera = CameraController(front, ResolutionPreset.medium, enableAudio: false); // enough for a face, and small to send
      await camera.initialize();
      if (!mounted) return await camera.dispose();
      setState(() => _camera = camera);
      widget.onReady(_take);
    } on CameraException {
      await camera?.dispose();
      if (mounted) widget.onFailed();
    } finally {
      _starting = false;
    }
  }

  Future<String?> _take() async {
    final camera = _camera;
    if (camera == null || camera.value.isTakingPicture) return null;
    try {
      final x = await camera.takePicture();
      final to = p.join(widget.folder.path, '${widget.newId()}.jpg');
      await File(x.path).copy(to);
      await File(x.path).delete();
      return to;
    } on CameraException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera, size = camera?.value.previewSize;
    if (camera == null || size == null) return const Center(child: CircularProgressIndicator());
    return FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: size.height, height: size.width, child: CameraPreview(camera)));
  }
}
