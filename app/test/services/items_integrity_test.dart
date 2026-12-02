// items.json is signed and kept twice (items.json and items.json.bak): an edit
// by hand puts the last saved copy back; with no sound copy the items start
// over. A file from before signing is trusted once, then signed.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/items.dart';
import 'package:karaoke_battle/services/signed_json.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  late ValueNotifier<int> earned;
  var signed = false;
  final now = DateTime(2026, 12, 2, 12);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('items_sig');
    earned = ValueNotifier(100);
    signed = false;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File file([String name = 'items.json']) => File(p.join(dir.path, name));
  Map<String, dynamic> read([String name = 'items.json']) => jsonDecode(file(name).readAsStringSync()) as Map<String, dynamic>;
  void write(Map<String, dynamic> j, [String name = 'items.json']) => file(name).writeAsStringSync(jsonEncode(j));

  Future<ItemService> open() async {
    final s = ItemService(dataRoot: dir.path, earnedPoints: () => earned.value, points: earned, clock: () => now, dailyBonus: 0, signedBefore: () => signed, markSigned: () async => signed = true);
    addTearDown(s.dispose);
    await s.start();
    return s;
  }

  /// A saved file with 40 bonus points and 3 wands.
  Future<void> saved() async {
    final s = await open();
    await s.addBonus(40);
    await s.setOwned(ItemKind.tuningWand, 3);
  }

  test('a save is signed and kept twice', () async {
    await saved();
    expect(signatureValid(read(), 'items'), isTrue);
    expect(file('items.json.bak').readAsStringSync(), file().readAsStringSync());
    expect(signed, isTrue, reason: 'this computer now expects a signature');
  });

  test('an edit by hand puts the last saved copy back, said once', () async {
    await saved();
    write(read()..['bonus'] = 99999);
    final s = await open();
    expect((s.bonus, s.ownedOf(ItemKind.tuningWand)), (40, 3));
    expect(s.takeIntegrity(), ItemsIntegrity.restored);
    expect(s.takeIntegrity(), isNull, reason: 'once');
    expect(read()['bonus'], 40, reason: 'the file is put right too');
    expect(signatureValid(read(), 'items'), isTrue);
  });

  test('a signature copied onto other content does not pass', () async {
    await saved();
    final j = read();
    write({...j, 'spent': -500});
    write({...read('items.json.bak'), 'spent': -500}, 'items.json.bak');
    final s = await open();
    expect(s.takeIntegrity(), ItemsIntegrity.reset);
    expect((s.bonus, s.spent, s.ownedOf(ItemKind.tuningWand)), (0, 0, ItemKind.tuningWand.daily), reason: 'the items start over (with today\'s top-up)');
    expect(s.balance, 100, reason: 'achievement points stay');
    expect(file('items.json.edited').existsSync(), isTrue, reason: 'the edited file is kept aside');
    expect(signatureValid(read(), 'items'), isTrue);
  });

  test('a file from before signing is trusted once, then signed', () async {
    write({
      'spent': 10,
      'bonus': 70,
      'refilled_day': '2026-12-02',
      'owned': {'tuningWand': 2},
    });
    final s = await open();
    expect((s.balance, s.ownedOf(ItemKind.tuningWand), s.integrity), (160, 2, null));
    expect(signatureValid(read(), 'items'), isTrue);
    expect(signed, isTrue);
  });

  test('once signing has begun, a file with its signature removed counts as edited', () async {
    await saved();
    write(
      read()
        ..remove(kSigField)
        ..['bonus'] = 5000,
    );
    final s = await open();
    expect((s.bonus, s.takeIntegrity()), (40, ItemsIntegrity.restored));
  });

  test('a save cut off between its two files loads the backup quietly', () async {
    await saved();
    file().deleteSync();
    final s = await open();
    expect((s.bonus, s.takeIntegrity()), (40, null));
  });

  test('an unreadable file gives way to the backup', () async {
    await saved();
    file().writeAsStringSync('{"spent": 0, "bon');
    final s = await open();
    expect((s.bonus, s.takeIntegrity()), (40, ItemsIntegrity.restored));
  });

  test('the signature does not depend on the order of the keys', () {
    final a = withSignature({
      'b': 1,
      'a': {'y': 2, 'x': 3},
    }, 'items');
    final b = {
      'a': {'x': 3, 'y': 2},
      'b': 1,
      kSigField: a[kSigField],
    };
    expect(signatureValid(b, 'items'), isTrue);
    expect(signatureValid({...b, 'b': 2}, 'items'), isFalse);
    expect(signatureValid({'b': 1}, 'items'), isNull, reason: 'no signature');
    expect(signatureValid(a, 'other'), isFalse, reason: 'one file\'s signature does not fit another');
  });
}
