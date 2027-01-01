import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:smart_maitrin/device/photos.dart';
import 'package:smart_maitrin/device/place.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/app.dart';
import 'package:smart_maitrin/ui/services.dart';

import 'fake_server.dart';

class FakePlace implements Place {
  Fix? fix = Fix(lat: 19.0702, lng: 72.88, accuracy: 12, at: DateTime(2026, 12, 30));
  PlaceProblem problem = PlaceProblem.off;
  PlaceProblem? opened;
  final moves = StreamController<Fix>.broadcast();
  @override
  Stream<Fix> follow() => moves.stream;
  @override
  Future<Fix> find() async => fix ?? (throw PlaceUnknown(problem));
  @override
  Future<void> openSettings(PlaceProblem p) async => opened = p;
  String? words;
  bool never = false;
  @override
  Future<String?> address(Fix fix) => never ? Completer<String?>().future : Future.value(words);
}

class FakeCamera implements Camera {
  FakeCamera(this.dir);
  final Directory dir;
  int n = 0;
  String? waiting;
  @override
  Future<String?> take() async => (File('${dir.path}/c${n++}.jpg')..writeAsBytesSync([1, 2, 3])).path;
  @override
  Future<String?> lost() async => waiting;
}

/// Stands in for the pictures of the map: none are loaded in a test, which says itself that they came or failed.
class FakeTiles {
  late VoidCallback onShown, onFailed;
  Widget view({required VoidCallback onShown, required VoidCallback onFailed}) {
    this.onShown = onShown;
    this.onFailed = onFailed;
    return const SizedBox(key: Key('tiles'));
  }
}

/// Stands in for the front camera, which is ready at once unless [broken].
class FakeSelfie {
  FakeSelfie([this.camera]);
  final FakeCamera? camera;
  bool broken = false, fails = false;
  Widget view({required void Function(Future<String?> Function()) onReady, required VoidCallback onFailed}) =>
      _FakeFace(onStart: () => broken ? onFailed() : onReady(() async => fails ? null : await camera?.take()));
}

class _FakeFace extends StatefulWidget {
  const _FakeFace({required this.onStart});
  final VoidCallback onStart;
  @override
  State<_FakeFace> createState() => _FakeFaceState();
}

class _FakeFaceState extends State<_FakeFace> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onStart());
  }

  @override
  Widget build(BuildContext context) => const SizedBox(key: Key('face'));
}

/// Stands in for the camera view: the test reads a code by calling [onCode].
class FakeScanner {
  late void Function(String) onCode;
  late VoidCallback onFailed;
  Widget view({required void Function(String) onCode, required VoidCallback onFailed}) {
    this.onCode = onCode;
    this.onFailed = onFailed;
    return const SizedBox(key: Key('camera'));
  }
}

void main() {
  late FakeServer server;
  late LocalDb db;
  late Services s;
  late FakePlace place;
  late FakeCamera camera;
  late Directory dir;
  late FakeScanner scanner;
  final links = <Uri>[];

  Future<void> begin(WidgetTester w, {bool signedIn = true, Lang lang = Lang.en, String role = 'MAITRIN', double text = 1, Size size = const Size(360, 740)}) async {
    w.view.physicalSize = size;
    w.view.devicePixelRatio = 1;
    w.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(w.view.reset);
    addTearDown(w.platformDispatcher.clearAllTestValues);
    var n = 0;
    await w.runAsync(() async {
      server = FakeServer()..role = role;
      scanner = FakeScanner();
      db = await memoryDb();
      dir = Directory.systemTemp.createTempSync();
      final api = server.api();
      final sync = Sync(api: api, db: db);
      place = FakePlace();
      camera = FakeCamera(dir);
      links.clear();
      s = Services(
          api: api, db: db, sync: sync, t: Texts(lang), place: place, camera: camera, scanner: scanner.view, selfie: FakeSelfie(camera).view, tiles: FakeTiles().view, phoneName: 'Redmi', appVersion: '1',
          newId: () => '00000000-0000-4000-8000-${'${n++}'.padLeft(12, '0')}', now: () => DateTime(2026, 12, 30, 9),
          labelsOut: (_, _, {required print}) async {}, receiptOut: (_, _, {required print}) async {},
          openLink: (u) async {
            links.add(u);
            return true;
          });
      if (signedIn) {
        await signIn(api);
        await sync.open();
        await sync.run();
      }
      await db.setSetting('safe:9833300001', '2026-12-30'); // gloves and mask are confirmed
    });
    addTearDown(() async {
      s.sync.dispose();
      dir.deleteSync(recursive: true);
    });
    await w.pumpWidget(SmartMaitrinApp(s));
    await w.pumpAndSettle();
  }

  /// Lets the database and the files do their work, then draws.
  Future<void> settle(WidgetTester w) async {
    for (var i = 0; i < 4 || (s.sync.busy && i < 40); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await w.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> tap(WidgetTester w, String key) async {
    final f = find.byKey(Key(key));
    await w.ensureVisible(f);
    await w.pump();
    await w.tap(f);
    await settle(w);
  }

  Future<void> write(WidgetTester w, String key, String text) async {
    await w.ensureVisible(find.byKey(Key(key)));
    await w.enterText(find.byKey(Key(key)), text);
    await settle(w);
  }

  Future<void> toStop(WidgetTester w, int id) async {
    if (find.byKey(const Key('start')).evaluate().isNotEmpty) await tap(w, 'start');
    await tap(w, 'nav-schools');
    await tap(w, 'trip-5');
    await tap(w, 'stop-$id');
  }

  /// From the first page into the questions of the next school.
  Future<void> toGive(WidgetTester w) async {
    await tap(w, 'start');
    await tap(w, 'go');
  }

  /// Answers all of them and stands before the save button.
  Future<void> giveAll(WidgetTester w) async {
    await tap(w, 'next');
    await tap(w, 'take-photo');
    await tap(w, 'next');
    await tap(w, 'take-receipt');
    await tap(w, 'next');
  }

  Future<void> back(WidgetTester w) async {
    await w.tap(find.byType(BackButton));
    await settle(w);
    await w.pumpAndSettle();
  }

  /// The number on a count of the first page.
  void counts(String key, String number) => expect(find.descendant(of: find.byKey(Key(key)), matching: find.text(number)), findsOneWidget, reason: '$key $number');

  testWidgets('signs in and shows the trips', (w) async {
    await begin(w, signedIn: false, lang: Lang.mr);
    await tap(w, 'sign-in');
    expect(find.text('१० अंकी मोबाइल नंबर टाका'), findsOneWidget);
    await write(w, 'mobile', '9833300001');
    await write(w, 'pin', '482915');
    await tap(w, 'sign-in');
    expect(find.text('160 पॅड'), findsOneWidget);
    expect(find.text('2 शाळा'), findsOneWidget);
    counts('count-pads', '160');
    await tap(w, 'nav-schools');
    expect(find.text('शाळा: 2'), findsOneWidget);
    expect(find.text('School 11'), findsOneWidget);
    expect(find.textContaining('2 पैकी 0 शाळा पूर्ण'), findsOneWidget);
  });

  testWidgets('signing in without network says so', (w) async {
    await begin(w, signedIn: false);
    server.online = false;
    await write(w, 'mobile', '9833300001');
    await write(w, 'pin', '482915');
    await tap(w, 'sign-in');
    expect(find.text('No network. Signing in needs the network.'), findsOneWidget);
  });

  testWidgets('starts the trip and delivers pads, one question after the other', (w) async {
    await begin(w);
    await tap(w, 'start');
    expect(server.departed, isTrue);
    expect(server.startBody!['takenAt'], DateTime(2026, 12, 30, 9).toUtc().toIso8601String());
    expect(find.text('School 11'), findsOneWidget);
    expect(find.text('80 pads, 10 packets'), findsOneWidget);
    await tap(w, 'call');
    await tap(w, 'directions');
    expect(links.map((u) => u.scheme), ['tel', 'https']);
    await tap(w, 'go');
    expect(find.text('Pads given now'), findsOneWidget); // no question about the pads of last month
    expect(find.textContaining('last month'), findsNothing);
    await tap(w, 'less');
    expect(find.text('9 packets'), findsOneWidget);
    await tap(w, 'more');
    await tap(w, 'next');
    expect(find.byKey(const Key('next')), findsNothing);
    await tap(w, 'take-photo');
    await tap(w, 'next');
    await tap(w, 'take-receipt');
    await tap(w, 'next');
    expect(find.text('Location saved. 22 m from the school.'), findsOneWidget);
    await tap(w, 'save');
    expect(server.forms.single, containsPair('givenPads', '80'));
    expect(server.forms.single, containsPair('leftPads', '0'));
    expect(server.forms.single, containsPair('mocked', 'false'));
    expect(find.text('80 pads given'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('School 12'), findsOneWidget);
    await tap(w, 'go-on');
    expect(find.text('School 12'), findsOneWidget);
    counts('count-done', '1');
    counts('count-left', '1');
    await tap(w, 'go');
    await giveAll(w);
    await tap(w, 'save');
    expect(find.textContaining('Go back to the hub'), findsOneWidget);
    await tap(w, 'go-on');
    expect(find.text('Your work is done'), findsOneWidget);
    expect(find.byKey(const Key('go')), findsNothing);
  });

  testWidgets('delivers without network and says that it is not sent yet', (w) async {
    await begin(w);
    server.online = false;
    await toGive(w);
    await giveAll(w);
    await tap(w, 'save');
    expect(find.text('Will be sent when there is network'), findsOneWidget);
    await tap(w, 'go-on');
    expect(find.text('No network. You can go on working.'), findsOneWidget);
    await tap(w, 'nav-schools');
    await tap(w, 'trip-5');
    await tap(w, 'stop-11');
    expect(find.text('Not sent yet'), findsOneWidget);
    expect(find.text('80 pads given'), findsOneWidget);
    expect(find.byKey(const Key('give')), findsNothing);
    server.online = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.text('Not sent yet'), findsNothing);
    expect(server.forms, hasLength(1));
  });

  testWidgets('does not go on from a question without a right answer, and does not save without a location', (w) async {
    await begin(w);
    place.fix = null;
    await toGive(w);
    for (final (given, error) in [('81', 'Enter 0 to 80 pads'), ('79', 'Enter whole packets of 8'), ('0', 'Nothing was given')]) {
      await write(w, 'given', given);
      await tap(w, 'next');
      expect(find.textContaining(error), findsWidgets);
      expect(find.text('Pads given now'), findsOneWidget);
    }
    await write(w, 'given', '72');
    await tap(w, 'next');
    expect(find.text('Location is off. Turn it on.'), findsNothing); // not before the photo
    await tap(w, 'take-photo');
    expect(find.text('Location is off. Turn it on.'), findsOneWidget);
    await tap(w, 'next');
    await tap(w, 'take-receipt');
    await tap(w, 'next');
    expect(find.text('Is this right?'), findsOneWidget);
    expect(find.text('Location is off. Turn it on.'), findsOneWidget);
    await tap(w, 'save');
    expect(s.sync.entries, isEmpty);
    place.fix = Fix(lat: 19.08, lng: 72.88, accuracy: 10, at: DateTime(2026));
    await tap(w, 'find');
    expect(find.textContaining('1.11 km from the school'), findsOneWidget);
    await tap(w, 'save');
    expect(server.forms.single, containsPair('givenPads', '72'));
  });

  testWidgets('the location is taken again with the photo, is shown, sent, and kept with the draft', (w) async {
    await begin(w);
    place.fix = Fix(lat: 19.2, lng: 72.88, accuracy: 12, at: DateTime(2026, 12, 30, 8)); // still on the road
    await toGive(w);
    await tap(w, 'next');
    expect(find.textContaining('Location saved'), findsNothing);
    place.fix = Fix(lat: 19.0702, lng: 72.88, accuracy: 9, at: DateTime(2026, 12, 30, 8, 59));
    await tap(w, 'take-photo');
    expect(find.text('Location saved. 22 m from the school.'), findsOneWidget);
    // left and opened again elsewhere: the place of the photo counts
    place.fix = Fix(lat: 19.3, lng: 72.88, accuracy: 12, at: DateTime(2026, 12, 30, 9));
    await back(w);
    await back(w);
    await tap(w, 'go');
    await tap(w, 'take-receipt');
    await tap(w, 'next');
    expect(find.text('Location saved. 22 m from the school.'), findsOneWidget);
    await tap(w, 'save');
    expect((server.forms.single['lat'], server.forms.single['accuracy']), ('19.0702', '9.0'));
    expect(server.forms.single['locationAt'], DateTime(2026, 12, 30, 8, 59).toUtc().toIso8601String());
  });

  testWidgets('the place of the photo is told in words when the phone knows them, is kept with the draft and sent', (w) async {
    await begin(w);
    place.words = 'Station Road, Kurla, Mumbai 400070';
    await toGive(w);
    await tap(w, 'next');
    expect(find.textContaining('Station Road'), findsNothing);
    await tap(w, 'take-photo');
    expect(find.text('Photo taken at: Station Road, Kurla, Mumbai 400070\nLocation saved. 22 m from the school.'), findsOneWidget);
    place.words = null; // the network is gone when the page is opened again
    await back(w);
    await back(w);
    await tap(w, 'go');
    await tap(w, 'take-receipt');
    await tap(w, 'next');
    expect(find.textContaining('Station Road'), findsOneWidget);
    await tap(w, 'save');
    expect(server.forms.single['address'], 'Station Road, Kurla, Mumbai 400070');
  });

  testWidgets('an address that never comes holds up nothing, and one that is too long is cut', (w) async {
    await begin(w);
    place.never = true;
    await toGive(w);
    await giveAll(w);
    expect(find.text('Location saved. 22 m from the school.'), findsOneWidget);
    await tap(w, 'save');
    expect(server.forms.single.containsKey('address'), isFalse);
    place
      ..never = false
      ..words = 'x' * 400;
    await tap(w, 'go-on');
    await tap(w, 'go');
    await giveAll(w);
    await tap(w, 'save');
    expect(server.forms.last['address'], hasLength(300));
  });

  testWidgets('a photo taken elsewhere gets the address of its own place', (w) async {
    await begin(w);
    place.words = 'First Road';
    await toGive(w);
    await tap(w, 'next');
    await tap(w, 'take-photo');
    expect(find.textContaining('First Road'), findsOneWidget);
    place
      ..words = null
      ..fix = Fix(lat: 20.1108, lng: 72.88, accuracy: 9, at: DateTime(2026, 12, 30, 9));
    await tap(w, 'take-photo');
    expect(find.textContaining('First Road'), findsNothing);
    expect(find.textContaining('115.73 km from the school'), findsOneWidget);
  });

  testWidgets('a photo without a new location keeps the one that was found before', (w) async {
    await begin(w);
    await toGive(w);
    await tap(w, 'next');
    place.fix = null;
    await tap(w, 'take-photo');
    expect(find.text('Location saved. 22 m from the school.'), findsOneWidget);
  });

  testWidgets('goes back question by question and keeps what was filled in when the page is left', (w) async {
    await begin(w);
    await toGive(w);
    await write(w, 'given', '72');
    await tap(w, 'next');
    await tap(w, 'take-photo');
    await back(w);
    expect(find.text('Pads given now'), findsOneWidget);
    await back(w);
    expect(find.byKey(const Key('go')), findsOneWidget);
    await tap(w, 'go');
    expect(find.text('Photo of the signed receipt'), findsOneWidget);
    await back(w);
    expect(find.text('Take again'), findsOneWidget);
    await back(w);
    expect(find.text('72'), findsOneWidget);
  });

  testWidgets('goes on with the picture when Android ended the app at the camera', (w) async {
    await begin(w, signedIn: false);
    await w.runAsync(() async {
      camera.waiting = await camera.take();
      await signIn(s.api);
      await db.saveDraft('9833300001', Draft(stopId: 11, given: '72', taking: 'photo'));
      await s.sync.open();
      await s.sync.run();
    });
    await settle(w);
    expect(find.text('Photo of the handover'), findsOneWidget);
    expect(find.text('Take again'), findsOneWidget);
    await tap(w, 'next');
    await tap(w, 'take-receipt');
    await tap(w, 'next');
    expect(find.text('72 pads, 9 packets'), findsOneWidget);
  });

  testWidgets('a school that could not be served from its first question', (w) async {
    await begin(w);
    await toGive(w);
    await tap(w, 'not-served');
    await tap(w, 'rClosed');
    expect(server.stops[11]!['reason'], 'School is closed');
    expect(find.text('Pads not given: School is closed'), findsOneWidget);
    await tap(w, 'go-on');
    expect(find.text('School 12'), findsOneWidget);
  });

  testWidgets('says why a school was not served, and can still give pads later', (w) async {
    await begin(w, lang: Lang.hi);
    await toStop(w, 11);
    await tap(w, 'not-served');
    await tap(w, 'rOther');
    await tap(w, 'save-reason');
    expect(find.text('कारण कम से कम 3 अक्षरों में लिखें'), findsOneWidget);
    await tap(w, 'rClosed');
    expect(server.stops[11]!['reason'], 'School is closed');
    expect(find.text('स्कूल बंद है'), findsOneWidget);
    expect(find.byKey(const Key('give')), findsOneWidget);
    expect(find.byKey(const Key('not-served')), findsNothing);
  });

  testWidgets('a refused entry is shown with its reason, is filled in again and corrected', (w) async {
    await begin(w);
    await toGive(w);
    await tap(w, 'less');
    await giveAll(w);
    server.refuseWith = 'Something the app does not know';
    await tap(w, 'save');
    expect(find.textContaining('Something the app does not know'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    server.refuseWith = null;
    await tap(w, 'go-on');
    expect(find.textContaining('Something the app does not know'), findsOneWidget);
    await tap(w, 'give');
    expect(find.text('72'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tap(w, 'next');
    }
    await tap(w, 'save');
    expect(s.sync.entries, isEmpty);
    expect(server.forms, hasLength(1));
  });

  testWidgets('does not sign out while entries wait', (w) async {
    await begin(w);
    server.online = false;
    await tap(w, 'start');
    await tap(w, 'nav-me');
    await tap(w, 'sign-out');
    expect(s.api.person, isNotNull);
    server.online = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    await w.pump(const Duration(seconds: 5));
    await tap(w, 'sign-out');
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
  });

  testWidgets('asks for the PIN on every page when the sign-in has ended', (w) async {
    await begin(w);
    await toStop(w, 11);
    server.pinNeeded = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.textContaining('Your saved entries are kept'), findsOneWidget);
  });

  testWidgets('opens the way through the schools that still wait in Google Maps, no more than it takes from a phone', (w) async {
    await begin(w);
    server.stops.clear();
    server.stops.addAll({for (var n = 1; n <= 7; n++) n: {'status': n == 1 ? 'DELIVERED' : 'WAITING', 'lat': n == 3 ? null : 19.0 + n, 'lng': 72.0}});
    await w.runAsync(s.sync.run);
    await settle(w);
    await tap(w, 'nav-schools');
    await tap(w, 'trip-5');
    await tap(w, 'route');
    expect(links.single.queryParameters, {'api': '1', 'waypoints': '21.0,72.0|23.0,72.0|24.0,72.0', 'destination': '25.0,72.0', 'travelmode': 'driving', 'dir_action': 'navigate'});
    expect(find.textContaining('next 4 schools'), findsOneWidget);
  });

  testWidgets('has no route for the last school', (w) async {
    await begin(w);
    server.stops.removeWhere((id, _) => id != server.stops.keys.first);
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.byKey(const Key('directions')).evaluate().length + find.byKey(const Key('start')).evaluate().length, greaterThan(0));
    await tap(w, 'nav-schools');
    await tap(w, 'trip-5');
    expect(find.byKey(const Key('route')), findsNothing);
  });

  testWidgets('a trip that is not loaded cannot be started', (w) async {
    await begin(w);
    server.loaded = false;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.textContaining('has not loaded the pads yet'), findsOneWidget);
    expect(find.byKey(const Key('start')), findsNothing);
    server.loaded = true;
    await tap(w, 'update');
    expect(find.byKey(const Key('start')), findsOneWidget);
  });

  testWidgets('without a trip today it says when the next one is', (w) async {
    await begin(w);
    expect(find.byKey(const Key('next-trip')), findsNothing);
    server.tomorrow = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.text('You have no trip today.'), findsOneWidget);
    expect(find.text('Next trip: 31-12-2026'), findsOneWidget);
    expect(find.byKey(const Key('start')), findsNothing);
  });

  testWidgets('a driver goes on with waste while the pads are not loaded, and starts the trip first when they are', (w) async {
    await begin(w, role: 'DRIVER');
    expect(find.byKey(const Key('start')), findsOneWidget);
    counts('count-left', '2');
    server.loaded = false;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.text('Scan sanitary bin'), findsOneWidget);
    expect(find.text('2 sanitary bins'), findsOneWidget);
  });

  // ---- waste

  Future<void> read(WidgetTester w, String text) async {
    scanner.onCode(text);
    await settle(w);
  }

  testWidgets('a cleaner sees the waste work and no trips; a Maitrin only trips', (w) async {
    await begin(w, role: 'CLEANER');
    expect(find.text('Hello, Cleaner'), findsOneWidget);
    expect(find.text('School 11'), findsOneWidget);
    await tap(w, 'nav-bins');
    expect(find.text('Sanitary Bins: 2'), findsOneWidget);
    expect(find.text('0 of 2 sanitary bins done'), findsOneWidget);
    expect(find.byKey(const Key('nav-schools')), findsNothing);
    expect(find.textContaining('No network'), findsNothing);
  });

  testWidgets('a driver without waste work reads nothing about it', (w) async {
    await begin(w, role: 'DRIVER');
    counts('count-bins', '2');
    server.wasteGone = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(find.byKey(const Key('count-bins')), findsNothing);
    expect(find.textContaining('ustbin'), findsNothing);
  });

  testWidgets('scans a dustbin and saves its bags without network, then finishes the school', (w) async {
    await begin(w, role: 'CLEANER');
    server.online = false;
    await tap(w, 'go');
    await read(w, labelText(codes[21]!));
    expect(find.text('Sanitary Bin 1, Washroom 1'), findsOneWidget);
    await tap(w, 'next'); // nothing was chosen
    expect(find.text('How many bags?'), findsOneWidget);
    await tap(w, 'bags-6');
    await tap(w, 'more');
    expect(find.text('7'), findsOneWidget);
    await tap(w, 'bags-2');
    await tap(w, 'next');
    await tap(w, 'take-photo');
    await tap(w, 'next');
    await write(w, 'kg', '1,25');
    await tap(w, 'next');
    expect(find.text('1.25 kg'), findsOneWidget);
    await tap(w, 'save');
    expect(find.text('2 bags, 1.25 kg'), findsOneWidget);
    expect(find.text('Will be sent when there is network'), findsOneWidget);

    await tap(w, 'go-on'); // the next dustbin: the camera again
    expect(find.text('2 bags, 1.25 kg'), findsOneWidget);
    await read(w, labelText(codes[21]!));
    expect(find.text('This sanitary bin is already entered.'), findsOneWidget);
    await read(w, labelText(codes[22]!));
    await tap(w, 'noWaste');
    await tap(w, 'next');
    await tap(w, 'save');
    expect(find.text('This school is finished. Take the bags to the hub.'), findsOneWidget);
    await tap(w, 'go-on');
    expect(find.text('Your work is done'), findsOneWidget);

    server.online = true;
    await w.runAsync(s.sync.run);
    await settle(w);
    expect(server.forms.map((f) => (f['result'], f['bags'], f['grams'], f['label'])),
        [('COLLECTED', '2', '1250', labelText(codes[21]!)), ('NO_WASTE', null, null, labelText(codes[22]!))]);
    expect(server.forms.first['takenAt'], DateTime(2026, 12, 30, 9).toUtc().toIso8601String());
    expect((server.forms.first['lat'], server.forms.first['mocked']), ('19.0702', 'false'));
    expect(find.text('Not sent yet'), findsNothing);
  });

  testWidgets('says what is wrong with a code, and types one instead', (w) async {
    await begin(w, role: 'CLEANER');
    await tap(w, 'go');
    await read(w, 'https://example.org');
    expect(find.text('This is not the code of a sanitary bin.'), findsOneWidget);
    await read(w, labelText('ZZZZZZZZZZZZ'));
    expect(find.textContaining('not the code of a sanitary bin of this school'), findsOneWidget);
    server.online = false;
    await read(w, labelText('YYYYYYYYYYYY'));
    expect(find.textContaining('The phone does not know this code'), findsOneWidget);
    scanner.onFailed();
    await settle(w);
    expect(find.textContaining('The camera cannot be used'), findsOneWidget);
    await write(w, 'code', 'aaaa bbbb 3333');
    await tap(w, 'code-next');
    expect(find.text('Sanitary Bin 2, Washroom 2'), findsOneWidget);
  });

  testWidgets('a label that is newer than the list of the phone is found with network', (w) async {
    await begin(w, role: 'CLEANER');
    server.told = {22};
    await w.runAsync(s.sync.run);
    await settle(w);
    await tap(w, 'go');
    await read(w, labelText(codes[21]!));
    expect(find.text('Sanitary Bin 1, Washroom 1'), findsOneWidget);
  });

  testWidgets('bags need a photo and a weight that can be', (w) async {
    await begin(w, role: 'CLEANER');
    await tap(w, 'go');
    await read(w, labelText(codes[21]!));
    await tap(w, 'bags-1');
    await tap(w, 'next');
    expect(find.byKey(const Key('next')), findsNothing);
    await tap(w, 'take-photo');
    await tap(w, 'next');
    await write(w, 'kg', '900');
    await tap(w, 'next');
    expect(find.textContaining('Enter kg up to 500'), findsOneWidget);
    await write(w, 'kg', '');
    await tap(w, 'next');
    expect(find.text('Not weighed'), findsOneWidget);
    await tap(w, 'save');
    expect((server.forms.single['bags'], server.forms.single.containsKey('grams')), ('1', false));
  });

  testWidgets('saves without a location when none is found', (w) async {
    await begin(w, role: 'CLEANER');
    place.fix = null;
    await tap(w, 'go');
    await read(w, labelText(codes[21]!));
    await tap(w, 'noWaste');
    await tap(w, 'next');
    expect(find.textContaining('No location'), findsOneWidget);
    await tap(w, 'save');
    expect(server.forms.single.containsKey('lat'), isFalse);
  });

  testWidgets('says why waste could not be collected', (w) async {
    await begin(w, role: 'CLEANER', lang: Lang.mr);
    await tap(w, 'go');
    await tap(w, 'missed');
    await tap(w, 'missed-22');
    await tap(w, 'wLocked');
    expect((server.forms.single['result'], server.forms.single['binId'], server.forms.single['reason']), ('NOT_COLLECTED', '22', 'The washroom is locked'));
    expect(find.text('कचरापेटी 2: शौचालयाला कुलूप आहे'), findsOneWidget);
  });

  testWidgets('does not send anybody to the hub without bags', (w) async {
    await begin(w, role: 'CLEANER');
    await tap(w, 'nav-bins');
    await tap(w, 'job-7');
    for (final b in [21, 22]) {
      await tap(w, 'missed-$b');
      await tap(w, 'wClosed');
    }
    expect(find.text('This school is finished.'), findsOneWidget);
  });

  testWidgets('goes on with the dustbin when Android ended the app at the camera', (w) async {
    await begin(w, role: 'CLEANER', signedIn: false);
    await w.runAsync(() async {
      camera.waiting = (File('${dir.path}/lost.jpg')..writeAsBytesSync([1])).path;
      await signIn(s.api);
      await db.saveBinDraft('9833300001', BinDraft(requestId: 7, binId: 21, label: labelText(codes[21]!), bags: 5, kg: '3', taking: true));
      await s.sync.open();
      await s.sync.run();
    });
    await settle(w);
    expect(find.text('Sanitary Bin 1, Washroom 1'), findsOneWidget);
    expect(find.text('Take again'), findsOneWidget);
    await tap(w, 'next');
    await tap(w, 'next');
    await tap(w, 'save');
    expect((server.forms.single['bags'], server.forms.single['grams']), ('5', '3000'));
  });

  testWidgets('a refused dustbin is shown with its reason and can be removed', (w) async {
    await begin(w, role: 'CLEANER');
    await tap(w, 'go');
    await read(w, labelText(codes[21]!));
    server.bins[21] = {'result': 'NO_WASTE', 'bags': 0};
    await tap(w, 'noWaste');
    await tap(w, 'next');
    await tap(w, 'save');
    expect(find.textContaining('This sanitary bin is already entered.'), findsOneWidget);
    await tap(w, 'go-on');
    await w.ensureVisible(find.text('Saved entries').first);
    await w.tap(find.text('Saved entries').first);
    await settle(w);
    expect(find.text('No waste in the sanitary bin'), findsOneWidget);
    expect(find.text('School 11, Sanitary Bin 1'), findsOneWidget);
    await tap(w, 'remove-${s.sync.entries.single.id}');
    await tap(w, 'remove-yes');
    expect(s.sync.entries, isEmpty);
  });

  for (final lang in Lang.values) {
    testWidgets('waste pages fit a small phone with the largest text: ${lang.label}', (w) async {
      await begin(w, role: 'CLEANER', lang: lang, text: 2, size: const Size(320, 568));
      server.online = false;
      await tap(w, 'go');
      await tap(w, 'to-type');
      await write(w, 'code', 'AAAABBBB2222');
      await tap(w, 'to-scan');
      await read(w, 'nothing');
      await read(w, labelText(codes[21]!));
      await tap(w, 'bags-6');
      await tap(w, 'next');
      await tap(w, 'take-photo');
      await tap(w, 'next');
      await write(w, 'kg', '900');
      await tap(w, 'next');
      await write(w, 'kg', '12.345');
      await tap(w, 'next');
      await tap(w, 'save');
      expect(w.takeException(), isNull);
      await tap(w, 'go-on');
      await tap(w, 'missed');
      await tap(w, 'wGone');
      await tap(w, 'go-on');
      await tap(w, 'nav-bins');
      await tap(w, 'job-7');
      expect(w.takeException(), isNull);
      server.online = true;
      await w.runAsync(s.sync.run);
      await settle(w);
    });

    testWidgets('fits a small phone with the largest text: ${lang.label}', (w) async {
      await begin(w, lang: lang, text: 2, size: const Size(320, 568));
      server.online = false;
      await toGive(w);
      await tap(w, 'not-served');
      await tap(w, 'rOther');
      await tap(w, 'rRoad');
      await tap(w, 'go-on');
      await tap(w, 'go');
      await write(w, 'given', '79');
      await tap(w, 'next');
      await write(w, 'given', '72');
      await tap(w, 'next');
      await tap(w, 'take-photo');
      await tap(w, 'next');
      await tap(w, 'take-receipt');
      await tap(w, 'next');
      await tap(w, 'save');
      expect(w.takeException(), isNull);
      await tap(w, 'go-on');
      await tap(w, 'nav-schools');
      await tap(w, 'trip-5');
      await tap(w, 'stop-11');
      expect(w.takeException(), isNull);
      server.online = true;
      await w.runAsync(s.sync.run);
      await settle(w);
    });
  }
}
