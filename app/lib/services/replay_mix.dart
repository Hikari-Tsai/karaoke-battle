// Builds the audio of a take replay as two stems the engine plays together:
// the backing track the singer heard (pitch-shifted by the same key change)
// and the recorded voice placed on the track timeline (take time + offset =
// track time). The engine mixes the voice in through the hall reverb while
// it plays, so the reverb switch and mix apply at once. Cached in the take
// folder; take.wav itself always stays dry.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'sidecars.dart';

/// The two files a replay plays; [voice] is null for a replay shared
/// without its recording.
class ReplayStems {
  const ReplayStems(this.backing, this.voice);
  final String backing;
  final String? voice;
}

/// Levels (music, voice) of a replay balance in -1..1: 0 plays both as
/// mixed; moving right fades the music out (equal-power curve, -3 dB half
/// way, silent at +1) and moving left fades the voice the same way.
(double, double) replayStemGains(double balance) {
  final b = balance.clamp(-1.0, 1.0);
  double fade(double x) => math.cos(x * math.pi / 2);
  return (b > 0 ? fade(b) : 1.0, b < 0 ? fade(-b) : 1.0);
}

/// 2: the cache records which backing file it was made from.
const _stemsVersion = 2;

String _backingPath(String takeDir) => p.join(takeDir, 'replay_backing.wav');
String _voicePath(String takeDir) => p.join(takeDir, 'replay_voice.wav');
String _metaPath(String takeDir) => p.join(takeDir, 'replay_stems.json');
String _originalPath(String takeDir) => p.join(takeDir, 'replay_original.wav');
String _originalMetaPath(String takeDir) => p.join(takeDir, 'replay_original.json');

/// Removes the cached replay audio (also the single-file mix of older
/// versions), e.g. when a replay is linked to another song.
Future<void> deleteReplayCache(String takeDir) async {
  for (final f in [
    _backingPath(takeDir),
    _voicePath(takeDir),
    _metaPath(takeDir),
    _originalPath(takeDir),
    _originalMetaPath(takeDir),
    p.join(takeDir, 'replay.wav'),
    p.join(takeDir, 'replay.wav.json'),
  ]) {
    try {
      final file = File(f);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

/// Creates (or reuses) the replay stems. [offsetSeconds] maps take time to
/// track time; [pitchShift] is in semitones (the key the take was sung in).
Future<ReplayStems> ensureReplayStems(
  Sidecars sidecars, {
  required String takeDir,
  required String? voiceWav,
  required String backingWav,
  required double offsetSeconds,
  double pitchShift = 0,
  double voiceGain = 1.0,
  double backingGain = 0.8,
}) async {
  final backOut = _backingPath(takeDir), voiceOut = _voicePath(takeDir);
  final hasVoice = voiceWav != null && await File(voiceWav).exists();
  final source = await _backingStamp(backingWav);
  if (await replayStemsCached(takeDir, hasVoice: hasVoice, backingWav: backingWav)) {
    return ReplayStems(backOut, hasVoice ? voiceOut : null);
  }
  await deleteReplayCache(takeDir);
  final ff = await sidecars.resolve(SidecarKind.ffmpeg);
  if (ff == null) throw StateError('ffmpeg not available');

  final backing = <String>['aresample=44100'];
  if (pitchShift.abs() > 1e-3) {
    // Pitch without tempo change: speed up by r, then stretch back by 1/r.
    final r = math.pow(2, pitchShift / 12).toDouble();
    backing.addAll(['asetrate=${(44100 * r).toStringAsFixed(3)}', 'aresample=44100', 'atempo=${(1 / r).toStringAsFixed(6)}']);
  }
  backing.add('volume=${backingGain.toStringAsFixed(3)}');
  await _render(sidecars, ff, backingWav, backing, 'pcm_s16le', backOut);

  if (hasVoice) {
    // Microphone recordings are usually far quieter than the track: bring the
    // voice to about 2 dB under the backing's average level (at most +24 dB).
    final voiceDb = await _meanVolumeDb(sidecars, ff, voiceWav);
    final backDb = await _meanVolumeDb(sidecars, ff, backingWav);
    if (voiceDb != null && backDb != null) {
      final boostDb = (backDb + 20 * math.log(backingGain) / math.ln10 - 2 - voiceDb).clamp(0.0, 24.0);
      voiceGain *= math.pow(10, boostDb / 20).toDouble();
    }
    final voice = <String>['aformat=channel_layouts=mono', 'aresample=44100'];
    if (offsetSeconds > 0) {
      voice.add('adelay=${(offsetSeconds * 1000).round()}:all=1');
    } else if (offsetSeconds < 0) {
      voice.addAll(['atrim=start=${(-offsetSeconds).toStringAsFixed(4)}', 'asetpts=PTS-STARTPTS']);
    }
    voice.add('volume=${voiceGain.toStringAsFixed(3)}');
    // Float, so the boost cannot clip before the engine's limiter.
    await _render(sidecars, ff, voiceWav, voice, 'pcm_f32le', voiceOut);
  }
  await File(_metaPath(takeDir)).writeAsString(jsonEncode({'v': _stemsVersion, 'voice': hasVoice, 'backing': source}));
  return ReplayStems(backOut, hasVoice ? voiceOut : null);
}

/// The original mix (with the singer's voice on it) in the take's key, at
/// the backing stem's level: the replay can play it instead of the backing,
/// to hear one's voice against the original. Made on first use, then kept.
Future<String> ensureReplayOriginal(
  Sidecars sidecars, {
  required String takeDir,
  required String mixWav,
  double pitchShift = 0,
  double backingGain = 0.8,
}) async {
  final out = _originalPath(takeDir);
  if (await replayOriginalCached(takeDir, mixWav: mixWav, pitchShift: pitchShift)) return out;
  final ff = await sidecars.resolve(SidecarKind.ffmpeg);
  if (ff == null) throw StateError('ffmpeg not available');
  final filters = <String>['aresample=44100'];
  if (pitchShift.abs() > 1e-3) {
    final r = math.pow(2, pitchShift / 12).toDouble();
    filters.addAll(['asetrate=${(44100 * r).toStringAsFixed(3)}', 'aresample=44100', 'atempo=${(1 / r).toStringAsFixed(6)}']);
  }
  filters.add('volume=${backingGain.toStringAsFixed(3)}');
  await _render(sidecars, ff, mixWav, filters, 'pcm_s16le', out);
  await File(_originalMetaPath(takeDir)).writeAsString(jsonEncode(await _originalStamp(mixWav, pitchShift)));
  return out;
}

Future<Map<String, Object>> _originalStamp(String mixWav, double pitchShift) async =>
    {'v': 1, 'mix': await _backingStamp(mixWav), 'shift': pitchShift.toStringAsFixed(2)};

/// Whether [takeDir] holds the original for [mixWav] in that key.
Future<bool> replayOriginalCached(String takeDir, {required String mixWav, double pitchShift = 0}) async {
  try {
    final f = File(_originalPath(takeDir));
    if (!await f.exists() || await f.length() <= 1024) return false;
    final meta = await File(_originalMetaPath(takeDir)).readAsString();
    return meta == jsonEncode(await _originalStamp(mixWav, pitchShift));
  } catch (_) {
    return false;
  }
}

/// [takeDir]'s original if it is ready for [mixWav], else null.
Future<String?> cachedReplayOriginal(String takeDir, {required String mixWav, double pitchShift = 0}) async =>
    await replayOriginalCached(takeDir, mixWav: mixWav, pitchShift: pitchShift) ? _originalPath(takeDir) : null;

/// Renders [input] through the hall reverb into [output] (mix 0..1).
typedef ReverbRenderer = Future<void> Function(String input, String output, double mix);

/// A duet battle: the song's own accompaniment with the opponent's recorded
/// voice laid on it (take time + [offsetSeconds] = track time), as one file
/// the sing screen plays where the opponent sings. [pitchShift] is the key
/// the opponent sang in; their voice is shifted back to the song's key, so
/// the singer's own key change moves both together. The voice sits about
/// 2 dB under the accompaniment, as in a replay. Kept in [takeDir] and made
/// again only when the accompaniment, the voice, the key or the reverb
/// changes. With [renderReverb] and a [reverbMix] above 0 the voice goes
/// through the hall reverb first (one file per amount, so the engine loads
/// the new one as a new stem).
Future<String?> ensureBattleVoiceMix(
  Sidecars sidecars, {
  required String takeDir,
  required String voiceWav,
  required String backingWav,
  required double offsetSeconds,
  double pitchShift = 0,
  double reverbMix = 0,
  ReverbRenderer? renderReverb,
}) async {
  if (!await File(voiceWav).exists() || !await File(backingWav).exists()) return null;
  // One file per reverb amount, so a change loads a new stem.
  final rv = renderReverb == null ? 0 : (reverbMix.clamp(0.0, 1.0) * 100).round();
  final name = rv == 0 ? 'battle_voice_mix' : 'battle_voice_mix_rv$rv';
  final out = p.join(takeDir, '$name.wav');
  final metaFile = File(p.join(takeDir, '$name.json'));
  final voiceSt = await File(voiceWav).stat();
  final stamp = jsonEncode({
    'v': 1,
    'backing': await _backingStamp(backingWav),
    'voice': {'size': voiceSt.size, 'modified': voiceSt.modified.millisecondsSinceEpoch},
    'offset': offsetSeconds.toStringAsFixed(4),
    'shift': pitchShift.toStringAsFixed(2),
    if (rv > 0) 'reverb': rv,
  });
  try {
    if (await metaFile.exists() && await metaFile.readAsString() == stamp && await File(out).exists() && await File(out).length() > 1024) return out;
  } catch (_) {}
  final ff = await sidecars.resolve(SidecarKind.ffmpeg);
  if (ff == null) return null;
  // The hall reverb goes on the voice first (stereo, with its tail); if it
  // cannot be rendered the voice stays dry.
  var input = voiceWav;
  final wet = p.join(takeDir, 'battle_voice_reverb.part.wav');
  if (rv > 0) {
    try {
      await renderReverb!(voiceWav, wet, rv / 100);
      input = wet;
    } catch (_) {}
  }
  var gain = 1.0;
  final voiceDb = await _meanVolumeDb(sidecars, ff, voiceWav);
  final backDb = await _meanVolumeDb(sidecars, ff, backingWav);
  if (voiceDb != null && backDb != null) gain = math.pow(10, (backDb - 2 - voiceDb).clamp(0.0, 24.0) / 20).toDouble();
  final voice = <String>[if (input == voiceWav) 'aformat=channel_layouts=mono', 'aresample=44100'];
  if (pitchShift.abs() > 1e-3) {
    final r = math.pow(2, -pitchShift / 12).toDouble();
    voice.addAll(['asetrate=${(44100 * r).toStringAsFixed(3)}', 'aresample=44100', 'atempo=${(1 / r).toStringAsFixed(6)}']);
  }
  if (offsetSeconds > 0) {
    voice.add('adelay=${(offsetSeconds * 1000).round()}:all=1');
  } else if (offsetSeconds < 0) {
    voice.addAll(['atrim=start=${(-offsetSeconds).toStringAsFixed(4)}', 'asetpts=PTS-STARTPTS']);
  }
  voice.addAll(['volume=${gain.toStringAsFixed(3)}', 'aformat=channel_layouts=stereo']);
  final tmp = '$out.part.wav';
  final code = await sidecars.run(ff, [
    '-y', '-hide_banner', '-nostdin', '-i', backingWav, '-i', input, //
    '-filter_complex', '[0:a]aresample=44100,aformat=channel_layouts=stereo[b];[1:a]${voice.join(',')}[v];[b][v]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[m]',
    '-map', '[m]', '-c:a', 'pcm_s16le', tmp,
  ]);
  if (input != voiceWav) {
    try {
      await File(wet).delete();
    } catch (_) {}
  }
  if (code != 0 || !await File(tmp).exists()) {
    try {
      await File(tmp).delete();
    } catch (_) {}
    return null;
  }
  await File(tmp).rename(out);
  await metaFile.writeAsString(stamp);
  // Mixes made with another reverb amount are not needed any more.
  try {
    for (final f in Directory(takeDir).listSync().whereType<File>()) {
      final b = p.basenameWithoutExtension(f.path);
      if (b.startsWith('battle_voice_mix') && b != name && !f.path.endsWith('.part.wav')) f.deleteSync();
    }
  } catch (_) {}
  return out;
}

/// ffmpeg filters that keep [voice] only inside [keep] (track seconds, with
/// a little room each side): the opponent heard where they sing, silent
/// elsewhere (their microphone may have caught their speakers there).
String _keepOnly(List<(double, double)> keep) {
  if (keep.isEmpty) return 'volume=0';
  final parts = [for (final (a, b) in keep) 'between(t,${(a - 0.3).toStringAsFixed(3)},${(b + 0.3).toStringAsFixed(3)})'];
  return "volume=0:enable='not(${parts.join('+')})'";
}

List<String> _placeVoice(double offsetSeconds) => [
      if (offsetSeconds > 0) 'adelay=${(offsetSeconds * 1000).round()}:all=1',
      if (offsetSeconds < 0) ...['atrim=start=${(-offsetSeconds).toStringAsFixed(4)}', 'asetpts=PTS-STARTPTS'],
    ];

List<String> _shiftPitch(double semitones) {
  if (semitones.abs() <= 1e-3) return const [];
  final r = math.pow(2, semitones / 12).toDouble();
  return ['asetrate=${(44100 * r).toStringAsFixed(3)}', 'aresample=44100', 'atempo=${(1 / r).toStringAsFixed(6)}'];
}

/// A battle take's replay: its backing stem ([backingStem], already in the
/// take's key) with the opponent's voice laid on where they sing ([keep]),
/// shifted by [shift] semitones into the take's key and levelled like the
/// singer's voice. Kept in [takeDir], made again when anything changes.
Future<String?> ensureBattleReplayBacking(
  Sidecars sidecars, {
  required String takeDir,
  required String backingStem,
  required String voiceWav,
  required double offsetSeconds,
  required double shift,
  required List<(double, double)> keep,
}) async {
  if (!await File(voiceWav).exists() || !await File(backingStem).exists()) return null;
  final out = p.join(takeDir, 'replay_battle_backing.wav');
  final metaFile = File(p.join(takeDir, 'replay_battle_backing.json'));
  final voiceSt = await File(voiceWav).stat();
  final stamp = jsonEncode({
    'v': 1,
    'backing': await _backingStamp(backingStem),
    'voice': {'path': p.normalize(voiceWav), 'size': voiceSt.size, 'modified': voiceSt.modified.millisecondsSinceEpoch},
    'offset': offsetSeconds.toStringAsFixed(4),
    'shift': shift.toStringAsFixed(2),
    'keep': [for (final (a, b) in keep) '${a.toStringAsFixed(3)}-${b.toStringAsFixed(3)}'],
  });
  try {
    if (await metaFile.exists() && await metaFile.readAsString() == stamp && await File(out).exists() && await File(out).length() > 1024) return out;
  } catch (_) {}
  final ff = await sidecars.resolve(SidecarKind.ffmpeg);
  if (ff == null) return null;
  var gain = 1.0;
  final voiceDb = await _meanVolumeDb(sidecars, ff, voiceWav);
  final backDb = await _meanVolumeDb(sidecars, ff, backingStem);
  if (voiceDb != null && backDb != null) gain = math.pow(10, (backDb - 2 - voiceDb).clamp(0.0, 24.0) / 20).toDouble();
  final voice = ['aformat=channel_layouts=mono', 'aresample=44100', ..._shiftPitch(shift), ..._placeVoice(offsetSeconds), _keepOnly(keep), 'volume=${gain.toStringAsFixed(3)}', 'aformat=channel_layouts=stereo'];
  final tmp = '$out.part.wav';
  final code = await sidecars.run(ff, [
    '-y', '-hide_banner', '-nostdin', '-i', backingStem, '-i', voiceWav, //
    '-filter_complex', '[0:a]aresample=44100,aformat=channel_layouts=stereo[b];[1:a]${voice.join(',')}[v];[b][v]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[m]',
    '-map', '[m]', '-c:a', 'pcm_s16le', tmp,
  ]);
  if (code != 0 || !await File(tmp).exists()) {
    try {
      await File(tmp).delete();
    } catch (_) {}
    return null;
  }
  await File(tmp).rename(out);
  await metaFile.writeAsString(stamp);
  return out;
}

/// The opponent's voice for a shared replay: an MP3 on the track timeline
/// (no offset left to apply), in the key they sang it, heard only where
/// they sing ([keep]). Null without ffmpeg or on failure.
Future<Uint8List?> opponentVoiceMp3(Sidecars sidecars, {required String voiceWav, required double offsetSeconds, required List<(double, double)> keep, required String tmpPath}) async {
  final ff = await sidecars.resolve(SidecarKind.ffmpeg);
  if (ff == null || !await File(voiceWav).exists()) return null;
  final filters = ['aformat=channel_layouts=mono', 'aresample=44100', ..._placeVoice(offsetSeconds), _keepOnly(keep)];
  final code = await sidecars.run(ff, ['-y', '-hide_banner', '-nostdin', '-i', voiceWav, '-af', filters.join(','), '-ac', '1', '-c:a', 'libmp3lame', '-b:a', '128k', tmpPath]);
  if (code != 0 || !await File(tmpPath).exists()) return null;
  final bytes = await File(tmpPath).readAsBytes();
  await File(tmpPath).delete();
  return bytes;
}

/// Which backing file a cache was made from: a different file (an imported
/// backing track, or going back to the separated one) or the same file
/// written again means the replay must be mixed again.
Future<Map<String, Object>> _backingStamp(String path) async {
  final st = await File(path).stat();
  return {'path': p.normalize(path), 'size': st.size, 'modified': st.modified.millisecondsSinceEpoch};
}

/// Whether the replay stems in [takeDir] can be reused for [backingWav].
Future<bool> replayStemsCached(String takeDir, {required bool hasVoice, required String backingWav}) async {
  try {
    final meta = jsonDecode(await File(_metaPath(takeDir)).readAsString()) as Map;
    if (meta['v'] != _stemsVersion || meta['voice'] != hasVoice) return false;
    final made = meta['backing'];
    final now = await _backingStamp(backingWav);
    if (made is! Map || made['path'] != now['path'] || made['size'] != now['size'] || made['modified'] != now['modified']) return false;
    for (final f in [_backingPath(takeDir), if (hasVoice) _voicePath(takeDir)]) {
      final file = File(f);
      if (!await file.exists() || await file.length() <= 1024) return false;
    }
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> _render(Sidecars sidecars, String ff, String input, List<String> filters, String codec, String out) async {
  final tmp = '$out.part.wav';
  final code = await sidecars.run(ff, ['-y', '-hide_banner', '-nostdin', '-i', input, '-af', filters.join(','), '-c:a', codec, tmp]);
  if (code != 0) {
    final f = File(tmp);
    if (await f.exists()) await f.delete();
    throw StateError('ffmpeg replay stem exited with $code');
  }
  await File(tmp).rename(out);
}

final _meanVolume = RegExp(r'mean_volume:\s*(-?[0-9.]+) dB');

/// Average level of [path] in dBFS (ffmpeg volumedetect), or null.
Future<double?> _meanVolumeDb(Sidecars sidecars, String ff, String path) async {
  double? db;
  await sidecars.run(ff, ['-hide_banner', '-nostdin', '-i', path, '-af', 'volumedetect', '-f', 'null', '-'], onLine: (l) {
    final m = _meanVolume.firstMatch(l);
    if (m != null) db = double.tryParse(m.group(1)!);
  });
  return db;
}
