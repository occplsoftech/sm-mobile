import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

abstract class Camera {
  /// The path of the new picture in the app's own folder; null when the person went back without one.
  Future<String?> take();

  /// The picture of a camera that was open when Android ended the app.
  Future<String?> lost();
}

class PhoneCamera implements Camera {
  PhoneCamera(this.folder, this.newId);
  final Directory folder;
  final String Function() newId;
  final _picker = ImagePicker();

  @override
  Future<String?> take() async =>
      _keep(await _picker.pickImage(source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 75));

  @override
  Future<String?> lost() async => _keep((await _picker.retrieveLostData()).file);

  /// The camera's own file is in a folder that Android may empty.
  Future<String?> _keep(XFile? x) async {
    if (x == null) return null;
    final to = p.join(folder.path, '${newId()}.jpg');
    await File(x.path).copy(to);
    try {
      await File(x.path).delete();
    } on FileSystemException {
      // Android clears it
    }
    return to;
  }

  /// Pictures that no entry and no draft needs any more.
  static Future<void> clear(Directory folder, Set<String> inUse) async {
    await for (final f in folder.list()) {
      if (f is File && !inUse.contains(f.path)) await f.delete();
    }
  }
}
