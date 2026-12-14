// Making gift codes (兌換碼), for the developer: the command-line tool
// (tool/grant_code.dart) and the 開發模式 dialog both use this. The private
// key is read from a file outside the repository and the app,
// ~/.config/karaoke-battle/grant_key.json (or $KB_GRANT_KEY), so only a
// computer holding that file can make codes; every code made is written
// down in grants.csv beside it. See docs/GIFT_CODES.md.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'grant_code.dart';

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];

class GrantKeyException implements Exception {
  GrantKeyException(this.message);
  final String message;
  @override
  String toString() => message;
}

class GrantIssuer {
  GrantIssuer([String? keyPath]) : keyPath = keyPath ?? defaultKeyPath();

  /// $KB_GRANT_KEY, else ~/.config/karaoke-battle/grant_key.json.
  static String defaultKeyPath([Map<String, String>? env]) {
    final e = env ?? Platform.environment;
    final set = e['KB_GRANT_KEY'];
    if (set != null && set.isNotEmpty) return set;
    final home = e['HOME'] ?? e['USERPROFILE'] ?? '.';
    return p.join(home, '.config', 'karaoke-battle', 'grant_key.json');
  }

  final String keyPath;
  File get keyFile => File(keyPath);

  /// The record of the codes made.
  File get logFile => File(p.join(p.dirname(keyPath), 'grants.csv'));

  bool get hasKey => keyFile.existsSync();

  SimpleKeyPair? _pair;

  Future<SimpleKeyPair> _load() async {
    if (_pair != null) return _pair!;
    if (!hasKey) throw GrantKeyException('no key at $keyPath');
    final text = keyFile.readAsStringSync();
    final seed = RegExp(r'"seed"\s*:\s*"([0-9a-f]{64})"').firstMatch(text)?.group(1);
    if (seed == null) throw GrantKeyException('no seed in $keyPath');
    return _pair = await Ed25519().newKeyPairFromSeed(_unhex(seed));
  }

  /// The key's public half, hex.
  Future<String> publicKeyHex() async => _hex((await (await _load()).extractPublicKey()).bytes);

  /// Whether the key is the one the app checks codes with.
  Future<bool> matchesApp() async => await publicKeyHex() == kGrantPublicKeyHex;

  /// Makes a new key file; refuses to replace one unless [force].
  /// Returns the public key.
  Future<String> keygen({bool force = false}) async {
    if (hasKey && !force) throw GrantKeyException('$keyPath already exists');
    final kp = await Ed25519().newKeyPair();
    final seed = await kp.extractPrivateKeyBytes();
    final pub = _hex((await kp.extractPublicKey()).bytes);
    keyFile.parent.createSync(recursive: true);
    keyFile.writeAsStringSync('{\n  "seed": "${_hex(seed)}",\n  "public": "$pub"\n}\n');
    if (!Platform.isWindows) await Process.run('chmod', ['600', keyPath]);
    _pair = kp;
    return pub;
  }

  /// Puts a key in place where there is none (開發模式, on a computer that
  /// lacks it): [text] is the key file's content, or its 64-hex seed alone.
  /// Returns the public key. Never replaces a key already there.
  Future<String> importKey(String text) async {
    if (hasKey) throw GrantKeyException('$keyPath already exists');
    final t = text.trim();
    final seed = RegExp(r'"seed"\s*:\s*"([0-9a-fA-F]{64})"').firstMatch(t)?.group(1) ?? (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(t) ? t : null);
    if (seed == null) throw GrantKeyException('not a key: give the key file or its 64-character seed');
    final kp = await Ed25519().newKeyPairFromSeed(_unhex(seed.toLowerCase()));
    final pub = _hex((await kp.extractPublicKey()).bytes);
    // A file that also names its public half must agree with the seed.
    final named = RegExp(r'"public"\s*:\s*"([0-9a-fA-F]{64})"').firstMatch(t)?.group(1);
    if (named != null && named.toLowerCase() != pub) throw GrantKeyException('the seed and the public key in it do not match');
    keyFile.parent.createSync(recursive: true);
    keyFile.writeAsStringSync('{\n  "seed": "${seed.toLowerCase()}",\n  "public": "$pub"\n}\n');
    if (!Platform.isWindows) await Process.run('chmod', ['600', keyPath]);
    _pair = kp;
    return pub;
  }

  /// The end of a code valid [days] from [at]: never later than
  /// [kGrantLatestExpiry], the last day a code can hold (more days are
  /// set to that day rather than wrapping round to a day long gone).
  static DateTime expiryAfter(int days, DateTime at) {
    final latest = kGrantLatestExpiry;
    final room = latest.difference(at.toUtc()).inDays;
    return days > room ? latest : at.toUtc().add(Duration(days: days));
  }

  /// Signs a new code for [points] (for [player] only, or anyone once each;
  /// valid [days] from [now], or for good, ending no later than
  /// [kGrantLatestExpiry]; with a [note]) and writes it down in [logFile].
  /// Throws ArgumentError for bad points, a bad player ID or a long note.
  Future<(GrantCode, String)> make({required int points, String? player, int? days, String note = '', DateTime? now}) async {
    if (points <= 0 || points > 0xFFFFFFFF) throw ArgumentError('points must be 1 to 4294967295');
    if (days != null && days <= 0) throw ArgumentError('days must be above 0');
    final at = (now ?? DateTime.now()).toUtc();
    final rnd = Random.secure();
    final who = player?.trim();
    final code = GrantCode(
      kind: GrantKind.points,
      id: Uint8List.fromList(List.generate(8, (_) => rnd.nextInt(256))),
      amount: points,
      expires: days == null ? null : expiryAfter(days, at),
      player: who == null || who.isEmpty ? null : who.toLowerCase(),
      note: note.trim(),
    );
    final payload = code.payload(); // checks the player ID and the note
    final sig = await Ed25519().sign(payload, keyPair: await _load());
    final text = code.encode(sig.bytes);
    String csv(String s) => '"${s.replaceAll('"', '""')}"';
    if (!logFile.existsSync()) {
      logFile.parent.createSync(recursive: true);
      logFile.writeAsStringSync('made,id,points,player,expires,note\n');
    }
    logFile.writeAsStringSync(
      '${at.toIso8601String()},${code.idHex},$points,${code.player ?? 'anyone'},${code.expires?.toIso8601String() ?? 'never'},${csv(code.note)}\n',
      mode: FileMode.append,
    );
    return (code, text);
  }
}
