// What every payment service's live donations share (觀眾應援): a donation,
// the alert URL the streamer pastes (the OBS browser source of 綠界 or 歐付寶
// 實況主收款) and its checks, and the listener each service implements.
// Plain Dart, so it can be tested and run without Flutter.
import 'dart:async';

/// The services 觀眾應援 can listen to, in the order shown.
const kCheerProviders = ['ecpay', 'opay', 'youtube'];

/// One donation: who, how much (NT$) and what they wrote; [id] when the
/// service numbers them (歐付寶 does), to tell a repeat from a new one.
class Donation {
  const Donation({required this.source, required this.name, required this.amount, required this.message, required this.receivedAt, this.id, this.original, this.test = false});
  final String source;
  final String name;

  /// NT$ (a Super Chat in another currency, converted).
  final int amount;
  final String message;
  final DateTime receivedAt;
  final String? id;

  /// What was paid as YouTube shows it ("US$1.99") when not in NT$.
  final String? original;

  /// The back office's test alert (綠界「查看效果」, 歐付寶「測試動畫效果」):
  /// nothing was paid. See [isBackOfficeTest].
  final bool test;

  Map<String, dynamic> toJson() => {
        'source': source,
        'name': name,
        'amount': amount,
        'msg': message,
        'at': receivedAt.toUtc().toIso8601String(),
        'id': ?id,
        'orig': ?original,
      };

  static Donation? fromJson(Object? j) {
    if (j is! Map) return null;
    final amount = j['amount'];
    if (amount is! num) return null;
    return Donation(
      source: '${j['source'] ?? 'ecpay'}',
      name: '${j['name'] ?? ''}',
      amount: amount.round(),
      message: '${j['msg'] ?? ''}',
      receivedAt: DateTime.tryParse('${j['at']}')?.toLocal() ?? DateTime.now(),
      id: j['id'] == null ? null : '${j['id']}',
      original: j['orig'] == null ? null : '${j['orig']}',
    );
  }
}

/// What 綠界 and 歐付寶 send for the back office's test alert (綠界「查看效果」,
/// 歐付寶「測試動畫效果」: POST /Broadcaster/AddTestDonation, no payment),
/// the same on both, seen on their stage environments.
const kBackOfficeTestName = 'XXX';
const kBackOfficeTestAmount = 100;
const kBackOfficeTestMessage = '這是一筆贊助測試～';

/// Whether a donation is the back office's test alert: its name, amount and
/// message all as the test sends them.
bool isBackOfficeTest(String name, int amount, String message) =>
    name.trim() == kBackOfficeTestName && amount == kBackOfficeTestAmount && message.trim() == kBackOfficeTestMessage;

/// "100", "123.0000", 100 → 100; null when it is not a number.
int? parseAmount(Object? v) => v is num ? v.round() : num.tryParse('$v'.trim())?.round();

/// A service's 實況主收款 alert URL (or its donate link: both services use
/// the same ID for the two), reduced to the service, host and 32-hex ID.
class AlertBox {
  const AlertBox(this.provider, this.host, this.id);

  /// 'ecpay', 'opay' or 'youtube' (then [id] is the live video's ID).
  final String provider;
  final String host; // e.g. https://payment.ecpay.com.tw, https://payment-stage.opay.tw
  final String id;

  bool get isYoutube => provider == 'youtube';
  bool get isStage => host.contains('-stage');
  String get alertUrl => isYoutube ? 'https://www.youtube.com/watch?v=$id' : '$host/Broadcaster/AlertBox/$id';
  String get donateUrl => isYoutube ? alertUrl : '$host/Broadcaster/Donate/$id';

  static final _patterns = {
    'ecpay': RegExp(r'^https?://(payment(?:-stage)?\.ecpay\.com\.tw)/Broadcaster/(?:AlertBox|Donate)/([0-9A-Fa-f]{32})/?(?:[?#].*)?$'),
    'opay': RegExp(r'^https?://(payment(?:-stage)?\.opay\.tw)/Broadcaster/(?:AlertBox|Donate)/([0-9A-Fa-f]{32})/?(?:[?#].*)?$'),
  };

  /// Accepts `.../Broadcaster/AlertBox/ID` or `.../Broadcaster/Donate/ID` on
  /// [provider]'s payment host (live or stage); any service when null.
  /// For YouTube: the live video's URL (watch, youtu.be, /live/, Studio,
  /// the chat pop-out) or its 11-character ID.
  static AlertBox? parse(String input, {String? provider}) {
    for (final e in _patterns.entries) {
      if (provider != null && e.key != provider) continue;
      final m = e.value.firstMatch(input.trim());
      if (m != null) return AlertBox(e.key, 'https://${m[1]}', m[2]!.toUpperCase());
    }
    if (provider == null || provider == 'youtube') {
      final id = youtubeVideoId(input);
      if (id != null) return AlertBox('youtube', 'https://www.youtube.com', id);
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is AlertBox && other.alertUrl == alertUrl;
  @override
  int get hashCode => alertUrl.hashCode;
}

/// The video ID in a YouTube URL (watch?v=, youtu.be/, /live/, /shorts/,
/// Studio's /video/ID/, live_chat?v=) or an ID typed alone.
String? youtubeVideoId(String input) {
  final s = input.trim();
  // Alone: 11 characters, not a plain word (an ID has digits, - or _, or
  // mixed case).
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(s) && RegExp(r'[0-9_-]|[A-Z].*[a-z]|[a-z].*[A-Z]').hasMatch(s)) return s;
  final u = Uri.tryParse(s.contains('://') ? s : 'https://$s');
  if (u == null) return null;
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|studio)\.'), '');
  String? ok(String? id) => id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ? id : null;
  if (host == 'youtu.be') return ok(u.pathSegments.firstOrNull);
  if (host != 'youtube.com' && host != 'youtube-nocookie.com') return null;
  final v = ok(u.queryParameters['v']);
  if (v != null) return v;
  final seg = u.pathSegments;
  for (final k in ['live', 'shorts', 'embed', 'video', 'v']) {
    final i = seg.indexOf(k);
    if (i >= 0 && i + 1 < seg.length) return ok(seg[i + 1]);
  }
  return null;
}

/// What is wrong with what was typed where an alert URL goes.
enum AlertInputProblem {
  /// Nothing typed.
  empty,

  /// Looks like a HashKey or HashIV (or another API key): never needed here.
  secretKey,

  /// Looks like a 特店編號 (MerchantID).
  merchantId,

  /// The 32-hex ID alone, without the address.
  bareId,

  /// A short donate link (p.ecpay.com.tw/…), which hides the ID.
  shortLink,

  /// Another page of the same service (the back office, a payment page…).
  otherPage,

  /// The other service's alert URL, in this one's field.
  otherProvider,

  /// Not this service's address at all.
  notProvider,
}

/// Null when [input] is [provider]'s alert URL (or donate link); otherwise
/// what it looks like instead.
AlertInputProblem? alertInputProblem(String input, String provider) {
  final s = input.trim();
  if (s.isEmpty) return AlertInputProblem.empty;
  if (AlertBox.parse(s, provider: provider) != null) return null;
  if (provider == 'youtube') {
    if (AlertBox.parse(s) != null) return AlertInputProblem.otherProvider;
    final lower = s.toLowerCase();
    // A Google API key, or a payment service's keys.
    if (RegExp(r'^AIza[0-9A-Za-z_-]{30,}$').hasMatch(s) || lower.contains('hashkey') || lower.contains('hashiv')) return AlertInputProblem.secretKey;
    final host = Uri.tryParse(lower.contains('://') ? lower : 'https://$lower')?.host ?? '';
    if (host.endsWith('youtube.com') || host == 'youtu.be') return AlertInputProblem.otherPage;
    if (host.endsWith('ecpay.com.tw') || host.endsWith('opay.tw')) return AlertInputProblem.otherProvider;
    return AlertInputProblem.notProvider;
  }
  if (AlertBox.parse(s) != null) return AlertInputProblem.otherProvider;
  final lower = s.toLowerCase();
  if (RegExp(r'^[0-9a-f]{32}$').hasMatch(lower)) return AlertInputProblem.bareId;
  if (lower.contains('hashkey') || lower.contains('hashiv') || lower.contains('hash key') || lower.contains('hash iv')) return AlertInputProblem.secretKey;
  if (RegExp(r'^\d{6,10}$').hasMatch(s)) return AlertInputProblem.merchantId;
  final isUrl = RegExp(r'^[a-z][a-z0-9+.-]*://').hasMatch(lower) || lower.startsWith('www.') || RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+/').hasMatch(lower);
  // A HashKey / HashIV is a short run of letters and digits (16 at ECPay).
  if (!isUrl && RegExp(r'^[A-Za-z0-9+/=_-]{8,64}$').hasMatch(s)) return AlertInputProblem.secretKey;
  if (!isUrl) return AlertInputProblem.notProvider;
  final host = Uri.tryParse(lower.contains('://') ? lower : 'https://$lower')?.host ?? '';
  final domain = provider == 'opay' ? 'opay.tw' : 'ecpay.com.tw';
  if (host == 'p.$domain' || host == 'p-stage.$domain') return AlertInputProblem.shortLink;
  if (host == domain || host.endsWith('.$domain')) return AlertInputProblem.otherPage;
  final other = provider == 'opay' ? 'ecpay.com.tw' : 'opay.tw';
  if (host == other || host.endsWith('.$other') || host.endsWith('youtube.com') || host == 'youtu.be') return AlertInputProblem.otherProvider;
  return AlertInputProblem.notProvider;
}

/// [waiting]: set up but not readable yet (a YouTube stream not started).
/// [unverified]: YouTube only, connected to a stream whose channel is not
/// yet proven to be the streamer's (its Super Chats wait).
enum AlertStatus { off, connecting, connected, waiting, unverified, error }

/// A live connection to one service's donations.
abstract class DonationSource {
  AlertBox get box;
  Stream<Donation> get donations;
  ValueNotifierLite<AlertStatus> get status;
  String? get lastError;
  void start();
  Future<void> dispose();
}

/// A minimal ValueNotifier that does not need Flutter.
class ValueNotifierLite<T> {
  ValueNotifierLite(this._value);
  T _value;
  final _listeners = <void Function()>[];
  T get value => _value;
  set value(T v) {
    if (v == _value) return;
    _value = v;
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  void addListener(void Function() l) => _listeners.add(l);
  void removeListener(void Function() l) => _listeners.remove(l);
}
