import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import 'api/api_client.dart';
import 'config.dart';
import 'data/local_db.dart';
import 'data/sync.dart';
import 'device/photos.dart';
import 'device/place.dart';
import 'device/receipt.dart';
import 'device/scanner.dart';
import 'device/selfie.dart';
import 'device/tiles.dart';
import 'i18n/texts.dart';
import 'ui/app.dart';
import 'ui/language.dart';
import 'ui/services.dart';

class PhoneSecrets implements SecretStore {
  static const _store = FlutterSecureStorage();
  @override
  Future<String?> read(String key) async {
    try {
      return await _store.read(key: key);
    } on PlatformException {
      return null; // Android lost the key of the storage, as after a restored backup: sign in again
    }
  }

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _store.delete(key: key) : _store.write(key: key, value: value);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String newId() => const Uuid().v4();
  final photos = await Directory(p.join((await getApplicationDocumentsDirectory()).path, 'photos')).create(recursive: true);
  final db = await LocalDb.open(p.join(await getDatabasesPath(), 'maitrin.db'));
  await PhoneCamera.clear(photos, await db.photosInUse());
  final api = ApiClient(base: apiUrl, web: http.Client(), secrets: PhoneSecrets());
  final sync = Sync(api: api, db: db);
  final device = await DeviceInfoPlugin().androidInfo, about = await PackageInfo.fromPlatform();
  final lang = await db.setting(languageSetting);
  if (await api.restore()) await sync.open();

  final name = '${device.manufacturer} ${device.model}';
  runApp(SmartMaitrinApp(
      Services(
          api: api, db: db, sync: sync, place: PhonePlace(), camera: PhoneCamera(photos, newId), newId: newId,
          scanner: ({required onCode, required onFailed}) => PhoneScanner(onCode: onCode, onFailed: onFailed),
          selfie: ({required onReady, required onFailed}) => PhoneSelfie(folder: photos, newId: newId, onReady: onReady, onFailed: onFailed),
          tiles: ({required onShown, required onFailed}) => PhoneTiles(version: about.version, onShown: onShown, onFailed: onFailed),
          t: Texts(Lang.values.where((l) => l.name == lang).firstOrNull ?? Lang.mr), appVersion: about.version,
          phoneName: name.length > 100 ? name.substring(0, 100) : name,
          receiptOut: receiptOut, labelsOut: labelsOut,
          openLink: (u) async {
            try {
              return await launchUrl(u, mode: LaunchMode.externalApplication);
            } on PlatformException {
              return false;
            }
          }),
      network: Connectivity().onConnectivityChanged.where((c) => c.any((x) => x != ConnectivityResult.none))));
  await sync.run();
}
