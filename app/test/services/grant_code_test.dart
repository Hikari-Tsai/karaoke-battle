// Gift codes: what a code carries survives the trip through text, only the
// key's signature passes, and redeeming adds the points once, for the right
// player, before the code runs out.
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/grant_code.dart';
import 'package:karaoke_battle/services/items.dart';
import 'package:karaoke_battle/services/signed_json.dart';

import 'dart:convert';

import 'package:path/path.dart' as p;

const _me = '3f2b8c1e-7a4d-4e2b-9c1a-5d6e7f8a9b0c';
const _other = '11111111-2222-4333-8444-555555555555';

late SimpleKeyPair _key;
late String _pubHex;

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

var _next = 0;

Future<String> _make({int points = 100, String? player, DateTime? expires, String note = '', SimpleKeyPair? key}) async {
  final code = GrantCode(kind: GrantKind.points, id: Uint8List.fromList(List.generate(8, (i) => (++_next * 31 + i) % 256)), amount: points, player: player, expires: expires, note: note);
  final sig = await Ed25519().sign(code.payload(), keyPair: key ?? _key);
  return code.encode(sig.bytes);
}

void main() {
  setUpAll(() async {
    _key = await Ed25519().newKeyPair();
    _pubHex = _hex((await _key.extractPublicKey()).bytes);
  });

  group('the code', () {
    test('carries its points, player, end and note through the text', () async {
      final ends = DateTime.utc(2027, 1, 31, 12);
      final text = await _make(points: 250, player: _me.toUpperCase(), expires: ends, note: '謝謝幫忙測試！');
      expect(text, startsWith('KB1-'));
      final (c, sig) = GrantCode.decode(text);
      expect((c.amount, c.player, c.expires, c.note, c.kind), (250, _me, ends, '謝謝幫忙測試！', GrantKind.points));
      expect(await c.verify(sig, publicKeyHex: _pubHex), isTrue);
    });

    test('is read from a pasted message: spaces, line breaks and words around it', () async {
      final text = await _make();
      final messy = '給你的兌換碼：\n  ${text.substring(0, 40)}\n${text.substring(40, 90)} ${text.substring(90)}  \n謝謝';
      final (c, sig) = GrantCode.decode(messy);
      expect(await c.verify(sig, publicKeyHex: _pubHex), isTrue);
    });

    test('only the key\'s own signature passes', () async {
      final text = await _make(points: 10);
      final (c, sig) = GrantCode.decode(text);
      // Another key, or one changed point, does not.
      final other = await Ed25519().newKeyPair();
      expect(await c.verify(sig, publicKeyHex: _hex((await other.extractPublicKey()).bytes)), isFalse);
      final more = GrantCode(kind: c.kind, id: c.id, amount: 10000, note: c.note);
      expect(await more.verify(sig, publicKeyHex: _pubHex), isFalse);
      // Without the developer's key nothing passes.
      expect(await c.verify(sig, publicKeyHex: ''), isFalse);
    });

    test('anything else is not a code', () async {
      final text = await _make();
      for (final bad in ['', 'hello', 'KB1-', 'KB1-!!!!', text.substring(0, text.length - 10), '${text}AAAA']) {
        expect(() => GrantCode.decode(bad), throwsA(isA<GrantCodeFormatException>()), reason: bad);
      }
    });

    test('the developer\'s public key is set', () {
      expect(kGrantPublicKeyHex, matches(RegExp(r'^[0-9a-f]{64}$')));
    });
  });

  group('redeeming', () {
    late Directory dir;
    late ValueNotifier<int> earned;
    var now = DateTime(2026, 12, 2, 12);
    setUp(() {
      dir = Directory.systemTemp.createTempSync('grants');
      earned = ValueNotifier(100);
      now = DateTime(2026, 12, 2, 12);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    Future<ItemService> open({String? player = _me}) async {
      final s = ItemService(dataRoot: dir.path, earnedPoints: () => earned.value, points: earned, clock: () => now, dailyBonus: 0, playerId: () => player, grantPublicKeyHex: _pubHex);
      addTearDown(s.dispose);
      await s.start();
      s.takeMissed();
      return s;
    }

    test('adds the points once, with a celebration, and keeps them', () async {
      final s = await open();
      final text = await _make(points: 300, note: '活動獎勵');
      expect((await s.checkGrant(text)).ok, isTrue);
      expect(s.balance, 100, reason: 'checking changes nothing');
      final c = await s.redeemGrant(text);
      expect(c.ok, isTrue);
      expect((s.balance, s.granted, s.grants.single.points, s.grants.single.note), (400, 300, 300, '活動獎勵'));
      final g = s.takeMissed().single;
      expect((g.gift, g.points, g.note), (true, 300, '活動獎勵'));
      expect((await s.redeemGrant(text)).problem, GrantProblem.used);
      expect(s.balance, 400, reason: 'not twice');
      // Kept in the signed items.json.
      final j = jsonDecode(File(p.join(dir.path, 'items.json')).readAsStringSync()) as Map<String, dynamic>;
      expect((j['granted'], signatureValid(j, 'items')), (300, true));
      final again = await open();
      expect((again.balance, (await again.checkGrant(text)).problem), (400, GrantProblem.used));
    });

    test('a code made for another player, run out, or not ours is turned down', () async {
      final s = await open();
      expect((await s.checkGrant(await _make(player: _other))).problem, GrantProblem.notYours);
      expect((await s.checkGrant(await _make(player: _me))).ok, isTrue, reason: 'made for this player');
      expect((await s.checkGrant(await _make(expires: DateTime(2026, 12, 1)))).problem, GrantProblem.expired);
      expect((await s.checkGrant(await _make(expires: DateTime(2026, 12, 3)))).ok, isTrue);
      expect((await s.checkGrant(await _make(key: await Ed25519().newKeyPair()))).problem, GrantProblem.forged);
      expect((await s.checkGrant('KB1-nope')).problem, GrantProblem.malformed);
      expect((await s.redeemGrant(await _make(player: _other))).ok, isFalse);
      expect(s.balance, 100, reason: 'nothing redeemed');
    });

    test('without the player\'s ID a code for one player is turned down', () async {
      final s = await open(player: null);
      expect((await s.checkGrant(await _make(player: _me))).problem, GrantProblem.notYours);
      expect((await s.checkGrant(await _make())).ok, isTrue, reason: 'a code for anyone still works');
    });

    test('gift points stay through the dev reset and count in the dev balance', () async {
      final s = await open();
      await s.redeemGrant(await _make(points: 50));
      await s.resetTrades();
      expect(s.balance, 150);
      await s.setBalance(20);
      expect(s.balance, 20);
    });
  });
}
