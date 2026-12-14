// Plays a take replay (the backing and voice stems) through the audio engine
// and exposes its clock for the video, roll and lyrics. The hall reverb on the
// voice follows the settings live, while it plays.
import 'package:flutter/foundation.dart';

import '../engine/engine.dart';
import '../services/replay_mix.dart';
import '../services/settings.dart';
import 'playback_clock.dart';

/// What plays under the voice: the accompaniment, the original mix (the
/// singer's voice against the original) or the accompaniment with the MIDI
/// guide, as while practising.
enum ReplayTrack { inst, original, midi }

class ReplaySession extends ChangeNotifier implements PlaybackClock {
  ReplaySession(this.engine, this.settings);
  final Engine engine;
  final AppSettings settings;

  LiveAudio? _live;
  @override
  final ValueNotifier<double> position = ValueNotifier<double>(0);
  @override
  bool playing = false;
  double duration = 0;

  /// [original]: the original mix in the take's key, if already made (see
  /// [setTrack]). [guide]: the melody notes (seconds, MIDI pitch in the
  /// take's key) for the MIDI guide.
  Future<void> open(String backing, {String? voice, String? original, ({List<double> onsets, List<double> offsets, List<double> midi})? guide}) async {
    final l = LiveAudio.create(
      engine,
      captureDevice: settings.captureDeviceId,
      playbackDevice: settings.playbackDeviceId,
      sampleRate: settings.sampleRate,
      bufferSamples: settings.bufferSamples,
    );
    _live = l;
    _backing = backing;
    _voice = voice;
    _guide = guide;
    if (original == null) {
      l.loadTrack(backing, voice: voice);
    } else {
      await l.loadTracks(backing, alt: original, voice: voice);
      _original = original;
    }
    _applyGuide();
    duration = l.trackDuration;
    hasVoice = voice != null;
    _applySettings();
    settings.addListener(_applySettings);
    notifyListeners();
  }

  String? _backing, _voice, _original;
  ({List<double> onsets, List<double> offsets, List<double> midi})? _guide;

  ReplayTrack track = ReplayTrack.inst;

  /// The original is being made (first switch to it).
  bool trackBusy = false;

  bool get hasGuide => (_guide?.onsets.length ?? 0) > 0;

  void _applyGuide() {
    final g = _guide;
    if (g == null) return;
    try {
      _live?.setGuideNotes(g.onsets, g.offsets, g.midi);
    } catch (_) {}
  }

  /// Switches what plays under the voice. The original is made by
  /// [makeOriginal] the first time, then loaded with the accompaniment (the
  /// replay goes on from where it was); later switches are instant.
  Future<void> setTrack(ReplayTrack t, {Future<String> Function()? makeOriginal}) async {
    final l = _live;
    if (l == null || t == track || trackBusy) return;
    if (t == ReplayTrack.midi && !hasGuide) return;
    if (t == ReplayTrack.original && _original == null) {
      if (makeOriginal == null || _backing == null) return;
      trackBusy = true;
      notifyListeners();
      try {
        final path = await makeOriginal();
        if (_live != l) return;
        final at = position.value, wasPlaying = l.isPlaying;
        if (wasPlaying) l.pause();
        await l.loadTracks(_backing!, alt: path, voice: _voice);
        if (_live != l) return;
        _original = path;
        _applyGuide();
        _applySettings();
        _select(l, t);
        l.seek(at);
        if (wasPlaying) l.play();
        tick();
      } finally {
        trackBusy = false;
        if (_live == l) notifyListeners();
      }
      return;
    }
    _select(l, t);
    notifyListeners();
  }

  void _select(LiveAudio l, ReplayTrack t) {
    track = t;
    try {
      if (_original != null) l.selectTrack(t == ReplayTrack.original ? 1 : 0);
      l.guide = t == ReplayTrack.midi;
    } catch (_) {}
  }

  /// False for a replay shared without its recording (nothing to balance).
  bool hasVoice = false;

  void _applySettings() {
    setReverb(settings.reverbOn, settings.reverbMix);
    setBalance(settings.replayBalance);
    setVolume(settings.replayVolume);
  }

  /// Muted for this replay only (the saved volume is kept).
  bool muted = false;
  double _volume = 1;

  /// Master volume (linear gain), heard at once, also while dragging.
  void setVolume(double gain) {
    _volume = gain;
    try {
      _live?.volume = muted ? 0 : gain;
    } catch (_) {}
  }

  void toggleMute() {
    muted = !muted;
    setVolume(_volume);
    notifyListeners();
  }

  /// Music (-1) to voice (+1) balance, heard at once (see [replayStemGains]).
  void setBalance(double balance) {
    final (music, voice) = replayStemGains(balance);
    try {
      _live?.setStemGains(music, voice);
    } catch (_) {}
  }

  /// Reverb on the voice, heard at once (also while a slider is dragged,
  /// before the setting is saved).
  void setReverb(bool on, double mix) {
    try {
      _live?.setReverb(on, mix);
    } catch (_) {}
  }

  void tick() {
    final l = _live;
    if (l == null) return;
    final p = l.position;
    final pl = l.isPlaying;
    if (pl != playing) {
      playing = pl;
      notifyListeners();
    }
    position.value = p;
  }

  void togglePlay() {
    final l = _live;
    if (l == null) return;
    if (l.isPlaying) {
      l.pause();
    } else {
      if (duration > 0 && position.value >= duration - 0.05) l.seek(0);
      l.play();
    }
    tick();
  }

  void seek(double seconds) {
    _live?.seek(seconds.clamp(0.0, duration > 0 ? duration : seconds));
    tick();
  }

  @override
  void dispose() {
    settings.removeListener(_applySettings);
    final l = _live;
    _live = null;
    if (l != null) {
      try {
        if (l.isPlaying) l.pause();
      } catch (_) {}
      l.dispose();
    }
    position.dispose();
    super.dispose();
  }
}
