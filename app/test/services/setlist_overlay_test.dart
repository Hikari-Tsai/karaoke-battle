import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/scoring/models.dart';
import 'package:karaoke_battle/services/app_paths.dart';
import 'package:karaoke_battle/services/setlist_overlay.dart';
import 'package:karaoke_battle/services/settings.dart';
import 'package:karaoke_battle/services/song_library.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;
  late SongLibrary library;
  late AppSettings settings;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('setlist_overlay');
    library = SongLibrary(AppPaths.forTest(tmp.path));
    SharedPreferences.setMockInitialValues({});
    settings = await AppSettings.load();
  });
  tearDown(() => tmp.delete(recursive: true));

  Directory take(Song song, String at, double total, {double? cheer}) {
    final d = Directory(p.join(library.files(song).takesDir, at.replaceAll(':', '_')))..createSync(recursive: true);
    File(p.join(d.path, 'score.json')).writeAsStringSync(jsonEncode({'total': total, 'rank': rankForTotal(total), 'scale': scoreScaleVersion}));
    if (cheer != null) {
      File(p.join(d.path, 'cheer.json')).writeAsStringSync(jsonEncode({
        'donations': [
          {'source': 'ecpay', 'name': 'x', 'amount': 300, 'msg': '', 'at': '2026-11-28T00:00:00Z', 'points': cheer},
        ],
      }));
    }
    return d;
  }

  Future<String> get(String url) async {
    final c = HttpClient();
    try {
      final res = await (await c.getUrl(Uri.parse(url))).close();
      return await res.transform(utf8.decoder).join();
    } finally {
      c.close();
    }
  }

  test('serves the page and the setlist, keeps its port, and pushes changes', () async {
    final a = await library.create(title: 'Song A', sourceType: SourceType.file);
    final b = await library.create(title: 'Song B', sourceType: SourceType.file);
    take(a, '2026-11-28T20:00:00', 88.2);
    take(b, '2026-11-28T20:10:00', 97.5, cheer: 2);
    final server = SetlistOverlayServer(library: library, settings: settings);
    addTearDown(server.dispose);
    await server.start();
    expect(server.running, isTrue);
    expect(settings.overlayPort, server.port, reason: 'the same URL next time');
    expect(server.url, 'http://127.0.0.1:${server.port}/setlist');

    expect(await get(server.url), contains('Karaoke Battle setlist'));
    final j = jsonDecode(await get('http://127.0.0.1:${server.port}/setlist.json')) as Map;
    expect([for (final s in j['songs'] as List) '${s['n']} ${s['title']} ${s['score']} ${s['rank']} ${s['cheer']}'], ['1 Song A 88.2 A 0.0', '2 Song B 97.5 SS 2.0']);

    // A page connected over the WebSocket hears of a new take.
    final ws = await WebSocket.connect('ws://127.0.0.1:${server.port}/ws');
    addTearDown(ws.close);
    final msgs = StreamController<Map>();
    ws.listen((m) => msgs.add(jsonDecode('$m') as Map));
    final it = StreamIterator(msgs.stream);
    expect(await it.moveNext(), isTrue);
    expect((it.current['songs'] as List).length, 2, reason: 'the current list first');
    take(a, '2026-11-28T20:20:00', 99);
    library.markTakesChanged(library.files(a));
    expect(await it.moveNext().timeout(const Duration(seconds: 5)), isTrue);
    expect((it.current['songs'] as List).length, 3);
  });

  test('a taken port: moves on and says so; the user can pick another', () async {
    final squatter = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => squatter.close(force: true));
    await settings.setOverlayPort(squatter.port);
    final server = SetlistOverlayServer(library: library, settings: settings);
    addTearDown(server.dispose);
    await server.start();
    expect(server.running, isTrue);
    expect(server.port, isNot(squatter.port));
    expect(server.movedFrom, squatter.port);
    expect(settings.overlayPort, server.port);

    expect(await server.usePort(80), 'invalid');
    expect(await server.usePort(squatter.port), 'inUse');
    expect(server.movedFrom, squatter.port, reason: 'still where it was');

    final free = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final want = free.port;
    await free.close(force: true);
    final old = server.port;
    expect(await server.usePort(want), isNull);
    expect((server.port, server.movedFrom, settings.overlayPort), (want, null, want));
    expect(await get(server.url), contains('Karaoke Battle setlist'));
    await expectLater(get('http://127.0.0.1:$old/setlist'), throwsA(isA<SocketException>()), reason: 'the old port is let go');
  });
}
