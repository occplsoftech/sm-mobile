import 'package:flutter_test/flutter_test.dart';
import 'package:smart_maitrin/device/place.dart';
import 'package:smart_maitrin/i18n/texts.dart';

void main() {
  test('every text is there in all three languages, with the same places to fill in', () {
    final places = RegExp(r'\{\w\}'), devanagari = RegExp(r'[\u0900-\u097F]');
    for (final e in texts.entries) {
      expect(e.value, hasLength(3), reason: e.key);
      final want = places.allMatches(e.value.first).map((m) => m[0]).toSet();
      for (final t in e.value) {
        expect(t.trim(), isNotEmpty, reason: e.key);
        expect(places.allMatches(t).map((m) => m[0]).toSet(), want, reason: '${e.key}: $t');
      }
      expect(e.value.skip(1).every(devanagari.hasMatch), isTrue, reason: e.key);
      expect(devanagari.hasMatch(e.value.first), isFalse, reason: e.key);
    }
  });

  test('knows the reasons of the server and leaves others as they are', () {
    final t = Texts(Lang.hi);
    expect(t.answer('Stop not found'), texts['sNotYours']![2]);
    expect(t.answer('Something new'), 'Something new');
    expect(t.reason('School is closed'), 'स्कूल बंद है');
    expect(t('schoolsDone', 2, 5), '5 में से 2 स्कूल पूरे');
  });

  test('knows what the server says about a bin, in its old and new words', () {
    final t = Texts(Lang.mr);
    for (final bin in ['dustbin', 'sanitary bin']) {
      for (final (told, key) in [
        ('This $bin is already entered.', 'binEntered'), ("This label was cancelled. Use the $bin's new label.", 'cancelledLabel'),
        ('Gloves and mask are needed before the first $bin.', 'safeFirst'), ('This $bin is already marked as fitted.', 'sAlreadyFitted'),
      ]) {
        expect(t.answer(told), texts[key]![1], reason: told);
      }
      expect(t.reason('The $bin is broken'), isNot(contains('broken')));
      expect(t.problem('A $bin is broken. The lid is off'), '${texts['pBinBroken']![1]}. The lid is off');
    }
  });

  test('measures metres', () {
    expect(metres(19.07, 72.88, 19.07, 72.88), 0);
    expect(metres(19.07, 72.88, 19.071, 72.88), closeTo(111, 1));
  });
}
