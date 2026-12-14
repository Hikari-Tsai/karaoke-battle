import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:karaoke_battle/services/app_paths.dart';
import 'package:karaoke_battle/services/replay_mix.dart';
import 'package:karaoke_battle/services/sidecars.dart';

import '../ui/video_export_test.dart' show writeSine;

void main() {
  test('the replay balance keeps both at 0, fades one side out at the ends', () {
    expect(replayStemGains(0), (1.0, 1.0));
    final (m1, v1) = replayStemGains(1);
    expect(m1, closeTo(0, 1e-9));
    expect(v1, 1.0);
    final (m2, v2) = replayStemGains(-1);
    expect((m2, v2.abs() < 1e-9), (1.0, true));
    // Half way is -3 dB (equal power).
    final (half, _) = replayStemGains(0.5);
    expect(half, closeTo(math.sqrt1_2, 1e-9));
    expect(replayStemGains(5), replayStemGains(1), reason: 'clamped');
  });

  group('replay cache', () {
    late Directory tmp;
    late Sidecars sidecars;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('replay_mix');
      sidecars = Sidecars(AppPaths.forTest(tmp.path), SidecarCatalog({}));
    });
    tearDown(() => tmp.delete(recursive: true));

    test('a duet battle lays the opponent\'s voice on the accompaniment, made once', () async {
      if (await sidecars.resolve(SidecarKind.ffmpeg) == null) return markTestSkipped('ffmpeg not installed');
      final voice = '${tmp.path}/take.wav', inst = '${tmp.path}/inst.wav';
      writeSine(voice, 330, 1);
      writeSine(inst, 220, 2);
      Future<String?> mix({double offset = 0.5, double shift = 0}) =>
          ensureBattleVoiceMix(sidecars, takeDir: tmp.path, voiceWav: voice, backingWav: inst, offsetSeconds: offset, pitchShift: shift);
      final out = await mix();
      expect(out, isNotNull);
      // As long as the accompaniment, stereo 16-bit at 44.1 kHz.
      expect(File(out!).lengthSync(), closeTo(44 + 2 * 44100 * 2 * 2, 4096));
      final made = File(out).lastModifiedSync();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await mix();
      expect(File(out).lastModifiedSync(), made, reason: 'reused');
      await mix(shift: 2);
      expect(File(out).lastModifiedSync(), isNot(made), reason: 'another key is mixed again');
      expect(await ensureBattleVoiceMix(sidecars, takeDir: tmp.path, voiceWav: '${tmp.path}/none.wav', backingWav: inst, offsetSeconds: 0), isNull);
    });

    test('the opponent\'s voice goes through the reverb first, one file per amount', () async {
      if (await sidecars.resolve(SidecarKind.ffmpeg) == null) return markTestSkipped('ffmpeg not installed');
      final voice = '${tmp.path}/take.wav', inst = '${tmp.path}/inst.wav';
      writeSine(voice, 330, 1);
      writeSine(inst, 220, 2);
      final rendered = <double>[];
      Future<String?> mix(double reverb, {bool fails = false}) => ensureBattleVoiceMix(
        sidecars,
        takeDir: tmp.path,
        voiceWav: voice,
        backingWav: inst,
        offsetSeconds: 0,
        reverbMix: reverb,
        renderReverb: (input, output, m) async {
          rendered.add(m);
          if (fails) throw Exception('no reverb');
          await File(input).copy(output);
        },
      );
      final dry = await mix(0);
      expect(p.basename(dry!), 'battle_voice_mix.wav');
      expect(rendered, isEmpty);
      final wet = await mix(0.25);
      expect(p.basename(wet!), 'battle_voice_mix_rv25.wav');
      expect(rendered, [0.25]);
      expect(File(dry).existsSync(), isFalse, reason: 'the other amount\'s mix is removed');
      expect(Directory(tmp.path).listSync().where((f) => f.path.contains('reverb')), isEmpty, reason: 'no reverb leftovers');
      // A reverb that cannot be rendered leaves the voice dry, still mixed.
      expect(await mix(0.5, fails: true), isNotNull);
    });

    test('a battle replay hears the opponent only where they sing', () async {
      if (await sidecars.resolve(SidecarKind.ffmpeg) == null) return markTestSkipped('ffmpeg not installed');
      final voice = '${tmp.path}/their.wav', back = '${tmp.path}/back.wav';
      writeSine(voice, 330, 3);
      writeSine(back, 220, 3);
      Future<String?> mix(List<(double, double)> keep) =>
          ensureBattleReplayBacking(sidecars, takeDir: tmp.path, backingStem: back, voiceWav: voice, offsetSeconds: 0, shift: 0, keep: keep);
      final out = await mix(const [(1.0, 2.0)]);
      expect(out, isNotNull);
      final made = File(out!).lastModifiedSync();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await mix(const [(1.0, 2.0)]);
      expect(File(out).lastModifiedSync(), made, reason: 'reused');
      await mix(const [(0.0, 1.0)]);
      expect(File(out).lastModifiedSync(), isNot(made), reason: 'other parts: mixed again');
      final mp3 = await opponentVoiceMp3(sidecars, voiceWav: voice, offsetSeconds: 0.5, keep: const [(1.0, 2.0)], tmpPath: '${tmp.path}/o.mp3');
      expect(mp3, isNotNull);
      expect(mp3!.length, greaterThan(10000));
    });

    test('the original in the take\'s key is made once, again for another key, and cleared with the cache', () async {
      if (await sidecars.resolve(SidecarKind.ffmpeg) == null) return markTestSkipped('ffmpeg not installed');
      final mixWav = '${tmp.path}/mix.wav';
      writeSine(mixWav, 220, 2);
      expect(await cachedReplayOriginal(tmp.path, mixWav: mixWav), isNull);
      final out = await ensureReplayOriginal(sidecars, takeDir: tmp.path, mixWav: mixWav);
      expect(File(out).lengthSync(), closeTo(44 + 2 * 44100 * 2, 4096), reason: 'as long as the (mono) mix');
      expect(await cachedReplayOriginal(tmp.path, mixWav: mixWav), out);
      final made = File(out).lastModifiedSync();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await ensureReplayOriginal(sidecars, takeDir: tmp.path, mixWav: mixWav);
      expect(File(out).lastModifiedSync(), made, reason: 'reused');
      expect(await cachedReplayOriginal(tmp.path, mixWav: mixWav, pitchShift: 2), isNull, reason: 'another key');
      await ensureReplayOriginal(sidecars, takeDir: tmp.path, mixWav: mixWav, pitchShift: 2);
      expect(File(out).lastModifiedSync(), isNot(made));
      await deleteReplayCache(tmp.path);
      expect(File(out).existsSync(), isFalse);
    });

    test('is mixed again when the backing track changes', () async {
      if (await sidecars.resolve(SidecarKind.ffmpeg) == null) return markTestSkipped('ffmpeg not installed');
      final take = '${tmp.path}/take.wav', sep = '${tmp.path}/inst.wav', own = '${tmp.path}/inst.user.wav';
      writeSine(take, 330, 1);
      writeSine(sep, 220, 1);
      writeSine(own, 440, 1.2);
      Future<ReplayStems> stems(String backing) =>
          ensureReplayStems(sidecars, takeDir: tmp.path, voiceWav: take, backingWav: backing, offsetSeconds: 0);
      int len(String f) => File(f).lengthSync();

      final a = await stems(sep);
      final sepLen = len(a.backing);
      expect(await replayStemsCached(tmp.path, hasVoice: true, backingWav: sep), isTrue);
      // An imported backing track: the cache made from the separated one is stale.
      expect(await replayStemsCached(tmp.path, hasVoice: true, backingWav: own), isFalse);
      final b = await stems(own);
      expect(len(b.backing), greaterThan(sepLen), reason: 'rendered from the longer imported track');
      expect(await replayStemsCached(tmp.path, hasVoice: true, backingWav: own), isTrue);
      // Back to the separated accompaniment.
      await stems(sep);
      expect(len(a.backing), sepLen);
      // The same file written again (an imported track applied with a new offset).
      writeSine(own, 440, 1.5);
      File(own).setLastModifiedSync(DateTime.now().add(const Duration(seconds: 5)));
      expect(await replayStemsCached(tmp.path, hasVoice: true, backingWav: own), isFalse);
    });

    test('an old cache without its backing source is not reused', () async {
      final sep = '${tmp.path}/inst.wav';
      writeSine(sep, 220, 1);
      writeSine('${tmp.path}/replay_backing.wav', 220, 1);
      File('${tmp.path}/replay_stems.json').writeAsStringSync('{"v":1,"voice":false}');
      expect(await replayStemsCached(tmp.path, hasVoice: false, backingWav: sep), isFalse);
    });
  });
}
