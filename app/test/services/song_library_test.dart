import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/app_paths.dart';
import 'package:karaoke_battle/services/song_library.dart';

void main() {
  test('takesChanged fires for every scored take, also of the same song', () {
    final lib = SongLibrary(AppPaths.forTest('/tmp/ke-unused'));
    final seen = <String>[];
    lib.takesChanged.addListener(() => seen.add(lib.takesChanged.value!.songId));

    lib.markTakesChanged(SongFiles('/data/songs/abc'));
    lib.markTakesChanged(SongFiles('/data/songs/abc')); // sing again: same song
    lib.markTakesChanged(SongFiles('/data/songs/xyz'));

    expect(seen, ['abc', 'abc', 'xyz']);
  });

  test('a renamed song keeps its new title and artist after a restart', () async {
    final tmp = await Directory.systemTemp.createTemp('rename');
    addTearDown(() => tmp.delete(recursive: true));
    final lib = SongLibrary(AppPaths.forTest(tmp.path));
    await lib.reload();
    final song = await lib.create(title: 'Track 01', sourceType: SourceType.file);
    await lib.rename(song, title: '  小幸運  ', artist: ' 田馥甄 ');
    expect((song.title, song.artist), ('小幸運', '田馥甄'));
    // An empty title keeps the old one; the artist may be cleared.
    await lib.rename(song, title: '   ', artist: '');
    expect((song.title, song.artist), ('小幸運', ''));
    final again = SongLibrary(AppPaths.forTest(tmp.path));
    await again.reload();
    expect(again.songs.single.title, '小幸運');
  });
}
