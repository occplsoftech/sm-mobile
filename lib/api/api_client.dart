import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

/// The request did not get a clear answer: no network, server busy or down. Sending it again later is right.
class TryLater implements Exception {
  const TryLater();
}

/// The person must enter the PIN again.
class SignInNeeded implements Exception {
  const SignInNeeded();
}

/// The server understood the request and said no.
class Refused implements Exception {
  const Refused(this.status, this.message, [this.fields = const {}]);
  final int status;
  final String message;
  final Map<String, String> fields;

  /// The most telling text: the first field's, else the general one.
  String get reason => fields.isNotEmpty ? fields.values.first : message;

  @override
  String toString() => 'Refused($status, $reason)';
}

class Person {
  const Person({required this.name, required this.role, required this.mobile, this.hub, this.school});
  final String name, role, mobile;
  final String? hub, school;

  Map<String, dynamic> toJson() => {'name': name, 'role': role, 'mobile': mobile, 'hubName': hub, 'schoolName': school};
  static Person of(Map<String, dynamic> j) => Person(
      name: j['name'] as String? ?? '', role: j['role'] as String, mobile: j['mobile'] as String,
      hub: j['hubName'] as String?, school: j['schoolName'] as String?);
}

/// What is kept in the encrypted storage of the phone.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class ApiClient {
  ApiClient({required this.base, required this.web, required this.secrets});

  final String base;
  final http.Client web;
  final SecretStore secrets;

  static const quick = Duration(seconds: 30), upload = Duration(seconds: 120);
  static const _refresh = 'refresh', _person = 'person', _phone = 'phone';

  String? _access;
  Person? _who;
  Future<void>? _renewing;

  Person? get person => _who;

  /// Called once at the start of the app. True when somebody is signed in.
  Future<bool> restore() async {
    final token = await secrets.read(_refresh), who = await secrets.read(_person);
    if (token == null || who == null) return false;
    _who = Person.of(jsonDecode(who) as Map<String, dynamic>);
    return true;
  }

  Future<Person> signIn(String mobile, String pin,
      {required String phoneName, required String appVersion, required String Function() newId}) async {
    var phone = await secrets.read(_phone);
    if (phone == null) await secrets.write(_phone, phone = newId());
    final answer = await _json(await _post('/api/app/auth/pin',
        {'mobile': mobile, 'pin': pin, 'phoneId': phone, 'phoneName': phoneName, 'appVersion': appVersion}));
    return _keep(answer);
  }

  /// Ends the sign-in on the phone at once; the server is told when it can be reached.
  Future<void> signOut() async {
    final token = await secrets.read(_refresh), phone = await secrets.read(_phone);
    await _forget();
    if (token == null || phone == null) return;
    try {
      await _post('/api/app/auth/logout', {'refreshToken': token, 'phoneId': phone});
    } on TryLater {
      // the token ends by itself
    }
  }

  Future<dynamic> get(String path) => _signed((token) => web.get(_uri(path), headers: _bearer(token)), quick);

  /// [key]: a number of its own for the request, the same each time it is sent, so that the server does it once.
  Future<dynamic> post(String path, [Map<String, dynamic> body = const {}, String? key]) => _signed(
      (token) => web.post(_uri(path), headers: {..._bearer(token), 'Content-Type': 'application/json', 'X-Request-Key': ?key}, body: jsonEncode(body)), quick);

  Future<dynamic> put(String path, Map<String, dynamic> body) => _signed(
      (token) => web.put(_uri(path), headers: {..._bearer(token), 'Content-Type': 'application/json'}, body: jsonEncode(body)), quick);

  /// The contents of a file of the server; null when it is gone or cannot be reached.
  Future<Uint8List?> file(int id) async {
    try {
      final link = (await get('/api/smart/files/$id/link') as Map)['url'] as String;
      final r = await _reach(() => web.get(Uri.parse(base).resolve(link)), quick);
      return r.statusCode == 200 ? r.bodyBytes : null;
    } on Refused {
      return null;
    } on TryLater {
      return null;
    } on SignInNeeded {
      return null;
    }
  }

  /// [files]: name of the field and the path of a JPEG. The request is built anew for every try, as its files can be read once.
  Future<dynamic> postForm(String path, Map<String, String> fields, Map<String, String> files, {required String key}) =>
      _signed((token) async {
        final r = http.MultipartRequest('POST', _uri(path))
          ..headers.addAll({..._bearer(token), 'X-Request-Key': key})
          ..fields.addAll(fields);
        for (final f in files.entries) {
          r.files.add(await http.MultipartFile.fromPath(f.key, f.value,
              filename: '${f.key}.jpg', contentType: MediaType('image', 'jpeg')));
        }
        return web.send(r).then(http.Response.fromStream);
      }, upload);

  // ---- inside

  Uri _uri(String path) => Uri.parse('$base$path');
  Map<String, String> _bearer(String token) => {'Authorization': 'Bearer $token'};

  Future<http.Response> _post(String path, Map<String, dynamic> body) =>
      _reach(() => web.post(_uri(path), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body)), quick);

  Future<http.Response> _reach(Future<http.Response> Function() call, Duration limit) async {
    try {
      return await call().timeout(limit);
    } on TimeoutException {
      throw const TryLater();
    } on http.ClientException {
      throw const TryLater();
    } on SocketException {
      throw const TryLater();
    } on HandshakeException {
      throw const TryLater();
    } on HttpException {
      throw const TryLater();
    }
  }

  Future<dynamic> _signed(Future<http.Response> Function(String token) call, Duration limit) async {
    for (var renewed = false;; renewed = true) {
      if (_access == null) await _renew();
      final token = _access;
      if (token == null) throw const SignInNeeded();
      final r = await _reach(() => call(token), limit);
      if (r.statusCode != 401) return _json(r);
      if (renewed) throw const TryLater(); // a token of this moment is refused: the server is at fault, not the person
      if (_access == token) _access = null; // else another request has renewed it already
    }
  }

  /// One renewal at a time, however many requests need it.
  Future<void> _renew() => _renewing ??= _renewNow().whenComplete(() => _renewing = null);

  Future<void> _renewNow() async {
    final token = await secrets.read(_refresh), phone = await secrets.read(_phone);
    if (token == null || phone == null) throw const SignInNeeded();
    final r = await _post('/api/app/auth/refresh', {'refreshToken': token, 'phoneId': phone});
    if (r.statusCode == 401) {
      await _forget();
      throw const SignInNeeded();
    }
    await _keep(await _json(r));
  }

  Future<Person> _keep(dynamic answer) async {
    final j = answer as Map<String, dynamic>;
    final who = Person.of(j);
    await secrets.write(_refresh, j['refreshToken'] as String);
    await secrets.write(_person, jsonEncode(who.toJson()));
    _access = j['accessToken'] as String;
    return _who = who;
  }

  Future<void> _forget() async {
    _access = null;
    _who = null;
    await secrets.write(_refresh, null);
    await secrets.write(_person, null);
  }

  Future<dynamic> _json(http.Response r) async {
    if (r.statusCode == 408 || r.statusCode >= 500) throw const TryLater();
    if (r.statusCode == 204) return null;
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      if (r.statusCode == 413) throw const Refused(413, 'The photos are too large');
      throw const TryLater(); // not our server: the sign-in page of a wifi, a gateway
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    if (body is! Map) throw const TryLater();
    final fields = body['fieldErrors'];
    throw Refused(r.statusCode, body['message'] as String? ?? '',
        {if (fields is Map) for (final e in fields.entries) '${e.key}': '${e.value}'});
  }
}
