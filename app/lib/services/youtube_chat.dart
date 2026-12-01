// YouTube Super Chats and Super Stickers, live, from the stream's public chat
// (觀眾應援). No API key and no sign-in: the same endpoints as the chat on
// youtube.com (InnerTube). Unofficial, like the other services' alert pages:
// YouTube may change it, and its terms do not allow automated access, so it
// is read gently (as often as the chat itself asks).
//
//   GET  https://www.youtube.com/live_chat?is_popout=1&v=<ID>
//        → clientVersion and the chat's continuation ("all messages")
//   POST https://www.youtube.com/youtubei/v1/live_chat/get_live_chat
//        {context: {client: {clientName: WEB, clientVersion, hl, gl}}, continuation}
//        → actions (new messages), the next continuation and how long to wait
//
// Members-only, age-restricted or chat-off streams need a sign-in and cannot
// be read. A chat that cannot be read yet (the stream has not started) is
// waited for (AlertStatus.waiting, [onWaiting] once, tried again every
// 30 s); only when YouTube says the stream is over (the chat stops, or the
// watch page has its end time) is [onEnded] called.
// Amounts are converted to NT$ with FxRates (no fee taken off).
//
// Only the streamer's own streams count (a stream ID is public: anyone could
// paste a popular stream's). The watch page says whose channel the stream
// is; a channel counts once its owner has typed the app's code in the live
// chat (each message carries its author's channel ID, which only the owner
// shares with the stream) or put it in the stream's title. That channel is
// then kept, and its next streams count straight away. Super Chats that come
// before the check are kept and credited once it passes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'donation.dart';
import 'fx_rates.dart';

const _ua = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36';

/// What the chat pop-out page gives: the web client's version and where the
/// "all messages" chat starts.
class YoutubeChatPage {
  const YoutubeChatPage(this.clientVersion, this.continuation);
  final String clientVersion, continuation;

  /// Null when the page has no live chat (not live, over, members-only,
  /// chat off).
  static YoutubeChatPage? parse(String html) {
    final ver = RegExp(r'"clientVersion":"([^"]+)"').firstMatch(html);
    final m = RegExp(r'(?:window\["ytInitialData"\]|var ytInitialData)\s*=\s*(\{.*?\});\s*</script>', dotAll: true).firstMatch(html);
    if (ver == null || m == null) return null;
    Object? data;
    try {
      data = jsonDecode(m[1]!);
    } catch (_) {
      return null;
    }
    final renderer = _first(data, 'liveChatRenderer');
    if (renderer == null) return null;
    // "Live chat" (every message) rather than the default "Top chat".
    final subs = _first(renderer, 'subMenuItems');
    String? cont;
    if (subs is List && subs.length > 1) cont = _firstString(subs[1], 'continuation');
    cont ??= _firstString(renderer, 'continuation');
    return cont == null ? null : YoutubeChatPage(ver[1]!, cont);
  }
}

Object? _first(Object? o, String key) {
  if (o is Map) {
    if (o.containsKey(key)) return o[key];
    for (final v in o.values) {
      final r = _first(v, key);
      if (r != null) return r;
    }
  } else if (o is List) {
    for (final v in o) {
      final r = _first(v, key);
      if (r != null) return r;
    }
  }
  return null;
}

String? _firstString(Object? o, String key) {
  if (o is Map) {
    final v = o[key];
    if (v is String) return v;
    for (final x in o.values) {
      final r = _firstString(x, key);
      if (r != null) return r;
    }
  } else if (o is List) {
    for (final x in o) {
      final r = _firstString(x, key);
      if (r != null) return r;
    }
  }
  return null;
}

/// A Super Chat or Super Sticker as the chat shows it.
class YoutubePaid {
  const YoutubePaid({required this.id, required this.name, required this.amountText, required this.message, required this.timestampUsec, required this.sticker});
  final String id, name, amountText, message;
  final int timestampUsec;
  final bool sticker;
}

String _text(Object? t) {
  if (t is! Map) return '';
  if (t['simpleText'] is String) return t['simpleText'] as String;
  final runs = t['runs'];
  if (runs is! List) return '';
  return runs.map((r) => r is Map ? (r['text'] ?? (r['emoji'] is Map ? (((r['emoji'] as Map)['shortcuts'] as List?)?.firstOrNull ?? '') : '')) : '').join();
}

/// One get_live_chat response: the Super Chats and Super Stickers in it,
/// where to go on from and how long to wait; [ended] when the chat is over.
/// [texts] are the plain messages, with their authors' channel IDs (for the
/// channel check).
({List<YoutubePaid> paid, List<({String channelId, String text})> texts, String? next, int waitMs, bool ended}) readChatResponse(Map<String, dynamic> j) {
  final lc = (j['continuationContents'] as Map?)?['liveChatContinuation'];
  if (lc is! Map) return (paid: const [], texts: const [], next: null, waitMs: 0, ended: true);
  final paid = <YoutubePaid>[];
  final texts = <({String channelId, String text})>[];
  for (final a in (lc['actions'] as List? ?? const [])) {
    final item = (a is Map ? a['addChatItemAction'] : null)?['item'];
    if (item is! Map) continue;
    final t = item['liveChatTextMessageRenderer'];
    if (t is Map) texts.add((channelId: '${t['authorExternalChannelId'] ?? ''}', text: _text(t['message'])));
    for (final type in const ['liveChatPaidMessageRenderer', 'liveChatPaidStickerRenderer']) {
      final r = item[type];
      if (r is! Map) continue;
      paid.add(YoutubePaid(
        id: '${r['id']}',
        name: _text(r['authorName']).replaceFirst(RegExp(r'^@'), ''),
        amountText: _text(r['purchaseAmountText']),
        message: _text(r['message']),
        timestampUsec: int.tryParse('${r['timestampUsec']}') ?? 0,
        sticker: type == 'liveChatPaidStickerRenderer',
      ));
    }
  }
  final conts = lc['continuations'];
  final c = conts is List && conts.isNotEmpty && conts.first is Map ? conts.first as Map : const {};
  final nextData = (c['invalidationContinuationData'] ?? c['timedContinuationData'] ?? c['reloadContinuationData']) as Map?;
  final next = nextData?['continuation'] as String?;
  final wait = (int.tryParse('${nextData?['timeoutMs']}') ?? 3000).clamp(1000, 10000);
  return (paid: paid, texts: texts, next: next, waitMs: wait, ended: next == null);
}

/// Follows one live video's chat while started. Reports each Super Chat and
/// Super Sticker paid after it was set up, in NT$, once the stream's channel
/// is the streamer's ([trusted], or its owner gives [code]); stops and calls
/// [onEnded] when the stream is over.
class YoutubeChatClient implements DonationSource {
  YoutubeChatClient(
    this.box,
    this.fx, {
    DateTime Function()? clock,
    bool Function(String channelId)? trusted,
    String? code,
    Future<String> Function(String url)? get,
    Future<Map<String, dynamic>> Function(String url, Map<String, dynamic> body)? post,
  })  : _clock = clock ?? DateTime.now,
        _trusted = trusted ?? ((_) => true),
        code = code ?? newYoutubeCode(),
        _get = get ?? _httpGet,
        _post = post ?? _httpPost,
        // From when it was set up (pasted, or the app opened), so Super Chats
        // sent while waiting for the stream to go live count too.
        _sinceUsec = (clock ?? DateTime.now)().microsecondsSinceEpoch;
  @override
  final AlertBox box;
  final FxRates fx;
  final DateTime Function() _clock;
  final bool Function(String channelId) _trusted;
  final Future<String> Function(String url) _get;
  final Future<Map<String, dynamic>> Function(String url, Map<String, dynamic> body) _post;

  /// What the channel's owner types in the live chat (or puts in the
  /// stream's title) to show the stream is theirs.
  final String code;

  /// The stream's channel (from its watch page); null until read.
  String? get channelId => _channelId;
  String? get channelName => _channelName;
  String? _channelId, _channelName;

  /// The stream's channel is the streamer's: its Super Chats count.
  bool get verified => _verified;
  bool _verified = false;

  /// Super Chats waiting for the channel check.
  int get pendingCount => _pending.length;
  final _pending = <Donation>[];

  /// YouTube says the stream is over.
  void Function(String reason)? onEnded;

  /// The chat cannot be read yet (once per wait): not started, or
  /// members-only / chat off.
  void Function()? onWaiting;
  bool _waitingSaid = false;

  /// The owner gave the code: the channel to keep.
  void Function(String channelId, String channelName)? onVerified;

  /// The channel needs checking (once).
  void Function()? onNeedsCheck;
  bool _checkSaid = false;

  /// Something shown changed (the check, the Super Chats waiting).
  void Function()? onChanged;

  final _donations = StreamController<Donation>.broadcast();
  @override
  Stream<Donation> get donations => _donations.stream;
  @override
  final status = ValueNotifierLite<AlertStatus>(AlertStatus.off);
  @override
  String? lastError;

  bool _running = false;
  Timer? _timer;
  int _failures = 0;
  final _rnd = Random();
  YoutubeChatPage? _page;
  String? _cont;
  DateTime? _watchReadAt;

  /// Messages from before this (the chat sends a backlog first) are not new.
  final int _sinceUsec;

  /// When it started counting (for tests).
  int get sinceUsec => _sinceUsec;
  final _seen = <String>{};

  @override
  void start() {
    if (_running) return;
    _running = true;
    unawaited(_connect());
  }

  Future<void> stop() async {
    _running = false;
    _timer?.cancel();
    status.value = AlertStatus.off;
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _donations.close();
  }

  /// The settings changed (a channel kept, 開發模式's skip): the stream may
  /// count now.
  void recheck() {
    if (_verified || _channelId == null || !_trusted(_channelId!)) return;
    _pass(kept: false);
  }

  void _pass({required bool kept}) {
    _verified = true;
    if (kept) onVerified?.call(_channelId!, _channelName ?? '');
    if (status.value == AlertStatus.unverified) status.value = AlertStatus.connected;
    final waiting = [..._pending];
    _pending.clear();
    for (final d in waiting) {
      if (_running) _donations.add(d);
    }
    onChanged?.call();
  }

  /// Reads the watch page: whose stream it is, the code in its title, and
  /// whether it is over. False when it is over.
  Future<bool> _readWatch() async {
    _watchReadAt = _clock();
    final html = await _get('https://www.youtube.com/watch?v=${box.id}');
    if (youtubeStreamEnded(html)) {
      _end('ended');
      return false;
    }
    final info = youtubeWatchInfo(html);
    if (info != null && !_verified) {
      _channelId = info.channelId;
      _channelName = info.channelName;
      if (_trusted(info.channelId)) {
        _pass(kept: false);
      } else if (info.title.toUpperCase().contains(code)) {
        _pass(kept: true);
      } else {
        onChanged?.call();
      }
    }
    return true;
  }

  /// Connected or waiting, the status the check calls for.
  void _setLive(AlertStatus s) {
    final shown = s == AlertStatus.connected && !_verified ? AlertStatus.unverified : s;
    if (status.value != shown) status.value = shown;
    if (shown == AlertStatus.unverified && !_checkSaid) {
      _checkSaid = true;
      onNeedsCheck?.call();
    }
  }

  Future<void> _connect() async {
    if (!_running) return;
    status.value = AlertStatus.connecting;
    try {
      if (!_verified && !await _readWatch()) return;
      final page = YoutubeChatPage.parse(await _get('https://www.youtube.com/live_chat?is_popout=1&v=${box.id}'));
      if (page == null) {
        // Over (its end time is on the watch page), or not readable yet.
        if (_verified && !await _readWatch()) return;
        lastError = 'no live chat yet';
        status.value = AlertStatus.waiting;
        if (!_waitingSaid) {
          _waitingSaid = true;
          onWaiting?.call();
        }
        _timer?.cancel();
        _timer = Timer(const Duration(seconds: 30), _connect);
        return;
      }
      _waitingSaid = false;
      _page = page;
      _cont = page.continuation;
      _failures = 0;
      lastError = null;
      _setLive(AlertStatus.connected);
      await _poll();
    } catch (e) {
      lastError = '$e';
      _retry();
    }
  }

  Future<void> _poll() async {
    if (!_running) return;
    final page = _page!;
    try {
      // Not checked yet: the title is read again now and then (the code may
      // be put there).
      final readAt = _watchReadAt;
      if (!_verified && (readAt == null || _clock().difference(readAt) >= const Duration(seconds: 30)) && !await _readWatch()) return;
      final j = await _post('https://www.youtube.com/youtubei/v1/live_chat/get_live_chat?prettyPrint=false', {
        'context': {
          'client': {'clientName': 'WEB', 'clientVersion': page.clientVersion, 'hl': 'zh-TW', 'gl': 'TW'},
        },
        'continuation': _cont,
      });
      final r = readChatResponse(j);
      // The code from the stream's own channel (any time: it is new).
      if (!_verified && _channelId != null) {
        for (final t in r.texts) {
          if (t.channelId == _channelId && t.text.toUpperCase().contains(code)) {
            _pass(kept: true);
            break;
          }
        }
      }
      for (final p in r.paid) {
        if (p.timestampUsec < _sinceUsec || !_seen.add(p.id)) continue;
        final d = await toDonation(p, fx, now: _clock());
        if (d == null || !_running) continue;
        if (_verified) {
          _donations.add(d);
        } else {
          _pending.add(d);
          onChanged?.call();
        }
      }
      if (r.ended) {
        _end('ended');
        return;
      }
      _cont = r.next;
      _failures = 0;
      _setLive(AlertStatus.connected);
      _timer = Timer(Duration(milliseconds: r.waitMs), _poll);
    } catch (e) {
      lastError = '$e';
      _retry(poll: true);
    }
  }

  void _end(String reason) {
    _running = false;
    _timer?.cancel();
    status.value = AlertStatus.off;
    onEnded?.call(reason);
  }

  void _retry({bool poll = false}) {
    if (!_running) return;
    status.value = AlertStatus.error;
    _failures++;
    final seconds = _failures == 1 ? 3 : 10 + _rnd.nextInt(20);
    _timer?.cancel();
    _timer = Timer(Duration(seconds: seconds), poll && _page != null ? _poll : _connect);
  }

  static Future<String> _httpGet(String url) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.userAgentHeader, _ua);
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'zh-TW,zh;q=0.9');
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      return await res.transform(utf8.decoder).join();
    } finally {
      c.close();
    }
  }

  static Future<Map<String, dynamic>> _httpPost(String url, Map<String, dynamic> body) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.postUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.userAgentHeader, _ua);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      return jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
    } finally {
      c.close();
    }
  }
}

/// [p] as a donation in NT$ (rounded), keeping what was paid when in
/// another currency; null when the amount cannot be read. Without a rate
/// the amount is 0 (shown, no points) and the original says what it was.
Future<Donation?> toDonation(YoutubePaid p, FxRates fx, {DateTime? now}) async {
  final money = parseMoney(p.amountText);
  if (money == null) return null;
  final twd = await fx.toTwd(money.currency, money.amount);
  return Donation(
    source: 'youtube',
    name: p.name,
    amount: twd == null ? 0 : twd.round(),
    message: p.message,
    receivedAt: now ?? DateTime.now(),
    id: p.id,
    original: money.currency == 'TWD' ? null : p.amountText,
  );
}

/// Whether the watch page says the stream is over (it has an end time).
bool youtubeStreamEnded(String watchHtml) => RegExp(r'"endTimestamp"\s*:\s*"').hasMatch(watchHtml);

/// Whose stream a watch page is: its channel's ID and name, and its title
/// (where the code may be put instead of the chat). Null when unreadable.
({String channelId, String channelName, String title})? youtubeWatchInfo(String watchHtml) {
  final at = watchHtml.indexOf('"videoDetails":{');
  if (at < 0) return null;
  final start = at + '"videoDetails":'.length;
  // The object's end: braces outside strings.
  var depth = 0, inStr = false, esc = false, end = -1;
  for (var i = start; i < watchHtml.length; i++) {
    final c = watchHtml[i];
    if (inStr) {
      if (esc) {
        esc = false;
      } else if (c == r'\') {
        esc = true;
      } else if (c == '"') {
        inStr = false;
      }
    } else if (c == '"') {
      inStr = true;
    } else if (c == '{') {
      depth++;
    } else if (c == '}') {
      if (--depth == 0) {
        end = i + 1;
        break;
      }
    }
  }
  if (end < 0) return null;
  try {
    final d = jsonDecode(watchHtml.substring(start, end)) as Map;
    final id = '${d['channelId'] ?? ''}';
    if (!id.startsWith('UC')) return null;
    return (channelId: id, channelName: '${d['author'] ?? ''}', title: '${d['title'] ?? ''}');
  } catch (_) {
    return null;
  }
}

/// A new code for the channel check: KB- and 4 letters or digits, none
/// easily mistaken for another (no 0/O, 1/I/L).
String newYoutubeCode([Random? rnd]) {
  const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = rnd ?? Random.secure();
  return 'KB-${List.generate(4, (_) => chars[r.nextInt(chars.length)]).join()}';
}

/// Whether [box]'s live chat can be read now (for 測試連線).
Future<void> checkYoutubeChat(AlertBox box) async {
  final page = YoutubeChatPage.parse(await YoutubeChatClient._httpGet('https://www.youtube.com/live_chat?is_popout=1&v=${box.id}'));
  if (page == null) throw const FormatException('no live chat');
}
