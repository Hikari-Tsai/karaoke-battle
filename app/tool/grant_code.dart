// Makes gift codes (兌換碼) for item points; see lib/services/grant_code.dart
// and, for how to make and send them, docs/GIFT_CODES.md. The same can be
// done in the app, in 開發模式 (My bag › 配發兌換碼), on a computer with the key.
// Run from app/:
//
//   dart run tool/grant_code.dart keygen
//       Makes the signing key once and prints its public key, to put in
//       kGrantPublicKeyHex. The key file stays outside the repository:
//       ~/.config/karaoke-battle/grant_key.json (or $KB_GRANT_KEY), readable
//       by you only. Keep a copy somewhere safe: without it no new code can
//       be made, and a new key does not accept the old codes.
//
//   dart run tool/grant_code.dart make --points 100 [--player <ID>] [--days 30] [--note "…"]
//       Prints a code. With --player only that player (the ID shown under
//       「我的 ID」 in the app) can redeem it; without, anyone can, once each.
//       Every code made is written down in grants.csv beside the key file.
//
//   dart run tool/grant_code.dart show <code>
//       What a code holds and whether this key signed it.
import 'dart:io';

import 'package:karaoke_battle/services/grant_code.dart';
import 'package:karaoke_battle/services/grant_issuer.dart';

Never _fail(String m) {
  stderr.writeln(m);
  exit(1);
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) _fail('usage: grant_code.dart keygen | make --points N [--player ID] [--days D] [--note TEXT] | show CODE');
  final issuer = GrantIssuer();
  try {
    switch (args.first) {
      case 'keygen':
        await _keygen(issuer, args.contains('--force'));
      case 'make':
        await _make(issuer, args.sublist(1));
      case 'show':
        if (args.length < 2) _fail('show needs a code');
        await _show(issuer, args.sublist(1).join());
      default:
        _fail('unknown command ${args.first}');
    }
  } on GrantKeyException catch (e) {
    _fail('$e${issuer.hasKey ? '' : ': run keygen first'}');
  } on ArgumentError catch (e) {
    _fail('${e.message}');
  }
}

Future<void> _keygen(GrantIssuer issuer, bool force) async {
  if (issuer.hasKey && !force) _fail('${issuer.keyPath} already exists (--force replaces it, and the codes made with it stop working)');
  final pub = await issuer.keygen(force: force);
  stdout.writeln('key written to ${issuer.keyPath} (keep a copy somewhere safe)');
  stdout.writeln('public key, for kGrantPublicKeyHex in lib/services/grant_code.dart:');
  stdout.writeln(pub);
}

Future<void> _make(GrantIssuer issuer, List<String> a) async {
  String? opt(String name) {
    final i = a.indexOf(name);
    return i >= 0 && i + 1 < a.length ? a[i + 1] : null;
  }

  final points = int.tryParse(opt('--points') ?? '') ?? _fail('--points N is needed');
  final days = opt('--days') == null ? null : (int.tryParse(opt('--days')!) ?? _fail('--days must be a number'));
  if (!await issuer.matchesApp()) stderr.writeln('warning: this key is not the one in kGrantPublicKeyHex: the app will not accept the code');
  final (code, text) = await issuer.make(points: points, player: opt('--player'), days: days, note: opt('--note') ?? '');
  if (code.expires == kGrantLatestExpiry) stderr.writeln('note: --days goes past the last day a code can hold; it ends on 2106-02-07');
  stdout.writeln(text);
}

Future<void> _show(GrantIssuer issuer, String text) async {
  final (code, sig) = GrantCode.decode(text);
  final pub = issuer.hasKey ? await issuer.publicKeyHex() : kGrantPublicKeyHex;
  stdout.writeln('id       ${code.idHex}');
  stdout.writeln('points   ${code.amount}');
  stdout.writeln('player   ${code.player ?? 'anyone (once each)'}');
  stdout.writeln('expires  ${code.expires?.toIso8601String() ?? 'never'}');
  stdout.writeln('note     ${code.note}');
  stdout.writeln('signed   ${await code.verify(sig, publicKeyHex: pub) ? 'yes, by this key' : 'NO'}');
}
