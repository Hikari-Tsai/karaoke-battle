// Gift codes (兌換碼): item points the developer gives, as text the player
// pastes in. A code is signed with the developer's Ed25519 key; the app
// holds only the public key, so it can tell a real code but cannot make one.
// Nothing is asked of a server: the code carries all it needs.
//
// The bytes, before the 64-byte signature over all of them:
//   version (1) = 1 · kind (1): 1 = points · id (8, random) ·
//   amount (4, big-endian) · expires (4, Unix seconds, 0 = never) ·
//   player (16: the UUID it is for, all zero = anyone, once each) ·
//   note length (1) · note (UTF-8, at most 120 bytes)
// written as "KB1-" and base64url without padding. The code is made by
// tool/grant_code.dart (keygen, make, show), which keeps the private key
// outside the repository. Pure Dart: the tool and the tests use it too.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// The developer's public key (Ed25519, hex), from `tool/grant_code.dart keygen`.
const kGrantPublicKeyHex = 'ca6a8109ac76e3e6e6cc579efc81f4be27c014c734f20a82ba44ebea4367f002';

const kGrantPrefix = 'KB1-';
const _version = 1;
const _sigLength = 64;
const _headLength = 1 + 1 + 8 + 4 + 4 + 16 + 1;

/// The longest note, in UTF-8 bytes.
const kGrantNoteMax = 120;

/// The longest note in characters, as the 開發模式 dialog holds it: 40
/// Chinese characters (3 bytes each) fill the 120 bytes.
const kGrantNoteChars = 40;

/// The latest end a code can carry: the last Unix second 4 bytes hold,
/// 2106-02-07 06:28:15 UTC.
final kGrantLatestExpiry = DateTime.fromMillisecondsSinceEpoch(0xFFFFFFFF * 1000, isUtc: true);

/// [note] cut to fit a code: at most [kGrantNoteChars] characters and
/// [kGrantNoteMax] bytes (a 4-byte emoji counts as one character, so 40 of
/// them would still be too long).
String fitGrantNote(String note) {
  var runes = note.runes.toList();
  if (runes.length > kGrantNoteChars) runes = runes.sublist(0, kGrantNoteChars);
  while (utf8.encode(String.fromCharCodes(runes)).length > kGrantNoteMax) {
    runes = runes.sublist(0, runes.length - 1);
  }
  return String.fromCharCodes(runes);
}

enum GrantKind {
  points(1);

  const GrantKind(this.code);
  final int code;
}

class GrantCodeFormatException implements Exception {
  GrantCodeFormatException(this.message);
  final String message;
  @override
  String toString() => 'GrantCodeFormatException: $message';
}

class GrantCode {
  GrantCode({required this.kind, required this.id, required this.amount, this.expires, this.player, this.note = ''});

  final GrantKind kind;

  /// 8 random bytes: a code is redeemed once per player.
  final Uint8List id;
  final int amount;

  /// The last moment it can be redeemed (null: never runs out).
  final DateTime? expires;

  /// The player (UUID) it is for; null: anyone, once each.
  final String? player;
  final String note;

  String get idHex => _hex(id);

  /// The bytes the signature covers.
  Uint8List payload() {
    final noteBytes = utf8.encode(note);
    if (noteBytes.length > kGrantNoteMax) throw ArgumentError('note longer than $kGrantNoteMax bytes');
    if (id.length != 8) throw ArgumentError('id must be 8 bytes');
    if (amount < 0 || amount > 0xFFFFFFFF) throw ArgumentError('amount out of range');
    final secs = expires == null ? 0 : expires!.millisecondsSinceEpoch ~/ 1000;
    // Past 4 bytes the end would wrap round to a day long gone.
    if (secs < 0 || secs > 0xFFFFFFFF || (expires != null && secs == 0)) throw ArgumentError('expires out of range');
    final b = BytesBuilder();
    b.addByte(_version);
    b.addByte(kind.code);
    b.add(id);
    final d = ByteData(8)
      ..setUint32(0, amount)
      ..setUint32(4, secs);
    b.add(d.buffer.asUint8List());
    b.add(player == null ? Uint8List(16) : _uuidBytes(player!));
    b.addByte(noteBytes.length);
    b.add(noteBytes);
    return b.toBytes();
  }

  /// The code as text, with [signature] over [payload].
  String encode(List<int> signature) => kGrantPrefix + base64Url.encode([...payload(), ...signature]).replaceAll('=', '');

  /// Reads a code from what was pasted (spaces and line breaks ignored).
  /// Returns the code and its signature; the signature is not checked here.
  static (GrantCode, Uint8List) decode(String text) {
    var s = text.replaceAll(RegExp(r'\s'), '');
    final at = s.indexOf(kGrantPrefix);
    if (at < 0) throw GrantCodeFormatException('no $kGrantPrefix');
    // Only the code's own characters: text pasted after it is left out.
    s = RegExp(r'^[A-Za-z0-9_-]*').firstMatch(s.substring(at + kGrantPrefix.length))!.group(0)!;
    final Uint8List bytes;
    try {
      bytes = base64Url.decode(base64Url.normalize(s));
    } on FormatException {
      throw GrantCodeFormatException('not base64url');
    }
    if (bytes.length < _headLength + _sigLength) throw GrantCodeFormatException('too short');
    if (bytes[0] != _version) throw GrantCodeFormatException('version ${bytes[0]}');
    final kind = GrantKind.values.where((k) => k.code == bytes[1]).firstOrNull ?? (throw GrantCodeFormatException('kind ${bytes[1]}'));
    final d = ByteData.sublistView(bytes);
    final amount = d.getUint32(10);
    final exp = d.getUint32(14);
    final who = bytes.sublist(18, 34);
    final noteLen = bytes[34];
    if (bytes.length != _headLength + noteLen + _sigLength) throw GrantCodeFormatException('length');
    final String note;
    try {
      note = utf8.decode(bytes.sublist(_headLength, _headLength + noteLen));
    } on FormatException {
      throw GrantCodeFormatException('note');
    }
    final code = GrantCode(
      kind: kind,
      id: Uint8List.fromList(bytes.sublist(2, 10)),
      amount: amount,
      expires: exp == 0 ? null : DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true),
      player: who.every((b) => b == 0) ? null : _uuidString(who),
      note: note,
    );
    return (code, Uint8List.fromList(bytes.sublist(bytes.length - _sigLength)));
  }

  /// Whether [signature] over this code is the developer's (or [publicKeyHex]'s).
  Future<bool> verify(List<int> signature, {String? publicKeyHex}) async {
    final keyHex = publicKeyHex ?? kGrantPublicKeyHex;
    if (keyHex.length != 64) return false;
    try {
      return await Ed25519().verify(
        payload(),
        signature: Signature(signature, publicKey: SimplePublicKey(_unhex(keyHex), type: KeyPairType.ed25519)),
      );
    } catch (_) {
      return false;
    }
  }
}

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

Uint8List _unhex(String s) => Uint8List.fromList([for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

Uint8List _uuidBytes(String uuid) {
  final h = uuid.replaceAll('-', '').toLowerCase();
  if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(h)) throw ArgumentError('not a UUID: $uuid');
  return _unhex(h);
}

String _uuidString(List<int> b) {
  final h = _hex(b);
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
