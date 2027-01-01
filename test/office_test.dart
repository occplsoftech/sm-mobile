import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/api/api_client.dart';
import 'package:smart_maitrin/data/local_db.dart';
import 'package:smart_maitrin/data/sync.dart';
import 'package:smart_maitrin/device/photos.dart';
import 'package:smart_maitrin/i18n/texts.dart';
import 'package:smart_maitrin/ui/app.dart';
import 'package:smart_maitrin/ui/services.dart';

import 'api_client_test.dart' show MemorySecrets;
import 'app_test.dart' show FakePlace, FakeScanner, FakeSelfie, FakeTiles;
import 'fake_office.dart';
import 'fake_server.dart' show memoryDb, signIn;

/// What a school and a hub manager do in the app.
void main() {
  late FakeOffice office;
  late LocalDb db;
  late Services s;
  final links = <Uri>[];
  final receipts = <(String, Uint8List, bool)>[];

  Future<void> settle(WidgetTester w) async {
    for (var i = 0; i < 4 || (s.sync.busy && i < 40); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await w.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> begin(WidgetTester w, String role, {Lang lang = Lang.en, double text = 1, Size size = const Size(360, 740), void Function(FakeOffice)? set}) async {
    w.view.physicalSize = size;
    w.view.devicePixelRatio = 1;
    w.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(w.view.reset);
    addTearDown(w.platformDispatcher.clearAllTestValues);
    links.clear();
    receipts.clear();
    await w.runAsync(() async {
      office = FakeOffice(role);
      set?.call(office);
      db = await memoryDb();
      final api = ApiClient(base: 'http://x', web: office.client, secrets: MemorySecrets());
      s = Services(
          api: api, db: db, sync: Sync(api: api, db: db, now: () => DateTime(2026, 12, 30, 9)), t: Texts(lang), place: FakePlace(), camera: _NoCamera(), scanner: FakeScanner().view, selfie: FakeSelfie().view, tiles: FakeTiles().view,
          phoneName: 'Redmi', appVersion: '1', newId: () => 'x', now: () => DateTime(2026, 12, 30, 9),
          labelsOut: (_, _, {required print}) async {}, receiptOut: (name, png, {required print}) async => receipts.add((name, png, print)),
          openLink: (u) async {
            links.add(u);
            return true;
          });
      await signIn(api);
      await s.sync.open();
      await s.sync.run();
    });
    addTearDown(() => s.sync.dispose());
    await w.pumpWidget(SmartMaitrinApp(s));
    await settle(w);
  }

  Future<void> tap(WidgetTester w, String key) async {
    final f = find.byKey(Key(key));
    await Scrollable.ensureVisible(w.element(f), alignment: .5);        // the middle: a card may be taller than the page
    await w.pump();
    await w.tap(f);
    await settle(w);
  }

  Future<void> write(WidgetTester w, String key, String text) async {
    await w.ensureVisible(find.byKey(Key(key)));
    await w.enterText(find.byKey(Key(key)), text);
    await settle(w);
  }

  bool enabled(WidgetTester w, String key) => w.widget<ButtonStyleButton>(find.descendant(of: find.byKey(Key(key)), matching: find.bySubtype<ButtonStyleButton>(), matchRoot: true).first).enabled;

  group('school', () {
    testWidgets('sees what arrives today, by whom and when', (w) async {
      await begin(w, 'PRINCIPAL');
      expect(find.text('Hello, Principal'), findsOneWidget);
      expect(find.text('Rajmata High School'), findsOneWidget);
      expect(find.text('Pads arrive today'), findsOneWidget);
      expect(find.text('3,424 pads'), findsOneWidget);
      expect(find.text('428 packets, Expected at 09:01'), findsOneWidget);
      expect(find.text('MH00DM0001, Sunita Shinde (Maitrin)'), findsOneWidget);
      expect(find.text('Count the pads. Sign and stamp the receipt.'), findsOneWidget);
    });

    testWidgets('sees another day, and when nothing is planned', (w) async {
      await begin(w, 'SCHOOL_STAFF', set: (o) => o.arriving = {...o.arriving!, 'day': '2027-01-04', 'today': false});
      expect(find.text('Hello, School staff'), findsOneWidget);
      expect(find.text('Pads arrive on 04-01-2027'), findsOneWidget);
      expect(find.text('Count the pads. Sign and stamp the receipt.'), findsNothing);
      office.arriving = null;
      office.nextDelivery = {'day': '2027-01-15', 'changed': false, 'reason': null};
      await w.runAsync(s.sync.run);
      await settle(w);
      expect(find.text('No pads are on the way now.'), findsOneWidget);
      expect(find.text('Next delivery: 15-01-2027'), findsOneWidget);
    });

    testWidgets('confirms that everything came', (w) async {
      await begin(w, 'PRINCIPAL', set: (o) => o.deliveries = [FakeOffice.delivery(3)]);
      expect(find.text('Pads were delivered, 30-12-2026'), findsOneWidget);
      await tap(w, 'check');
      expect(find.text('Did you get this many pads?'), findsOneWidget);
      expect(find.text('This cannot be changed after sending.'), findsOneWidget);
      await tap(w, 'all-came');
      expect(office.sent.single.$1, '/api/smart/my-school/deliveries/3/confirm');
      expect(office.sent.single.$2, {'pads': 3424, 'version': 4});
      expect(find.text('Thank you'), findsOneWidget);
      await tap(w, 'go-on');
      expect(find.text('Pads arrive today'), findsOneWidget);
      expect(find.byKey(const Key('check')), findsNothing);
    });

    testWidgets('counts the packets when fewer came, and looks once more before sending', (w) async {
      await begin(w, 'PRINCIPAL', set: (o) => o.deliveries = [FakeOffice.delivery(3)]);
      await tap(w, 'check');
      await tap(w, 'fewer');
      expect(enabled(w, 'next'), isFalse);
      await tap(w, 'less');
      expect(find.text('3,416 pads'), findsOneWidget);
      await write(w, 'packets', '429');
      expect(enabled(w, 'next'), isFalse);
      await write(w, 'packets', '420');
      expect(find.text('3,360 pads'), findsOneWidget);
      expect(find.text('8 packets (64 pads) are missing'), findsOneWidget);
      await tap(w, 'next');
      expect(office.sent, isEmpty);
      await tap(w, 'send');
      expect(office.sent.single.$2, {'pads': 3360, 'version': 4});
      expect(find.text('Thank you'), findsOneWidget);
    });

    testWidgets('is told when there is no network or the server refuses, and nothing is lost', (w) async {
      await begin(w, 'PRINCIPAL', set: (o) => o.deliveries = [FakeOffice.delivery(3)]);
      await tap(w, 'check');
      office.online = false;
      await tap(w, 'all-came');
      expect(find.text('No answer from the server. Check the network and try again.'), findsOneWidget);
      office.online = true;
      office.refuse = (409, {'message': 'This delivery was already confirmed.'});
      await tap(w, 'all-came');
      expect(find.text('This delivery was already answered.'), findsOneWidget);
    });

    testWidgets('opens a receipt and sends or prints it', (w) async {
      await begin(w, 'PRINCIPAL', set: (o) => o.deliveries = [FakeOffice.delivery(4), FakeOffice.delivery(3, status: 'CONFIRMED', confirmed: 3424)]);
      await tap(w, 'nav-receipts');
      expect(find.text('Please check'), findsOneWidget);
      await tap(w, 'delivery-3');
      expect(find.text('DL-2026-00003'), findsOneWidget);
      expect(find.text('DEMO-1'), findsOneWidget);
      expect(find.text('Confirmed by the school'), findsOneWidget);
      await tap(w, 'send-pdf');
      await tap(w, 'print');
      expect([for (final r in receipts) (r.$1, r.$3)], [('DL-2026-00003', false), ('DL-2026-00003', true)]);
      expect(receipts.first.$2.sublist(1, 4), 'PNG'.codeUnits);
      await tap(w, 'back');
      await tap(w, 'delivery-4');                       // not answered yet: the question comes, not a receipt
      expect(find.text('Did you get this many pads?'), findsOneWidget);
    });

    for (final role in ['PRINCIPAL', 'SCHOOL_STAFF']) {
      testWidgets('a $role sends new numbers of girls, and sees that they wait', (w) async {
        await begin(w, role);
        expect(find.text('58 girls approved'), findsOneWidget);
        await tap(w, 'girls');
        expect(find.text('Class 8'), findsOneWidget);
        await tap(w, 'girls-change');
        await write(w, 'girls-9', '');
        await tap(w, 'girls-send');
        expect(office.sent, isEmpty);
        expect(find.text(texts['between0']!.first.replaceAll('{x}', '2,000')), findsOneWidget);
        await write(w, 'girls-9', '41');
        office.refuse = (400, {'message': 'Invalid input', 'fieldErrors': {'girls': 'These are already the approved numbers'}});
        await tap(w, 'girls-send');
        expect(find.text('These are already the approved numbers.'), findsOneWidget);
        await tap(w, 'girls-send');
        expect(office.sent.single.$1, '/api/smart/my-school/counts');
        expect(office.sent.single.$2, {'girls': {'8': 30, '9': 41}});
        expect(find.text('Numbers sent'), findsOneWidget);
        await tap(w, 'go-on');
        expect(find.textContaining('Waiting for the officer'), findsOneWidget);
        await tap(w, 'girls');
        expect(find.text('41'), findsOneWidget);
        expect(find.byKey(const Key('girls-change')), findsNothing);
      });
    }

    testWidgets('only looks at the numbers of girls when the server does not let it change them', (w) async {
      await begin(w, 'SCHOOL_STAFF', set: (o) => o.canPropose = false);
      await tap(w, 'girls');
      expect(find.text('30'), findsOneWidget);
      expect(find.byKey(const Key('girls-change')), findsNothing);
      expect(find.text('Only the principal can change the numbers.'), findsOneWidget);
    });

    for (final lang in Lang.values) {
      testWidgets('the numbers of girls fit on a small phone with large text, ${lang.name}', (w) async {
        await begin(w, 'PRINCIPAL', lang: lang, text: 1.6, size: const Size(320, 568));
        await tap(w, 'girls');
        expect(w.takeException(), isNull);
        await tap(w, 'girls-change');
        await write(w, 'girls-8', '');
        await tap(w, 'girls-send');
        expect(w.takeException(), isNull);
      });
    }

    testWidgets('reads why the last numbers of girls were refused, and fills in the first ones', (w) async {
      await begin(w, 'PRINCIPAL', set: (o) => o
        ..approved = null
        ..lastRejected = {'girls': {'8': 900}, 'total': 900, 'note': 'Class 8 looks too high'});
      await tap(w, 'girls');
      expect(find.textContaining('Class 8 looks too high'), findsOneWidget);
      await tap(w, 'girls-change');
      expect(find.byKey(const Key('girls-8')), findsOneWidget);
    });

    testWidgets('reports a problem to the hub and reads the answer to an earlier one', (w) async {
      await begin(w, 'PRINCIPAL', set: (o) => o.problems = [
        {'id': 5, 'details': 'The waste was not collected.', 'reportedAt': '2026-12-20T04:00:00Z', 'status': 'CLOSED', 'closingNote': 'Collected on Monday'},
      ]);
      await tap(w, 'nav-problem');
      expect(find.text('Collected on Monday'), findsOneWidget);
      expect(enabled(w, 'send'), isFalse);
      await tap(w, 'pBinBroken');
      await write(w, 'details', 'The lid is off');
      await tap(w, 'send');
      expect(office.sent.single.$1, '/api/smart/my-school/problems');
      expect(office.sent.single.$2, {'details': 'A sanitary bin is broken. The lid is off'});
      expect(find.text('The hub has your report'), findsOneWidget);
      await tap(w, 'go-on');
      await tap(w, 'pOther');
      await write(w, 'details', 'short');
      expect(enabled(w, 'send'), isFalse);
      await write(w, 'details', 'The gate is under repair');
      await tap(w, 'send');
      expect(office.sent.last.$2, {'details': 'The gate is under repair'});
    });

    testWidgets('sees who comes for the waste and what was taken', (w) async {
      await begin(w, 'PRINCIPAL', lang: Lang.mr);
      await tap(w, 'nav-waste');
      expect(find.text('Santosh Kamble येणार'), findsOneWidget);
      expect(find.text('31-12-2026 पर्यंत'), findsOneWidget);
      expect(find.text('3 पिशव्या, 1.4 किलो'), findsOneWidget);
      office.wasteWaiting = {...office.wasteWaiting!, 'collectorName': null};
      await w.runAsync(s.sync.run);
      await settle(w);
      expect(find.text('हब अजून कोणाला पाठवणार ते ठरवत आहे'), findsOneWidget);
    });

    testWidgets('shows the last known state without network, and says of when it is', (w) async {
      await begin(w, 'PRINCIPAL');
      office.online = false;
      await w.runAsync(s.sync.run);
      await settle(w);
      expect(find.text('3,424 pads'), findsOneWidget);
      expect(find.text('No network. This is how it was on 30-12 09:00.'), findsOneWidget);
    });

    testWidgets('a school that left the programme is told so', (w) async {
      await begin(w, 'PRINCIPAL', set: (o) => o.leftProgramme = true);
      expect(find.text('This school is not in the programme now.'), findsOneWidget);
      expect(find.byKey(const Key('nav-problem')), findsNothing);
    });

    testWidgets('signs out, and the next person does not see it', (w) async {
      await begin(w, 'PRINCIPAL');
      await tap(w, 'nav-me');
      expect(find.text('Saved entries'), findsNothing);
      await tap(w, 'sign-out');
      expect(find.byKey(const Key('sign-in')), findsOneWidget);
      expect(s.sync.desk, isNull);
    });
  });

  group('hub manager', () {
    testWidgets('sees the day: trip, stock, waste, team, problems', (w) async {
      await begin(w, 'MANAGER');
      for (final text in ['Hello, Manager', 'Anil Kadam', '2/4', 'Schools done today', '35,400', 'Pads in stock', '3', 'Waste jobs to give', '2 problems open']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('sees every school of the trip and calls the people on the vehicle', (w) async {
      await begin(w, 'MANAGER');
      await tap(w, 'count-trip');
      expect(find.text('6,520 pads on the vehicle now'), findsOneWidget);
      expect(find.text('3,152 pads, 64 missing'), findsOneWidget);
      expect(find.text('2,920 pads, confirmed by the school'), findsOneWidget);
      expect(find.text('3,424 pads, 09:01'), findsOneWidget);
      await tap(w, 'call-driver');
      await tap(w, 'call-maitrin');
      expect([for (final u in links) '$u'], ['tel:9820000031', 'tel:9820000032']);
    });

    testWidgets('sees a late trip too, and that a vehicle is not loaded', (w) async {
      await begin(w, 'MANAGER', set: (o) => o
        ..tripDays = ['2026-12-29', '2026-12-30', '2027-01-02']
        ..loadStatus = null);
      expect(find.text('Late, 29-12-2026'), findsOneWidget);
      expect(find.byKey(const Key('trip-7')), findsNothing);
      await tap(w, 'count-trip');
      expect(find.text('The pads are not loaded yet. Load them on the web page.'), findsOneWidget);
    });

    testWidgets('says when there is no trip', (w) async {
      await begin(w, 'MANAGER', set: (o) => o.tripDays = []);
      expect(find.text('No trip today'), findsOneWidget);
    });

    testWidgets('sees the stock and what is short', (w) async {
      await begin(w, 'MANAGER');
      await tap(w, 'nav-stock');
      for (final text in ['35,400', 'pads, 4,425 packets', '2,984 pads', '9,616 pads', '39,264 pads', '5,832 pads short', 'Batch DEMO-1', '35,400 pads, use by 29-05-2028']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('gives waste work of several schools to a cleaner', (w) async {
      await begin(w, 'MANAGER');
      await tap(w, 'nav-waste');
      expect(find.text('To give out 3'), findsOneWidget);
      expect(find.text('Given 1'), findsOneWidget);
      expect(find.text('Done 3'), findsOneWidget);
      expect(find.byKey(const Key('choose')), findsNothing);
      await tap(w, 'request-1');
      await tap(w, 'request-2');
      expect(find.text('Give the work of 2 schools'), findsOneWidget);
      await tap(w, 'choose');
      expect(find.text('Cleaner, 1 open'), findsOneWidget);
      expect(find.text('Cleaner, no work'), findsOneWidget);
      expect(find.text('Sunita Shinde'), findsNothing);              // a Maitrin does not collect waste
      expect(find.text('Old Cleaner'), findsNothing);
      expect(enabled(w, 'assign'), isFalse);
      await tap(w, 'person-34');
      expect(find.text('Give the work to Mina Pawar'), findsOneWidget);
      await tap(w, 'assign');
      expect(office.sent.single.$2, {'ids': [1, 2], 'collectorId': 34});
      expect(find.text('To give out 1'), findsOneWidget);
      expect(find.text('Given 3'), findsOneWidget);
      await tap(w, 'tab-done');
      expect(find.text('29-12-2026, 3 bags, 1.4 kg'), findsOneWidget);
    });

    testWidgets('gives a team member a new PIN', (w) async {
      await begin(w, 'MANAGER');
      await tap(w, 'nav-team');
      await tap(w, 'member-31');
      expect(find.byKey(const Key('release')), findsNothing);          // no phone is registered
      expect(enabled(w, 'save-pin'), isFalse);
      await write(w, 'new-pin', '123456');
      office.refuse = (400, {'message': 'Invalid input', 'fieldErrors': {'pin': 'Choose a PIN that is harder to guess'}});
      await tap(w, 'save-pin');
      expect(find.text('Choose a PIN that is harder to guess.'), findsOneWidget);
      await write(w, 'new-pin', '739105');
      await tap(w, 'save-pin');
      expect(office.sent.single.$1, '/api/smart/team/31/pin');
      expect(office.sent.single.$2, {'pin': '739105'});
      expect(find.textContaining('New PIN saved'), findsOneWidget);
      expect(find.textContaining('739105'), findsNothing);
    });

    testWidgets('lets a team member use another phone, after asking', (w) async {
      await begin(w, 'MANAGER');
      await tap(w, 'nav-team');
      expect(find.text('Maitrin, Redmi 9A'), findsOneWidget);
      await tap(w, 'member-32');
      await tap(w, 'release');
      expect(office.sent, isEmpty);
      await tap(w, 'yes');
      expect(office.sent.single.$1, '/api/smart/team/32/phone/release');
      expect(find.byKey(const Key('release')), findsNothing);
    });

    testWidgets('reads the problems and closes the one that can be closed here', (w) async {
      await begin(w, 'MANAGER', lang: Lang.mr);
      await tap(w, 'problems');
      expect(find.text('कचरापेटी खराब आहे. The lid is off'), findsOneWidget);
      expect(find.byKey(const Key('close-8')), findsNothing);
      await tap(w, 'close-9');
      expect(enabled(w, 'save'), isFalse);
      await write(w, 'note', 'New lid fitted');
      await tap(w, 'save');
      expect(office.sent.single.$1, '/api/smart/problems/9/close');
      expect(office.sent.single.$2, {'note': 'New lid fitted', 'version': 2});
      expect(find.byKey(const Key('close-9')), findsNothing);
    });
  });

  for (final lang in Lang.values) {
    Future<void> look(WidgetTester w, List<String> keys) async {
      for (final k in keys) {
        await tap(w, k);
        expect(w.takeException(), isNull, reason: k);
      }
    }

    const small = Size(320, 568);
    testWidgets('the school pages fit a small phone with the largest text: ${lang.label}', (w) async {
      await begin(w, 'PRINCIPAL', lang: lang, text: 2, size: small, set: (o) => o.deliveries = [FakeOffice.delivery(4), FakeOffice.delivery(3, status: 'DIFFERENCE', confirmed: 3000)]);
      await look(w, ['check', 'fewer', 'less', 'next', 'back', 'back', 'back', 'nav-receipts', 'delivery-3', 'back', 'nav-problem', 'pNotTaken', 'nav-waste', 'nav-me', 'nav-today', 'check', 'all-came', 'go-on']);
    });

    testWidgets('the hub pages fit a small phone with the largest text: ${lang.label}', (w) async {
      await begin(w, 'MANAGER', lang: lang, text: 2, size: small);
      await look(w, ['count-trip', 'back', 'nav-stock', 'nav-waste', 'request-1', 'choose', 'person-34', 'back', 'tab-given', 'tab-done', 'nav-team', 'member-32', 'release', 'no', 'back',
        'nav-today', 'problems', 'close-9']);
    });
  }

  group('attendance of the team', () {
    Future<void> team(WidgetTester w, {Lang lang = Lang.en, double text = 1, Size size = const Size(360, 740)}) => begin(w, 'MANAGER', lang: lang, text: text, size: size, set: (o) => o.attends = true);

    testWidgets('an older server without attendance shows no such page', (w) async {
      await begin(w, 'MANAGER');
      await tap(w, 'count-team');
      expect(find.byKey(const Key('attend')), findsNothing);
      expect(find.byKey(const Key('member-31')), findsOneWidget);
    });

    testWidgets('shows who came, and first whom to look at', (w) async {
      await team(w);
      await tap(w, 'nav-team');
      expect(find.text('3 of 4 came, Leave requests: 2'), findsOneWidget);
      await tap(w, 'attend');
      expect(find.text('3 of 4 came'), findsOneWidget);
      expect(find.text('1 not yet'), findsOneWidget);
      expect(find.text('09:41, 2.40 km from Test Hub'), findsOneWidget);
      double y(String name) => w.getTopLeft(find.text(name)).dy;
      expect(y('To look at') < y('Santosh Kamble') && y('Santosh Kamble') < y('Ganesh Patil') && y('Ganesh Patil') < y('Everyone') && y('Everyone') < y('Sunita Shinde'), isTrue);
    });

    testWidgets('says that a day is all right', (w) async {
      await team(w);
      await tap(w, 'count-team');
      await tap(w, 'person-33');
      expect(find.text('Marked far from the place of work.'), findsOneWidget);
      expect(enabled(w, 'save'), isFalse);
      await tap(w, 'fine');
      expect(office.sent.single.$1, '/api/smart/attendance/checked');
      expect(office.sent.single.$2, {'day': '2026-12-30', 'people': [33]});
      expect(find.text('Far'), findsNothing);
      expect(find.text("Today's attendance"), findsOneWidget);
    });

    testWidgets('changes a time, with a reason', (w) async {
      await team(w);
      await tap(w, 'count-team');
      await tap(w, 'person-33');
      await tap(w, 'out');
      await w.tap(find.text('OK'));
      await settle(w);
      expect(find.text('17:00'), findsOneWidget);
      expect(enabled(w, 'save'), isFalse);
      await write(w, 'reason', 'Forgot to press');
      await tap(w, 'save');
      expect(office.sent.single.$1, '/api/smart/attendance/people/33/2026-12-30');
      expect(office.sent.single.$2, {'in': '09:41', 'out': '17:00', 'reason': 'Forgot to press', 'version': 1});
      expect(find.text('09:41 - 17:00'), findsOneWidget);
    });

    testWidgets('enters someone as absent, only with a reason and after asking', (w) async {
      await team(w);
      await tap(w, 'count-team');
      await tap(w, 'person-34');
      expect(find.byKey(const Key('call')), findsOneWidget);
      await tap(w, 'absent');
      expect(find.text('Write the reason first.'), findsOneWidget);
      await write(w, 'reason', 'Did not come');
      await tap(w, 'absent');
      expect(office.sent, isEmpty);
      await tap(w, 'absent-yes');
      expect(office.sent.single.$2, {'in': null, 'out': null, 'reason': 'Did not come', 'version': 0});
      expect(find.text('1 absent'), findsOneWidget);
    });

    testWidgets('a change that came too late says so and stays on the page', (w) async {
      await team(w);
      await tap(w, 'count-team');
      await tap(w, 'person-34');
      await write(w, 'reason', 'Did not come');
      office.refuse = (409, {'message': 'Someone else changed this. Reload and try again.'});
      await tap(w, 'absent');
      await tap(w, 'absent-yes');
      expect(find.text('Someone else changed this. Look again and send once more.'), findsOneWidget);
      expect(find.byKey(const Key('save')), findsOneWidget);
    });

    testWidgets('goes to the day before and back to today', (w) async {
      await team(w);
      await tap(w, 'count-team');
      await tap(w, 'day-back');
      expect(find.text('Tuesday, 29-12-2026'), findsOneWidget);
      expect(find.text('1 of 1 came'), findsOneWidget);
      await tap(w, 'person-33');
      expect(find.text('The end of work is missing.'), findsOneWidget);
      await tap(w, 'back');
      await tap(w, 'day-on');
      expect(find.text('3 of 4 came'), findsOneWidget);
    });

    testWidgets('approves leave, and says no only with the reason', (w) async {
      await team(w);
      await tap(w, 'count-team');
      await tap(w, 'leaves');
      expect(find.text('04-01-2027 to 05-01-2027, 2 days, Personal'), findsWidgets);
      await tap(w, 'yes-1');
      expect(office.sent.last.$2, {'yes': true, 'note': null, 'version': 3});
      await tap(w, 'no-2');
      expect(enabled(w, 'why-no-send'), isFalse);
      await write(w, 'why-no', 'Too many are away');
      await tap(w, 'why-no-send');
      expect(office.sent.last.$2, {'yes': false, 'note': 'Too many are away', 'version': 3});
      expect(find.text('No request is waiting.'), findsOneWidget);
      expect(find.text('Approved'), findsNWidgets(2));
      expect(find.text('Not approved'), findsOneWidget);
    });

    for (final lang in Lang.values) {
      testWidgets('fits a small phone with large text, ${lang.name}', (w) async {
        await team(w, lang: lang, text: 1.6, size: const Size(320, 568));
        await tap(w, 'count-team');
        expect(w.takeException(), isNull);
        await tap(w, 'person-33');
        expect(w.takeException(), isNull);
        await tap(w, 'back');
        await tap(w, 'leaves');
        expect(w.takeException(), isNull);
      });
    }
  });
}

class _NoCamera implements Camera {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}
