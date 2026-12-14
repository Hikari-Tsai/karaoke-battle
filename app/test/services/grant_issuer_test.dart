// Making gift codes: a key made or taken in signs codes the app's check
// accepts (with that key's public half), each code made is written down,
// and a key already there is never replaced from the app.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/grant_code.dart';
import 'package:karaoke_battle/services/grant_issuer.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('grant_issuer'));
  tearDown(() => dir.deleteSync(recursive: true));

  GrantIssuer issuer([String name = 'grant_key.json']) => GrantIssuer(p.join(dir.path, name));

  test('the key path: \$KB_GRANT_KEY, else under the home folder', () {
    expect(GrantIssuer.defaultKeyPath({'KB_GRANT_KEY': '/k/key.json', 'HOME': '/h'}), '/k/key.json');
    expect(GrantIssuer.defaultKeyPath({'HOME': '/h'}), p.join('/h', '.config', 'karaoke-battle', 'grant_key.json'));
  });

  test('a made key signs codes that check out, each written down', () async {
    final i = issuer();
    expect(i.hasKey, isFalse);
    await expectLater(i.make(points: 5), throwsA(isA<GrantKeyException>()), reason: 'no key yet');
    final pub = await i.keygen();
    if (!Platform.isWindows) expect((await Process.run('stat', ['-f', '%Lp', i.keyPath])).stdout.toString().trim(), '600');
    await expectLater(i.keygen(), throwsA(isA<GrantKeyException>()), reason: 'not replaced without force');
    final (code, text) = await i.make(points: 70, player: '3F2B8C1E-7A4D-4E2B-9C1A-5D6E7F8A9B0C', days: 3, note: ' 謝謝 ', now: DateTime.utc(2026, 12, 2));
    final (back, sig) = GrantCode.decode(text);
    expect((back.amount, back.player, back.note, back.expires), (70, '3f2b8c1e-7a4d-4e2b-9c1a-5d6e7f8a9b0c', '謝謝', DateTime.utc(2026, 12, 5)));
    expect(await back.verify(sig, publicKeyHex: pub), isTrue);
    expect(code.idHex, back.idHex);
    final log = i.logFile.readAsLinesSync();
    expect(log.first, 'made,id,points,player,expires,note');
    expect(log.last, contains(code.idHex));
    expect(await i.matchesApp(), isFalse, reason: 'not the developer\'s key');
  });

  test('bad input makes no code', () async {
    final i = issuer();
    await i.keygen();
    await expectLater(i.make(points: 0), throwsArgumentError);
    await expectLater(i.make(points: 5, days: 0), throwsArgumentError);
    await expectLater(i.make(points: 5, player: 'nope'), throwsArgumentError);
    await expectLater(i.make(points: 5, note: '字' * 41), throwsArgumentError, reason: 'over 120 bytes');
    expect(i.logFile.existsSync(), isFalse, reason: 'nothing written down');
  });

  test('every value stays in its bytes: the end at most 2106-02-07, notes at most 40 characters', () async {
    final i = issuer();
    await i.keygen();
    final now = DateTime.utc(2026, 12, 3);
    expect(kGrantLatestExpiry, DateTime.utc(2106, 2, 7, 6, 28, 15));
    // Days past the last day a code holds end on that day, not on one long gone.
    for (final days in [40000, 1 << 40]) {
      final (code, text) = await i.make(points: 5, days: days, now: now);
      expect(code.expires, kGrantLatestExpiry);
      expect(GrantCode.decode(text).$1.expires, kGrantLatestExpiry, reason: '$days days');
    }
    expect(GrantIssuer.expiryAfter(30, now), DateTime.utc(2027, 1, 2));
    expect(() => GrantCode(kind: GrantKind.points, id: Uint8List(8), amount: 1, expires: DateTime.utc(2200)).payload(), throwsArgumentError);
    await expectLater(i.make(points: 0x100000000), throwsArgumentError, reason: 'past 4 bytes of points');

    // Notes: 40 characters, and never past 120 bytes (emoji are 4 bytes).
    expect(fitGrantNote('字' * 50), '字' * 40);
    expect(fitGrantNote('a' * 50), 'a' * 40);
    expect(utf8.encode(fitGrantNote('🎤' * 40)).length, 120);
    expect(fitGrantNote('謝謝你'), '謝謝你');
  });

  test('a key is taken in from its file or its seed alone, never over another', () async {
    final source = issuer('source.json');
    final pub = await source.keygen();
    final content = source.keyFile.readAsStringSync();
    final seed = RegExp(r'"seed"\s*:\s*"([0-9a-f]{64})"').firstMatch(content)!.group(1)!;

    final fromFile = issuer('a/grant_key.json');
    expect(await fromFile.importKey(content), pub);
    expect(await fromFile.publicKeyHex(), pub);
    await expectLater(fromFile.importKey(content), throwsA(isA<GrantKeyException>()), reason: 'a key there is kept');

    final fromSeed = issuer('b/grant_key.json');
    expect(await fromSeed.importKey('  ${seed.toUpperCase()}\n'), pub);

    // A file whose public half does not match its seed, or no key at all.
    final other = issuer('other.json');
    final otherPub = await other.keygen();
    final mixed = content.replaceFirst(pub, otherPub);
    await expectLater(issuer('c/k.json').importKey(mixed), throwsA(isA<GrantKeyException>()));
    await expectLater(issuer('d/k.json').importKey('hello'), throwsA(isA<GrantKeyException>()));
    expect(File(p.join(dir.path, 'c', 'k.json')).existsSync(), isFalse);
  });
}
