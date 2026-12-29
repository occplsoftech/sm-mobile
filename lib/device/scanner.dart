import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Shows the camera and tells every QR code it reads. [onFailed]: there is no camera, or it is not allowed.
typedef ScannerView = Widget Function({required void Function(String text) onCode, required VoidCallback onFailed});

class PhoneScanner extends StatefulWidget {
  const PhoneScanner({super.key, required this.onCode, required this.onFailed});
  final void Function(String) onCode;
  final VoidCallback onFailed;

  @override
  State<PhoneScanner> createState() => _PhoneScannerState();
}

class _PhoneScannerState extends State<PhoneScanner> {
  final _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _camera.addListener(_watch);
  }

  void _watch() {
    final e = _camera.value.error?.errorCode;
    const fatal = {MobileScannerErrorCode.permissionDenied, MobileScannerErrorCode.unsupported, MobileScannerErrorCode.genericError};
    if (_failed || !fatal.contains(e)) return;
    _failed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFailed();
    });
  }

  @override
  void dispose() {
    _camera.removeListener(_watch);
    _camera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        MobileScanner(
            controller: _camera,
            errorBuilder: (_, _) => const ColoredBox(color: Colors.black),
            onDetect: (c) {
              final text = c.barcodes.firstOrNull?.rawValue;
              if (text != null) widget.onCode(text);
            }),
        Positioned(
            right: 12, bottom: 12,
            child: ValueListenableBuilder(
                valueListenable: _camera,
                builder: (_, state, _) => state.torchState == TorchState.unavailable
                    ? const SizedBox.shrink()
                    : IconButton.filled(
                        key: const Key('torch'), iconSize: 30, onPressed: _camera.toggleTorch,
                        icon: Icon(state.torchState == TorchState.on ? Icons.flashlight_off : Icons.flashlight_on)))),
      ]);
}
