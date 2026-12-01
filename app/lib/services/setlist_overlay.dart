// The OBS setlist as a web page: a small HTTP + WebSocket server on this
// computer (127.0.0.1 only) whose page OBS shows as a Browser Source. The
// page draws the same songs as setlist/today.txt (the 直播工具 list's range)
// with scores, ranks and 觀眾應援, animates songs as they come in and
// scores as they change, and updates by itself (WebSocket push).
//
//   http://127.0.0.1:<port>/setlist        the page (options in the query:
//                                           ?max=8 last songs, ?scores=0,
//                                           ?theme=glass|dark|light, ?order=new)
//   http://127.0.0.1:<port>/setlist.json   the data
//   ws://127.0.0.1:<port>/ws               a message each time it changes
//
// The port stays the same across launches (Settings' overlay port; 47815
// unless taken), so the URL added to OBS keeps working.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../state/i18n.dart';
import '../state/take_cheer.dart';
import 'app_log.dart';
import 'setlist_overlay_page.dart';
import 'settings.dart';
import 'sing_history.dart';
import 'song_library.dart';

const kSetlistDefaultPort = 47815;

class SetlistOverlayServer extends ChangeNotifier {
  SetlistOverlayServer({required this.library, required this.settings});
  final SongLibrary library;
  final AppSettings settings;

  HttpServer? _server;
  final _clients = <WebSocket>{};
  String? _last;
  Timer? _debounce;

  int get port => _server?.port ?? 0;
  bool get running => _server != null;
  int get clientCount => _clients.length;

  /// The page for OBS (a Browser Source).
  String get url => 'http://127.0.0.1:$port/setlist';

  /// The port used last time, when another program had it this time and the
  /// page moved to another one: the URL in OBS needs the new port.
  int? get movedFrom => _movedFrom;
  int? _movedFrom;

  Future<void> start() async {
    if (_server != null) return;
    final saved = settings.overlayPort;
    final first = saved > 0 ? saved : kSetlistDefaultPort;
    // The same port as last time when free; else the next ones.
    for (var p = first; p < first + 20 && _server == null; p++) {
      _server = await _bind(p);
    }
    final server = _server;
    library.addListener(_changed);
    library.takesChanged.addListener(_changed);
    settings.addListener(_changed);
    if (server == null) {
      AppLog.warn('setlist overlay: no free port from $first');
      _notify();
      return;
    }
    if (saved > 0 && server.port != saved) _movedFrom = saved;
    if (server.port != saved) await settings.setOverlayPort(server.port);
    _serve(server);
  }

  /// Moves the page to [port] (the user's pick). Null when done; else why
  /// not: 'invalid' (not 1024–65535) or 'inUse' (another program has it).
  /// The page keeps its old port when the new one can't be had.
  Future<String?> usePort(int port) async {
    if (port < 1024 || port > 65535) return 'invalid';
    if (port == _server?.port) {
      _movedFrom = null;
      _notify();
      return null;
    }
    final server = await _bind(port);
    if (server == null) return 'inUse';
    for (final c in _clients.toList()) {
      c.close();
    }
    _clients.clear();
    await _server?.close(force: true);
    _server = server;
    _movedFrom = null;
    await settings.setOverlayPort(port);
    _serve(server);
    return null;
  }

  static Future<HttpServer?> _bind(int port) async {
    try {
      return await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } catch (_) {
      return null;
    }
  }

  void _serve(HttpServer server) {
    server.listen(_handle, onError: (Object e) => AppLog.warn('setlist overlay: $e'));
    AppLog.info('setlist overlay on $url');
    _notify();
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    library.removeListener(_changed);
    library.takesChanged.removeListener(_changed);
    settings.removeListener(_changed);
    _debounce?.cancel();
    for (final c in _clients) {
      c.close();
    }
    _server?.close(force: true);
    super.dispose();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _push);
  }

  Future<void> _push() async {
    if (_clients.isEmpty) return;
    final s = jsonEncode(await data());
    if (s == _last) return;
    _last = s;
    for (final c in _clients.toList()) {
      try {
        c.add(s);
      } catch (_) {
        _clients.remove(c);
      }
    }
  }

  /// What the page shows: the 直播工具 list's range, oldest first, with each
  /// take's score, rank and 觀眾應援 points, and the labels in the app's
  /// language.
  Future<Map<String, dynamic>> data() async {
    final since = settings.historyClearedAt;
    final all = await loadSingHistory(library, clearedAt: since, hidden: settings.historyHidden);
    final songs = [...all]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final multiDay = {for (final e in songs) dayOf(e.startedAt)}.length > 1;
    String two(int n) => n.toString().padLeft(2, '0');
    return {
      'title': tr('setlist.overlay.title'),
      'range': since != null ? tr('history.since', {'date': formatStart(since)}) : tr('history.startAll'),
      'scores': settings.setlistScores,
      'labels': {'songs': tr('setlist.overlay.songs'), 'empty': tr('setlist.overlay.empty'), 'cheer': tr('setlist.overlay.cheer')},
      'songs': [
        for (final (i, e) in songs.indexed)
          {
            'n': i + 1,
            'key': e.key,
            'time': () {
              final t = e.startedAt.toLocal();
              final d = dayOf(e.startedAt);
              return '${multiDay ? '${two(d.month)}/${two(d.day)} ' : ''}${two(t.hour)}:${two(t.minute)}';
            }(),
            'title': e.song.title,
            'artist': e.song.artist,
            'score': e.take.total,
            'rank': e.take.rank,
            'cheer': (await TakeCheer.load(e.take.dir)).points,
          },
      ],
    };
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path;
    try {
      if (path == '/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
        final ws = await WebSocketTransformer.upgrade(req);
        _clients.add(ws);
        _notify();
        ws.add(jsonEncode(await data()));
        ws.listen((_) {}, onDone: () {
          _clients.remove(ws);
          _notify();
        }, onError: (_) => _clients.remove(ws));
        return;
      }
      final res = req.response;
      res.headers.set('Cache-Control', 'no-store');
      if (path == '/setlist.json') {
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode(await data()));
      } else if (path == '/setlist' || path == '/') {
        res.headers.contentType = ContentType.html;
        res.write(kSetlistOverlayPage);
      } else {
        res.statusCode = HttpStatus.notFound;
      }
      await res.close();
    } catch (e) {
      AppLog.warn('setlist overlay: $e');
    }
  }
}
