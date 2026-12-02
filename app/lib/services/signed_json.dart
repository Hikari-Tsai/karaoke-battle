// A light guard on data files the app keeps in the data folder (items.json):
// each is saved with "sig", an HMAC-SHA256 of the rest of its content under a
// key built into the app, so an edit by hand shows as a mismatch on the next
// load. The key ships inside the app, so this stops casual edits, not someone
// who takes the app apart; nothing here is a secret worth more than that.
//
// The key is not in the source: it comes in at build time,
//   --dart-define=KB_ITEMS_KEY=... (CI: the KB_ITEMS_KEY repository secret;
//   locally: --dart-define-from-file=dart_defines.local.json, not in git).
// A build without it (tests, someone else's build) signs with a development
// key of its own, so its files do not pass in a release build, nor the
// other way round.
import 'dart:convert';

import 'package:crypto/crypto.dart';

const _buildKey = String.fromEnvironment('KB_ITEMS_KEY');
const _devKey = 'karaoke-battle-development-key';

/// Whether this build signs with the development key (no KB_ITEMS_KEY).
const bool signedWithDevKey = _buildKey == '';

const _key = signedWithDevKey ? _devKey : _buildKey;

/// The field the signature is kept in.
const kSigField = 'sig';

/// [data] in one fixed form: map keys sorted at every level, no spaces, so
/// the same content always gives the same bytes whatever order it was
/// written or read in.
String canonicalJson(Object? data) {
  Object? sorted(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => '$k').toList()..sort();
      return {for (final k in keys) k: sorted(v[k])};
    }
    if (v is List) return [for (final e in v) sorted(e)];
    return v;
  }

  return jsonEncode(sorted(data));
}

String _sign(Map<String, dynamic> data, String purpose) {
  final body = Map<String, dynamic>.of(data)..remove(kSigField);
  return Hmac(sha256, utf8.encode('$_key:$purpose')).convert(utf8.encode(canonicalJson(body))).toString();
}

/// [data] with its signature added (for the file named by [purpose]).
Map<String, dynamic> withSignature(Map<String, dynamic> data, String purpose) => {...data, kSigField: _sign(data, purpose)};

/// Whether [data] carries a signature that matches it: null when it has
/// none (a file from before signing).
bool? signatureValid(Map<String, dynamic> data, String purpose) {
  final sig = data[kSigField];
  if (sig == null) return null;
  return sig is String && sig == _sign(data, purpose);
}
