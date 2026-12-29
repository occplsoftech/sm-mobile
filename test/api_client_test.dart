import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_maitrin/api/api_client.dart';

class MemorySecrets implements SecretStore {
  final Map<String, String> all = {};
  @override
  Future<String?> read(String key) async => all[key];
  @override
  Future<void> write(String key, String? value) async => value == null ? all.remove(key) : all[key] = value;
}

http.Response json(Object? body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> tokens(String n) =>
    {'accessToken': 'a$n', 'refreshToken': 'r$n', 'name': 'आशा', 'role': 'MAITRIN', 'mobile': '9833300001', 'hubName': 'Kurla'};

void main() {
  late MemorySecrets secrets;
  final calls = <String>[];

  setUp(() {
    secrets = MemorySecrets();
    calls.clear();
  });

  ApiClient client(Future<http.Response> Function(http.Request) answer) => ApiClient(
      base: 'http://x', secrets: secrets, web: MockClient((r) {
        calls.add('${r.method} ${r.url.path} ${r.headers['Authorization'] ?? ''}'.trim());
        return answer(r);
      }));

  Future<void> signedIn(ApiClient c) => c.signIn('9833300001', '482915', phoneName: 'Redmi', appVersion: '1', newId: () => 'phone-1');

  test('signs in with a phone number of its own that stays the same, and is still signed in after a restart', () async {
    final sent = <Map>[];
    final c = client((r) async {
      sent.add(jsonDecode(r.body) as Map);
      return json(tokens('1'));
    });
    await signedIn(c);
    await c.signIn('9833300001', '482915', phoneName: 'Redmi', appVersion: '1', newId: () => 'phone-2');
    expect(sent.map((s) => s['phoneId']), ['phone-1', 'phone-1']);
    final later = client((_) async => json({}));
    expect(await later.restore(), isTrue);
    expect(later.person!.name, 'आशा');
  });

  test('many requests with an old token renew it once', () async {
    final c = client((r) async {
      if (r.url.path.endsWith('/pin')) return json(tokens('1'));
      if (r.url.path.endsWith('/refresh')) return json(tokens('2'));
      return r.headers['Authorization'] == 'Bearer a2' ? json({'ok': true}) : http.Response('', 401);
    });
    await signedIn(c);
    expect(await Future.wait([c.get('/one'), c.get('/two'), c.get('/three')]), everyElement({'ok': true}));
    expect(calls.where((x) => x.contains('/refresh')).length, 1);
    expect(secrets.all['refresh'], 'r2');
  });

  test('a refused renewal asks for the PIN and forgets the tokens but not the phone', () async {
    final c = client((r) async => r.url.path.endsWith('/pin') ? json(tokens('1')) : http.Response('', 401));
    await signedIn(c);
    await expectLater(c.get('/one'), throwsA(isA<SignInNeeded>()));
    expect(secrets.all.keys, ['phone']);
    expect(c.person, isNull);
  });

  test('no network while renewing keeps the sign-in', () async {
    final c = client((r) async {
      if (r.url.path.endsWith('/pin')) return json(tokens('1'));
      if (r.url.path.endsWith('/refresh')) throw const SocketException('off');
      return http.Response('', 401);
    });
    await signedIn(c);
    await expectLater(c.get('/one'), throwsA(isA<TryLater>()));
    expect(secrets.all['refresh'], 'r1');
  });

  for (final (what, answer) in [
    ('no network', () => throw const SocketException('off')),
    ('a broken connection', () => throw http.ClientException('gone')),
    ('server down', () => http.Response('<html>', 502)),
    ('the sign-in page of a wifi', () => http.Response('<html>hello</html>', 200)),
    ('a page not found that is not ours', () => http.Response('<html>', 404)),
  ]) {
    test('$what means: try later', () async {
      final c = client((r) async => r.url.path.endsWith('/pin') ? json(tokens('1')) : answer());
      await signedIn(c);
      await expectLater(c.get('/one'), throwsA(isA<TryLater>()));
    });
  }

  test('a no of the server comes with its reason', () async {
    final c = client((r) async => r.url.path.endsWith('/pin')
        ? json(tokens('1'))
        : json({'message': 'Invalid input', 'fieldErrors': {'photo': 'Take a photo of the handover'}}, 400));
    await signedIn(c);
    await expectLater(c.get('/one'),
        throwsA(isA<Refused>().having((e) => e.status, 'status', 400).having((e) => e.reason, 'reason', 'Take a photo of the handover')));
  });

  test('a form is built again with its files after the token was renewed', () async {
    final file = File('${Directory.systemTemp.createTempSync().path}/a.jpg')..writeAsBytesSync([1, 2, 3]);
    final bodies = <String>[];
    final c = client((r) async {
      if (r.url.path.endsWith('/pin')) return json(tokens('1'));
      if (r.url.path.endsWith('/refresh')) return json(tokens('2'));
      bodies.add(latin1.decode(r.bodyBytes));
      expect(r.headers['X-Request-Key'], 'k1');
      return r.headers['Authorization'] == 'Bearer a2' ? json({'id': 1}, 201) : http.Response('', 401);
    });
    await signedIn(c);
    expect(await c.postForm('/form', {'givenPads': '80'}, {'photo': file.path}, key: 'k1'), {'id': 1});
    expect(bodies, hasLength(2));
    expect(bodies.last, allOf(contains('name="givenPads"'), contains('name="photo"; filename="photo.jpg"'), contains('image/jpeg')));
  });

  test('signing out works without network', () async {
    final c = client((r) async => r.url.path.endsWith('/pin') ? json(tokens('1')) : throw const SocketException('off'));
    await signedIn(c);
    await c.signOut();
    expect(await c.restore(), isFalse);
  });
}
