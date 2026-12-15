// The sing screen: video + HUD, scrolling piano roll, transport/record controls.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../services/items.dart';
import '../../services/app_log.dart';
import '../../services/replay_library.dart';
import '../../services/replay_mix.dart' show ensureBattleVoiceMix;
import '../../services/settings.dart';
import '../../services/song_library.dart';
import '../../state/live_trace.dart' show PitchCategory;
import '../../state/app_services.dart';
import '../../services/streaming_apps.dart';
import '../widgets/achievement_events.dart';
import '../../state/i18n.dart';
import '../../state/beat_grid.dart';
import '../../state/loudness.dart';
import '../../state/lyrics.dart';
import '../../state/ghost_notes.dart';
import '../../state/note_edits.dart';
import '../../state/duet_parts.dart';
import '../../state/shadow_battle.dart';
import '../../state/sing_session.dart';
import '../../state/song_data.dart';
import '../results/results_screen.dart';
import '../results/score_reveal.dart' show ResultSfx;
import 'piano_roll.dart';
import '../lyrics/lyrics_actions.dart';
import 'lyrics_overlay.dart';
import 'lyrics_sheet_panel.dart';
import 'tempo_dialog.dart';
import 'video_pane.dart';
import 'voice_keyboard.dart';
import '../widgets/calibration.dart';
import '../settings/range_detect_dialog.dart';
import '../widgets/metronome_icon.dart';
import '../widgets/judgement_popups.dart';
import '../widgets/voice_fx.dart';
import '../widgets/error_report.dart';
import '../widgets/app_dialog.dart';
import '../widgets/rank.dart';
import '../widgets/private_text.dart';

class SingScreen extends StatefulWidget {
  const SingScreen({super.key, required this.song, this.opponentId, this.duetPart});
  final Song song;

  /// Start singing this part of a duet (a rematch of a duet battle).
  final DuetPart? duetPart;

  /// Start in a shadow battle against this imported replay (its id).
  final String? opponentId;

  @override
  State<SingScreen> createState() => _SingScreenState();
}

class _SingScreenState extends State<SingScreen>
    with SingleTickerProviderStateMixin {
  SingSession? _session;
  Ticker? _ticker;
  String? _loadError;
  bool _busy = false;
  Lyrics? _lyrics;

  /// Width / height of the song's video (16:9 until the player reports it).
  double _videoAspect = 16 / 9;

  /// The song's video is behind the roll: it has one and it is not hidden
  /// (the MV button at the top right).
  bool _videoShown(BuildContext context) => widget.song.hasVideo && context.watch<AppSettings>().showVideo;

  // ---- tempo ----
  DetectedBeats? _detected;
  TempoOverride _tempo = const TempoOverride();

  Future<void> _loadBeats(SingSession s) async {
    _detected = await DetectedBeats.load(s.files.beatsJson);
    _tempo = await TempoOverride.load(s.files.tempoJson);
    s.setBeatGrid(BeatGrid.build(_detected, _tempo, duration: s.duration));
    s.applyMetronome();
    if (mounted) setState(() {});
  }

  Future<void> _openTempo() async {
    final s = _session;
    if (s == null) return;
    // Beats may have been detected meanwhile (older songs are done lazily).
    _detected ??= await DetectedBeats.load(s.files.beatsJson);
    if (!mounted) return;
    final r = await showTempoDialog(
      context,
      session: s,
      detected: _detected,
      current: _tempo,
    );
    if (r == null) return;
    _tempo = r;
    await r.save(s.files.tempoJson);
    s.setBeatGrid(BeatGrid.build(_detected, _tempo, duration: s.duration));
    s.applyMetronome();
    if (mounted) setState(() {});
  }

  // ---- note editing ----
  bool _editing = false;
  int? _selected;
  NoteEditor? _editor;
  bool _hasEdits = false;
  int _revision = 0;

  /// The reference curve as loaded, before deleted-note spans are masked.
  Float64List? _refOrig;
  NoteList? _dragBase; // notes when a drag started (preview is not undoable)

  final _keys = FocusNode(debugLabel: 'sing-keys');

  // ---- recording countdown ----
  /// 3, 2, 1 before a take starts; null when no countdown is running.
  int? _countdown;
  Timer? _countdownTimer;

  /// Start recording pressed: count down 3-2-1 (playback paused), then
  /// record. Pressing it again or Esc cancels.
  /// Record: with a Resonance Field held and not cast yet, asks first
  /// whether to sing in it; with none, straight to the countdown.
  Future<void> _record() async {
    final s = _session;
    if (s == null || s.recording || _countdown != null) return;
    final held = context.read<ItemService>().ownedOf(ItemKind.resonanceField);
    if (!s.fieldArmed && held > 0) {
      const cyan = Color(0xFF3FC8DE);
      final use = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.wifi_tethering, color: cyan, size: 36),
          title: Text(tr('field.askTitle')),
          content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(tr('field.askBody', {'n': held}))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('field.askNo'))),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: cyan, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.wifi_tethering, size: 18),
              label: Text(tr('field.askYes')),
            ),
          ],
        ),
      );
      if (use == null || !mounted) return; // closed: not recording yet
      if (use && await s.setFieldArmed(true)) unawaited(ResultSfx.once(s.services.settings, 'field'));
      if (!mounted) return;
    }
    _startCountdown();
  }

  void _startCountdown() {
    final s = _session;
    if (s == null || s.recording || _countdown != null) return;
    s.pause();
    setState(() => _countdown = 3);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = (_countdown ?? 1) - 1;
      if (next > 0) {
        setState(() => _countdown = next);
        return;
      }
      t.cancel();
      _countdownTimer = null;
      setState(() => _countdown = null);
      s.startRecording();
    });
  }

  void _cancelCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (_countdown != null) setState(() => _countdown = null);
  }

  NoteEditor _ensureEditor() {
    final s = _session!;
    return _editor ??= NoteEditor(s.notes, _loadedSpans);
  }

  List<TimeSpan> _loadedSpans = const [];

  void _applyMask(List<TimeSpan> spans) {
    final s = _session!;
    final orig = _refOrig;
    if (orig != null) s.refF0.midi.setAll(0, orig);
    maskCurve(s.refF0, spans);
    _revision++;
  }

  Future<void> _commit() async {
    final s = _session!;
    final e = _editor!;
    s.replaceNotes(e.notes);
    _applyMask(e.excluded);
    final path = s.files.notesJson;
    await saveNoteEdits(path, e.notes, e.excluded);
    _hasEdits = true;
    if (mounted) setState(() {});
  }

  void _toggleEdit() {
    final s = _session;
    if (s == null || s.recording) return;
    s.previewTone(null);
    setState(() {
      _editing = !_editing;
      _selected = null;
      if (_editing) _ensureEditor();
    });
  }

  void _nudge(int semis) {
    final i = _selected;
    if (i == null) return;
    final e = _ensureEditor();
    e.setPitch(i, e.notes.pitch[i] + semis);
    _commit();
  }

  void _deleteSelected() {
    final i = _selected;
    if (i == null) return;
    _ensureEditor().delete(i);
    _selected = null;
    _commit();
    recordAchievementEvent(context, 'basics.deleteNote');
  }

  void _undo() {
    final e = _editor;
    if (e == null || !e.undo()) return;
    _selected = null;
    _commit();
  }

  Future<void> _restoreOriginal() async {
    final s = _session!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AppDialog(
        title: Text(tr('edit.restoreTitle')),
        content: Text(tr('edit.restoreBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('edit.restore')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await restoreOriginalNotes(s.files.notesJson);
    final notes = await NoteList.load(s.files.notesJson);
    _editor = NoteEditor(notes);
    _loadedSpans = const [];
    _selected = null;
    _hasEdits = false;
    s.replaceNotes(notes);
    _applyMask(const []);
    if (mounted) setState(() {});
  }

  void _onSelectNote(int? i) => setState(() => _selected = i);

  /// Editor tone preview: a sine at the held note's pitch until release.
  void _onNotePress(int i) {
    final s = _session;
    if (s == null || i >= s.notes.length) return;
    s.previewTone(s.notes.pitch[i]);
  }

  void _onNoteRelease() => _session?.previewTone(null);

  /// Live preview while dragging a note vertically; committed on release.
  void _onDragNote(int i, int semis, bool done) {
    final s = _session!;
    final e = _ensureEditor();
    _dragBase ??= e.notes;
    final base = _dragBase!;
    if (i >= base.length) return;
    final pitch = base.pitch[i] + semis;
    // The held tone follows the note (it stops on release, not here).
    if (!done) s.previewTone(pitch);
    if (done) {
      _dragBase = null;
      s.replaceNotes(e.notes); // drop the preview
      if (semis != 0) {
        e.setPitch(i, pitch);
        _commit();
      }
      return;
    }
    s.replaceNotes(noteWithPitch(base, i, pitch));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent ev) {
    if (ev is! KeyDownEvent && ev is! KeyRepeatEvent)
      return KeyEventResult.ignored;
    final s = _session;
    if (s == null || !s.ready || _busy) return KeyEventResult.ignored;
    final k = ev.logicalKey;
    final hw = HardwareKeyboard.instance;
    final cmd = hw.isMetaPressed || hw.isControlPressed;
    // During the countdown only Esc does something (it cancels).
    if (_countdown != null) {
      if (k == LogicalKeyboardKey.escape) _cancelCountdown();
      return KeyEventResult.handled;
    }
    // Play / pause (space, K like YouTube); no pausing while recording.
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      if (ev is KeyDownEvent) s.togglePlay();
      return KeyEventResult.handled;
    }
    // Seek: arrows 5 s, J / L 10 s (not while recording).
    final seek = switch (k) {
      LogicalKeyboardKey.arrowLeft => -5.0,
      LogicalKeyboardKey.arrowRight => 5.0,
      LogicalKeyboardKey.keyJ => -10.0,
      LogicalKeyboardKey.keyL => 10.0,
      _ => 0.0,
    };
    if (seek != 0) {
      if (!s.recording)
        s.seek(
          (s.position.value + seek).clamp(
            0.0,
            math.max(0.0, s.duration - 0.05),
          ),
        );
      return KeyEventResult.handled;
    }
    if (_editing) {
      if (cmd && k == LogicalKeyboardKey.keyZ) {
        _undo();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape) {
        if (_selected != null) {
          setState(() => _selected = null);
        } else {
          _toggleEdit();
        }
        return KeyEventResult.handled;
      }
      if (_selected != null) {
        if (k == LogicalKeyboardKey.arrowUp ||
            k == LogicalKeyboardKey.arrowDown) {
          _nudge(k == LogicalKeyboardKey.arrowUp ? 1 : -1);
          return KeyEventResult.handled;
        }
        if (k == LogicalKeyboardKey.delete ||
            k == LogicalKeyboardKey.backspace) {
          _deleteSelected();
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  Future<void> _loadLyrics(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return;
      final l = Lyrics.fromJson(
        jsonDecode(await f.readAsString()) as Map<String, dynamic>,
      );
      if (mounted) setState(() => _lyrics = l.isEmpty ? null : l);
      // New lyrics, new parts.
      final part = _session?.duetPart;
      if (part != null && mounted) await _setDuet(part, fresh: true);
    } catch (_) {}
  }

  // ---- duet ----
  DuetPlan? _duetPlan;
  bool _duetBusy = false;

  /// The singer picked a part (or the whole song) on this screen: a battle
  /// then keeps it instead of the part from the settings.
  bool _duetPicked = false;

  /// The duet button: sings that part; during a battle it also becomes the
  /// part battles start on (Settings › 對戰預設分部).
  Future<void> _pickDuet(DuetPart? part) async {
    _duetPicked = true;
    if (_opponentReplay != null) {
      unawaited(context.read<AppSettings>().setBattlePart(part == null ? 'whole' : (part == DuetPart.b ? 'b' : 'a')));
    }
    await _setDuet(part);
  }

  /// A battle starts on the part from the settings (A unless changed),
  /// unless the singer already picked one here or it is a rematch of a part.
  /// Without lyrics there are no parts and the whole song is sung. Returns
  /// whether a part was set (which loads the opponent for it).
  Future<bool> _applyBattlePart() async {
    final s = _session;
    if (s == null || _opponentReplay == null || _duetPicked || s.duetPart != null || widget.duetPart != null) return false;
    final pref = context.read<AppSettings>().battlePart;
    if (pref == 'whole') return false;
    if (_lyrics == null) await _loadLyrics(s.files.lyricsJson);
    if (!mounted || (_lyrics?.shifted().primaryTrack?.lines ?? const <LyricLine>[]).isEmpty) return false;
    return _setDuet(pref == 'b' ? DuetPart.b : DuetPart.a);
  }

  /// Sings [part] of the lyrics split in two (null: the whole song).
  /// Returns whether a part is now set: the split's model may first have to
  /// be downloaded, and that can fail.
  Future<bool> _setDuet(DuetPart? part, {bool fresh = false}) async {
    final s = _session;
    if (s == null || s.recording) return false;
    if (part == null) {
      s.setDuet(null);
      setState(() {});
      if (_opponentReplay != null) await _refreshOpponent();
      return false;
    }
    final lines = _lyrics?.shifted().primaryTrack?.lines ?? const <LyricLine>[];
    if (lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('duet.needLyrics'))));
      return false;
    }
    if (_duetPlan == null || fresh || _duetPlan!.length != lines.length) {
      final models = context.read<AppServices>().models;
      final messenger = ScaffoldMessenger.of(context);
      setState(() => _duetBusy = true);
      var told = false;
      try {
        _duetPlan = await loadDuetPlan(
          models,
          s.files,
          lines,
          onDownload: (_) {
            if (told) return;
            told = true;
            messenger.showSnackBar(SnackBar(content: Text(tr('duet.downloading'))));
          },
        );
      } catch (e) {
        AppLog.warn('duet plan: $e');
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(content: Text(tr('duet.modelFailed'))));
        return false;
      } finally {
        if (mounted) setState(() => _duetBusy = false);
      }
      if (told) messenger.hideCurrentSnackBar();
    }
    if (!mounted) return false;
    s.setDuet(part, plan: _duetPlan, lines: lines);
    setState(() {});
    // The opponent now sings the other part.
    if (_opponentReplay != null) await _refreshOpponent();
    return true;
  }

  /// Placeholder for the lyrics menu of a song without lyrics.
  Lyrics? _noLyrics;

  /// The song's lyrics sheet (pasted, untimed) and whether it is shown.
  String? _sheet;
  bool _sheetShown = false;

  Future<void> _loadSheet() async {
    final f = File(context.read<AppServices>().library.files(widget.song).lyricsSheetTxt);
    String? text;
    try {
      if (await f.exists()) text = await f.readAsString();
    } catch (_) {}
    if (text != null && text.trim().isEmpty) text = null;
    if (mounted && text != _sheet) {
      setState(() {
        _sheet = text;
        _sheetShown = true;
      });
    }
  }

  Future<void> _removeSheet() async {
    try {
      await File(context.read<AppServices>().library.files(widget.song).lyricsSheetTxt).delete();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _sheet = null;
        _sheetShown = false;
      });
    }
  }

  Future<void> _importLyrics(SingSession s) async {
    if (await pickAndImportLyrics(context, widget.song)) {
      await _loadLyrics(s.files.lyricsJson);
    }
  }

  /// Pasting or recognising runs the models: the preview pauses meanwhile.
  Future<void> _lyricsAction(SingSession s, Future<bool> Function(BuildContext, Song) action) async {
    s.pause();
    if (await action(context, widget.song)) {
      await _loadLyrics(s.files.lyricsJson);
      await _loadSheet();
    }
  }

  /// The editor plays the song itself, so the preview pauses first.
  Future<void> _editLyrics(SingSession s) async {
    s.pause();
    if (await openLyricsEditor(context, widget.song)) {
      await _loadLyrics(s.files.lyricsJson);
    }
  }

  @override
  void initState() {
    super.initState();
    // No unlock celebration over the song: it waits until this screen closes.
    AchievementHold.add(this);
    _load();
    final id = widget.opponentId;
    if (id != null) {
      // Only a take its sharer lets others sing against.
      final r = context.read<AppServices>().replays.items.where((r) => r.id == id && r.acceptsChallenge).firstOrNull;
      if (r != null) _setOpponent(r);
    }
  }

  // ---- shadow battle ----
  ImportedReplay? _opponentReplay;
  BattleOpponent? _opponent;
  int _opponentGen = 0;

  /// The opponent is being loaded (or scored again for a duet part).
  bool _opponentBusy = false;

  /// Sings against [r] (null: no battle).
  Future<void> _setOpponent(ImportedReplay? r) async {
    _opponentReplay = r;
    if (r != null && await _applyBattlePart()) return;
    await _refreshOpponent();
  }

  static DuetPart _otherPart(DuetPart p) => p == DuetPart.a ? DuetPart.b : DuetPart.a;

  /// Loads the opponent for the current duet choice: in a duet they sing
  /// the other part and are scored on it alone (as the singer is on theirs).
  Future<void> _refreshOpponent() async {
    final r = _opponentReplay;
    final gen = ++_opponentGen;
    if (r == null) {
      setState(() {
        _opponent = null;
        _opponentBusy = false;
      });
      await _session?.setPartnerVoice(null);
      return;
    }
    final s = _session;
    final messenger = ScaffoldMessenger.of(context);
    final name = r.player.isEmpty ? tr('replays.unknownPlayer') : r.player;
    final calibrated = context.read<AppServices>().settings.latencySeconds != null;
    setState(() => _opponentBusy = true);
    DuetPart? switchTo;
    try {
      final mine = s?.duetPart, plan = s?.duetPlan;
      BattleOpponent o;
      if (s != null && mine != null && plan != null) {
        o = await BattleOpponent.loadPart(r, files: s.files, plan: plan, lines: s.duetLines, part: _otherPart(mine), calibratedTiming: calibrated);
      } else {
        o = await BattleOpponent.load(r);
        // They sang one part only: a whole-song battle would not be fair.
        if (o.sangPart != null && s != null) switchTo = _otherPart(o.sangPart!);
      }
      if (mounted && gen == _opponentGen) setState(() => _opponent = switchTo == null ? o : null);
      // The track buttons are hidden in a battle: it plays the accompaniment.
      if (mounted && gen == _opponentGen && switchTo == null) s?.useBacking();
      // In a duet their own voice sings their part, not the original.
      if (mounted && gen == _opponentGen && switchTo == null) await _syncPartnerVoice(r, o);
    } on DuetPartMissing catch (e) {
      // They sang the singer's part: the singer takes the other one.
      switchTo = _otherPart(e.sang);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${tr('battle.loadFailed')}: $e')));
    } finally {
      if (mounted && gen == _opponentGen) setState(() => _opponentBusy = false);
    }
    if (switchTo != null && mounted && gen == _opponentGen) {
      final part = switchTo == DuetPart.a ? 'A' : 'B';
      messenger.showSnackBar(SnackBar(content: Text(tr('battle.partSwitched', {'player': name, 'theirs': switchTo == DuetPart.a ? 'B' : 'A', 'mine': part}))));
      await _setDuet(switchTo);
    }
  }

  /// A duet battle plays [o]'s recorded voice (from replay [r]) over the
  /// accompaniment where they sing; otherwise the original sings there.
  Future<void> _syncPartnerVoice(ImportedReplay r, BattleOpponent o) async {
    final s = _session;
    if (s == null) return;
    final services = context.read<AppServices>();
    final st = services.settings;
    String? mix;
    if (o.part != null && s.duetPart != null && s.hasInst) {
      try {
        mix = await ensureBattleVoiceMix(
          services.sidecars,
          takeDir: r.dir,
          voiceWav: r.take.wav,
          backingWav: s.files.backingWav,
          offsetSeconds: await SingSession.takeTimeOffset(r.take),
          pitchShift: o.pitchShift,
          reverbMix: st.partnerReverbOn ? st.partnerReverbMix : 0,
          renderReverb: (input, output, m) => services.engine.renderReverb(input, output, mix: m, tailSeconds: 3),
        );
      } catch (e) {
        AppLog.warn('battle voice mix: $e');
      }
    }
    if (!mounted || s != _session) return;
    await s.setPartnerVoice(mix);
  }

  /// The opponent's voice is mixed again (its reverb changed).
  bool _partnerMixing = false;

  Future<void> _remixPartnerVoice() async {
    final r = _opponentReplay, o = _opponent;
    if (r == null || o == null || _partnerMixing) return;
    setState(() => _partnerMixing = true);
    try {
      await _syncPartnerVoice(r, o);
    } finally {
      if (mounted) setState(() => _partnerMixing = false);
    }
  }

  Future<void> _pickOpponent() async {
    final services = context.read<AppServices>();
    final choices = battleOpponentsFor(services.replays, services.library, widget.song);
    final picked = await showDialog<({ImportedReplay? replay})>(
      context: context,
      builder: (ctx) => _OpponentDialog(choices: choices, current: _opponentReplay?.id),
    );
    if (!mounted || picked == null) return;
    await _setOpponent(picked.replay);
  }

  Future<void> _load() async {
    try {
      final services = context.read<AppServices>();
      // First use without a latency measurement: offer it before the session
      // opens its own audio device (calibration needs the device to itself).
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
      await showCalibrationPromptIfNeeded(context, services);
      if (!mounted) return;
      // Then, once, the singer's range (for the range keyboard and AI key).
      await showRangePromptIfNeeded(context, services);
      if (!mounted) return;
      final files = services.library.files(widget.song);
      _loadLyrics(files.lyricsJson);
      _loadSheet();
      // Once per song: drop ghost notes (see ghost_notes.dart); earlier takes
      // keep a copy of the notes they were scored against.
      await cleanSongGhostNotes(
        files.notesJson,
        [for (final t in await services.library.takes(widget.song)) t.dir],
        lyricsJson: files.lyricsJson,
        vocalsWav: files.vocalsWav,
      );
      final notes = await NoteList.load(files.notesJson);
      final refF0 = await F0Curve.load(
        files.refF0Json,
        confidenceThreshold: 0.5,
      );
      // Deleted (ghost) notes from earlier edits also hide their span of the
      // reference curve; keep the unmasked curve for undo / restore.
      try {
        final nj = jsonDecode(
          await File(files.notesJson).readAsString(),
        ) as Map<String, dynamic>;
        _loadedSpans = excludedSpansFromJson(nj);
      } catch (_) {}
      _refOrig = Float64List.fromList(refF0.midi);
      maskCurve(refF0, _loadedSpans);
      _hasEdits = await hasNoteEdits(files.notesJson);
      final s = SingSession(
        services: services,
        song: widget.song,
        notes: notes,
        refF0: refF0,
      );
      await s.init();
      if (!mounted) {
        s.dispose();
        return;
      }
      _session = s;
      s.addListener(_onSessionChanged);
      s.onTrackEnded = _onTrackEnded;
      _ticker = createTicker((_) => s.tick())..start();
      _loadBeats(s);
      setState(() {});
      // Back for another go at a duet part (a rematch): the same part again.
      final part = widget.duetPart;
      if (part != null) {
        if (_lyrics == null) await _loadLyrics(s.files.lyricsJson);
        if (mounted) await _setDuet(part);
      } else if (_opponentReplay != null) {
        // The opponent was loaded before the session: again, now on the
        // battle part from the settings, and taking into account a part
        // they may have sung alone.
        if (!await _applyBattlePart()) await _refreshOpponent();
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = '$e');
    }
  }

  /// A scored take with a streaming app open counts as sung live (checked
  /// in the background).
  void _noteLive(String takeId) {
    final ach = context.read<AppServices>().achievements;
    unawaited(streamingAppRunning().then((live) {
      if (live) return ach.recordLive(takeId);
    }));
  }

  bool _previewNoted = false;

  /// Playing without recording is a preview (the beginner task).
  void _onSessionChanged() {
    final s = _session;
    if (_previewNoted || s == null || !s.playing || s.recording) return;
    _previewNoted = true;
    recordAchievementEvent(context, 'basics.preview');
  }

  @override
  void dispose() {
    AchievementHold.remove(this);
    _countdownTimer?.cancel();
    _keys.dispose();
    _ticker?.dispose();
    _session?.dispose();
    super.dispose();
  }

  /// The song played to its end while recording: finish the take on its
  /// own. A short wait lets the microphone catch the last sung sound, which
  /// arrives one audio latency after the playback.
  void _onTrackEnded() {
    final s = _session;
    if (s == null) return;
    final wait = (s.latencyCompensation + 0.15).clamp(0.15, 0.6);
    Future<void>.delayed(Duration(milliseconds: (wait * 1000).round()), () {
      if (mounted && s.recording && !_busy) _stopAndScore();
    });
  }

  Future<void> _stopAndScore() async {
    final s = _session!;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final take = await s.stopRecording();
      if (take == null) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(tr('sing.tooShort'))));
        }
        return;
      }
      // Kept before scoring: the achievements read it once the score lands.
      final opponent = _opponent;
      if (opponent != null) {
        try {
          await opponent.record.save(take.dir);
        } catch (_) {}
      }
      final score = await s.processTake(take);
      if (!mounted) return;
      _noteLive('${widget.song.id}/${take.id}');
      // New personal best for this song? (compare with the other scored takes)
      double? previousBest;
      try {
        for (final t in await context.read<AppServices>().library.takes(
          widget.song,
        )) {
          if (t.id == take.id || t.total == null) continue;
          if (previousBest == null || t.total! > previousBest) {
            previousBest = t.total;
          }
        }
      } catch (_) {}
      final newRecord = previousBest == null || score.total > previousBest;
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ResultsScreen(
            song: widget.song,
            take: take,
            score: score,
            newRecord: newRecord,
            previousBest: previousBest,
          ),
        ),
      );
    } catch (e, st) {
      s.processing.value = null;
      if (mounted) await showErrorDialog(context, e, stack: st, where: 'score take');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keyboard shortcuts live on this node; after any click (buttons,
    // sliders) focus comes back here so arrows never move a slider too.
    return Focus(
      focusNode: _keys,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Listener(
        onPointerUp: (_) {
          if (!_keys.hasPrimaryFocus) _keys.requestFocus();
        },
        child: Stack(
          children: [
            _buildScaffold(context),
            // A red frame around the whole window while a take is counted in,
            // recorded or scored, so it never looks like practice.
            if (_session != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: ListenableBuilder(
                    listenable: _session!,
                    builder: (context, _) => _modeOf(_session!) == _SingMode.practice
                        ? const SizedBox.shrink()
                        : DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: _recRed,
                                width: 4,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  _SingMode _modeOf(SingSession s) {
    if (_countdown != null) return _SingMode.countdown;
    if (s.recording || _busy) return _SingMode.recording;
    return _SingMode.practice;
  }

  Widget _buildScaffold(BuildContext context) {
    // Keep the engine's metronome level in sync with the settings.
    context.watch<AppSettings>();
    _session?.applyMetronome();
    _session?.applyVoiceFx();
    // Recording started while editing: leave edit mode.
    if (_editing && (_session?.recording ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _editing = false;
            _selected = null;
          });
        }
      });
    }
    final s = _session;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (s != null) ...[
              ListenableBuilder(
                listenable: s,
                builder: (context, _) => _ModeBadge(mode: _modeOf(s)),
              ),
              const SizedBox(width: 12),
            ],
            Flexible(
              child: Text(
                '${widget.song.title}${widget.song.artist.isNotEmpty ? ' — ${widget.song.artist}' : ''}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
      ),
      body: _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PrivateText.selectable('${tr('error')}: $_loadError'),
                    const SizedBox(height: 12),
                    ReportBugButton(error: _loadError!, where: 'open sing screen'),
                  ],
                ),
              ),
            )
          : s == null
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: s,
              builder: (context, _) => Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Column(
                      children: [
                        if (s.deviceStalled && s.initError == null)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: cs.errorContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.mic_off_outlined, color: cs.onErrorContainer),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SelectableText(
                                    tr('sing.deviceStalled'),
                                    style: TextStyle(color: cs.onErrorContainer),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (s.initError != null)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: cs.errorContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: PrivateText.selectable(
                              '${tr('sing.audioInitFailed')}: ${s.initError}',
                              style: TextStyle(color: cs.onErrorContainer),
                            ),
                          ),
                        // Stage: video at the bottom, the piano roll over it, lyrics on
                        // top; the meter panel slides in from the left.
                        Expanded(
                          child: _RollArea(
                            session: s,
                            opponent: _opponent,
                            editing: _editing,
                            selectedNote: _selected,
                            revision: _revision,
                            onSelectNote: _onSelectNote,
                            onDragNote: _onDragNote,
                            onNotePress: _onNotePress,
                            onNoteRelease: _onNoteRelease,
                            aspectRatio: _videoShown(context)
                                ? _videoAspect
                                : null,
                            below: [
                              if (_videoShown(context))
                                Positioned.fill(
                                  child: VideoPane(
                                    session: s,
                                    path: s.files.videoMp4,
                                    fit: BoxFit.contain,
                                    background: true,
                                    onAspectRatio: (a) {
                                      if (mounted &&
                                          (a - _videoAspect).abs() > 0.01) {
                                        setState(() => _videoAspect = a);
                                      }
                                    },
                                  ),
                                ),
                            ],
                            above: [
                              if (_lyrics != null &&
                                  context.watch<AppSettings>().showLyrics)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: IgnorePointer(
                                    child: LyricsOverlay(
                                      lyrics: _lyrics!,
                                      position: s.position,
                                      duetParts: s.duetPlan?.parts,
                                      duetMine: s.duetPart,
                                      noteOnsets: s.notes.onset,
                                      noteOffsets: s.notes.offset,
                                      showRomaji: context
                                          .watch<AppSettings>()
                                          .showRomaji,
                                    ),
                                  ),
                                ),
                              _HudDrawer(session: s),
                              if (_opponent != null && !_editing)
                                Positioned(
                                  top: 6,
                                  left: 0,
                                  right: 0,
                                  child: Center(child: _BattleBoard(session: s, opponent: _opponent!)),
                                ),
                              // The lyrics sheet slides out from a tab on the
                              // right, like the dashboard on the left.
                              if (!_editing)
                                Positioned.fill(
                                  child: LyricsSheetDrawer(
                                    text: _sheet,
                                    shown: _sheetShown,
                                    onToggle: () => setState(() => _sheetShown = !_sheetShown),
                                    onPaste: s.recording ? null : () => _lyricsAction(s, pasteLyrics),
                                  ),
                                ),
                              if (_editing)
                                Positioned(
                                  top: 8,
                                  left: 0,
                                  right: 0,
                                  child: Center(
                                    child: _EditBar(
                                      canUndo: _editor?.canUndo ?? false,
                                      hasEdits: _hasEdits,
                                      onUndo: _undo,
                                      onRestore: _restoreOriginal,
                                      onDone: _toggleEdit,
                                    ),
                                  ),
                                ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _TempoChip(
                                      grid: s.beatGrid,
                                      metronomeOn: s.metronomeOn,
                                      onOpen: _openTempo,
                                      onToggleMetronome: () => s.setMetronomeOn(!s.metronomeOn),
                                    ),
                                    const SizedBox(width: 6),
                                    _StageButton(
                                      child: VoiceFxButton(
                                        onPreview: (on, mix) {
                                          try {
                                            s.live?.setReverb(on, mix);
                                          } catch (_) {}
                                        },
                                        onReturnGain: (g) {
                                          try {
                                            s.live?.vocalReturnGain = g;
                                          } catch (_) {}
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const _StageButton(
                                      child: _LiveJudgementsButton(),
                                    ),
                                    // Only for a song with a video to hide.
                                    if (widget.song.hasVideo) ...[
                                      const SizedBox(width: 6),
                                      const _StageButton(child: _VideoButton()),
                                    ],
                                    const SizedBox(width: 6),
                                    _StageButton(
                                      child: LyricsMenu(
                                        lyrics: _lyrics ?? (_noLyrics ??= Lyrics.empty()),
                                        lyricsPath: s.files.lyricsJson,
                                        onChanged: () => setState(() {}),
                                        // Not while a take is being recorded.
                                        onImport: s.recording ? null : () => _importLyrics(s),
                                        onEdit: s.recording ? null : () => _editLyrics(s),
                                        onPaste: s.recording ? null : () => _lyricsAction(s, pasteLyrics),
                                        onWhisper: s.recording ? null : () => _lyricsAction(s, recognizeLyrics),
                                        sheetShown: _sheet == null ? null : _sheetShown,
                                        onToggleSheet: () => setState(() => _sheetShown = !_sheetShown),
                                        onRemoveSheet: s.recording ? null : _removeSheet,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        _Controls(
                          session: s,
                          busy: _busy,
                          countdown: _countdown,
                          onRecord: _record,
                          onCancelCountdown: _cancelCountdown,
                          onStop: _stopAndScore,
                          editing: _editing,
                          onToggleEdit: _toggleEdit,
                          opponent: _opponent,
                          onPickOpponent: _pickOpponent,
                          onDuet: _pickDuet,
                          duetBusy: _duetBusy,
                          opponentBusy: _opponentBusy,
                          battleVoices: _opponent == null
                              ? null
                              : BattleVoicesButton(
                                  partnerVoice: s.partnerVoice != null,
                                  mixing: _partnerMixing,
                                  locked: s.recording,
                                  onReturnGain: (g) {
                                    try {
                                      s.live?.vocalReturnGain = g;
                                    } catch (_) {}
                                  },
                                  onPartnerGain: (g) {
                                    try {
                                      s.live?.altVoiceGain = g;
                                    } catch (_) {}
                                  },
                                  onPartnerReverb: _remixPartnerVoice,
                                ),
                        ),
                      ],
                    ),
                  ),
                  if (_countdown != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: _CountdownOverlay(count: _countdown!),
                      ),
                    ),
                  ValueListenableBuilder<TakeProcessing?>(
                    valueListenable: s.processing,
                    builder: (context, p, _) => p == null
                        ? const SizedBox.shrink()
                        : Positioned.fill(
                            child: Container(
                              color: Colors.black54,
                              alignment: Alignment.center,
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        tr(p.stage),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 16),
                                      SizedBox(
                                        width: 280,
                                        child: LinearProgressIndicator(
                                          value: p.fraction > 0
                                              ? p.fraction
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Scrolling piano roll with a vertical zoom slider on its left. When zoomed
/// in, the visible pitch range smoothly follows the upcoming notes.
class _RollArea extends StatefulWidget {
  const _RollArea({
    required this.session,
    this.below = const [],
    this.above = const [],
    this.aspectRatio,
    this.editing = false,
    this.selectedNote,
    this.revision = 0,
    this.onSelectNote,
    this.onDragNote,
    this.onNotePress,
    this.onNoteRelease,
    this.opponent,
  });
  final SingSession session;

  /// Shadow battle: the opponent's line runs along the roll.
  final BattleOpponent? opponent;

  /// Note editing: clicks select notes (instead of seeking) and a vertical
  /// drag on a note changes its pitch by whole semitones.
  final bool editing;
  final int? selectedNote;
  final int revision;
  final ValueChanged<int?>? onSelectNote;
  final void Function(int index, int semitones, bool done)? onDragNote;

  /// Pointer pressed on note [index] / released anywhere (editor tone preview).
  final ValueChanged<int>? onNotePress;
  final VoidCallback? onNoteRelease;

  /// When set (a video is shown), the stage keeps this width / height so the
  /// whole video fills it without bars; spare space goes around the stage.
  final double? aspectRatio;

  /// Stack layers under the roll (the video) and over it (lyrics, panels).
  final List<Widget> below;
  final List<Widget> above;

  @override
  State<_RollArea> createState() => _RollAreaState();
}

class _RollAreaState extends State<_RollArea> {
  final _range = ValueNotifier<({double min, double max})>((min: 48, max: 72));
  double? _center;

  SingSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.position.addListener(_follow);
    _follow();
  }

  @override
  void didUpdateWidget(_RollArea old) {
    super.didUpdateWidget(old);
    if (old.session != widget.session) {
      old.session.position.removeListener(_follow);
      s.position.addListener(_follow);
    }
    _follow();
  }

  @override
  void dispose() {
    s.position.removeListener(_follow);
    _range.dispose();
    super.dispose();
  }

  double? _span;

  int? _dragIndex;
  double _dragDy = 0;
  int _dragSemis = 0;

  int? _hit(BoxConstraints c, Offset p) => hitTestNote(
    s.notes,
    Size(c.maxWidth, c.maxHeight),
    p,
    minMidi: _range.value.min,
    maxMidi: _range.value.max,
    position: s.position.value,
    windowSeconds: s.windowSeconds,
    pitchShift: s.pitchShift,
  );

  /// Keeps the notes around the playhead and the pitch just sung on screen.
  /// The slider sets the preferred zoom; when the nearby notes or the voice
  /// span more than that, the view widens (quickly) to fit them and narrows
  /// back (slowly) once it can, while the centre follows them smoothly.
  void _follow() {
    if (!mounted) return;
    final full = pitchRangeFor(s.notes, s.pitchShift);
    final zoom = context.read<AppSettings>().rollZoom;
    final fullSpan = full.max - full.min;
    final preferred =
        fullSpan - zoom * math.max(0, fullSpan - AppSettings.rollMinSemitones);
    if (preferred >= fullSpan - 1e-6) {
      _center = null;
      _span = null;
      if (_range.value != full) _range.value = full;
      return;
    }
    final pos = s.position.value;
    // Pitches sung in the last 0.6 s (display values, octave-aligned).
    final recent = <double>[];
    final tr = s.trace;
    for (var i = tr.length - 1; i >= 0 && tr.timeAt(i) >= pos - 0.6; i--) {
      if (tr.timeAt(i) <= pos + 0.1) recent.add(tr.displayAt(i));
    }
    final ess = essentialPitchRange(
      s.notes,
      s.pitchShift,
      pos - 0.6,
      pos + 2.5,
      recent,
    );
    // A voice far off the melody may leave the song's range: extend it.
    final bounds = ess == null
        ? full
        : (
            min: math.min(full.min, ess.lo - 1.5),
            max: math.max(full.max, ess.hi + 1.5),
          );
    final target = followTarget(ess, preferred, bounds.max - bounds.min);
    final tSpan = target?.span ?? preferred;
    final tCenter = target?.center ?? _center ?? (full.min + full.max) / 2;
    final c = _center, sp = _span;
    if (c == null || sp == null || (tCenter - c).abs() > sp) {
      // First frame or a seek: jump.
      _center = tCenter;
      _span = tSpan;
    } else {
      _span = sp + (tSpan - sp) * (tSpan > sp ? 0.35 : 0.04);
      _center = c + (tCenter - c) * 0.12;
    }
    final r = zoomedRange(bounds, _center!, _span!);
    // Avoid rebuilding for sub-pixel moves.
    if ((r.min - _range.value.min).abs() > 0.02 ||
        (r.max - _range.value.max).abs() > 0.02) {
      _range.value = r;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final theme = Theme.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Vertical zoom slider: up = taller note bars.
        SizedBox(
          width: 34,
          child: Tooltip(
            message: tr('sing.rollZoom'),
            waitDuration: const Duration(milliseconds: 500),
            child: Column(
              children: [
                // Piano keyboard in the pitch column: on / off.
                Tooltip(
                  message: tr(settings.rollKeyboard ? 'sing.keyboardOn' : 'sing.keyboardOff'),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => settings.setRollKeyboard(!settings.rollKeyboard),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.piano,
                        size: 18,
                        color: settings.rollKeyboard ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Icon(
                  Icons.zoom_in,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                Expanded(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 7,
                        ),
                      ),
                      child: Slider(
                        value: settings.rollZoom,
                        onChanged: (v) {
                          settings.setRollZoom(v);
                          _follow();
                        },
                      ),
                    ),
                  ),
                ),
                Icon(
                  Icons.zoom_out,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final stage = Listener(
                // Through the resolver, so a layer above that scrolls (the
                // lyrics sheet) keeps the wheel and the roll does not zoom.
                onPointerSignal: (e) {
                  if (e is! PointerScrollEvent) return;
                  GestureBinding.instance.pointerSignalResolver.register(e, (
                    e,
                  ) {
                    if (e is! PointerScrollEvent) return;
                    s.setWindowSeconds(
                      s.windowSeconds + (e.scrollDelta.dy > 0 ? 1 : -1),
                    );
                  });
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (widget.below.isNotEmpty)
                        const ColoredBox(color: Colors.black),
                      ...widget.below,
                      // Only the roll layer seeks on click; panels and buttons
                      // above it take their own clicks first.
                      LayoutBuilder(
                        builder: (context, c) => MouseRegion(
                          cursor: widget.editing
                              ? SystemMouseCursors.click
                              : MouseCursor.defer,
                          // Raw pointer events (outside the gesture arena) so
                          // the tone starts on press, before a tap or drag wins.
                          child: Listener(
                            onPointerDown: (e) {
                              if (!widget.editing) return;
                              final i = _hit(c, e.localPosition);
                              if (i != null) widget.onNotePress?.call(i);
                            },
                            onPointerUp: (_) => widget.onNoteRelease?.call(),
                            onPointerCancel: (_) =>
                                widget.onNoteRelease?.call(),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (d) {
                                if (widget.editing) {
                                  widget.onSelectNote?.call(
                                    _hit(c, d.localPosition),
                                  );
                                  return;
                                }
                                // Click seeks relative to the playhead at 30 % of the plot.
                                final frac =
                                    (d.localPosition.dx - 46) /
                                    (c.maxWidth - 46);
                                final t =
                                    s.position.value +
                                    (frac - 0.3) * s.windowSeconds;
                                if (!s.recording) s.seek(t);
                              },
                              onVerticalDragStart: widget.editing
                                  ? (d) {
                                      _dragIndex = _hit(c, d.localPosition);
                                      _dragDy = 0;
                                      _dragSemis = 0;
                                      if (_dragIndex != null)
                                        widget.onSelectNote?.call(_dragIndex);
                                    }
                                  : null,
                              onVerticalDragUpdate: widget.editing
                                  ? (d) {
                                      final i = _dragIndex;
                                      if (i == null) return;
                                      _dragDy += d.delta.dy;
                                      final rowH = rollRowHeight(
                                        c.maxHeight,
                                        _range.value.min,
                                        _range.value.max,
                                      );
                                      final semis = (-_dragDy / rowH).round();
                                      if (semis != _dragSemis) {
                                        _dragSemis = semis;
                                        widget.onDragNote?.call(
                                          i,
                                          semis,
                                          false,
                                        );
                                      }
                                    }
                                  : null,
                              onVerticalDragEnd: widget.editing
                                  ? (_) {
                                      final i = _dragIndex;
                                      if (i != null)
                                        widget.onDragNote?.call(
                                          i,
                                          _dragSemis,
                                          true,
                                        );
                                      _dragIndex = null;
                                    }
                                  : null,
                              child:
                                  ValueListenableBuilder<
                                    ({double min, double max})
                                  >(
                                    valueListenable: _range,
                                    builder: (context, range, _) {
                                      final roll = PianoRollView(
                                        notes: s.notes,
                                        refF0: s.refF0,
                                        trace: s.trace,
                                        minMidi: range.min,
                                        maxMidi: range.max,
                                        position: s.position,
                                        windowSeconds: s.windowSeconds,
                                        pitchShift: s.pitchShift,
                                        overlay: widget.below.isNotEmpty,
                                        selectedNote: widget.editing
                                            ? widget.selectedNote
                                            : null,
                                        revision: widget.revision,
                                        beatTimes: s.beatGrid.times,
                                        beatAccents: s.beatGrid.accents,
                                        // Live drawing also in preview while it plays (the mic is analysed).
                                        live: s.recording || s.playing,
                                        liveHoldSeconds: (s.latencyCompensation + 0.35).clamp(0.35, 1.2),
                                        keyboard: settings.rollKeyboard,
                                        sungMidi: s.sungMidi,
                                        fieldAura: s.fieldArmed,
                                        duetSpans: s.duetSpans,
                                        duetMine: s.duetPart,
                                        ghost: widget.opponent?.trace,
                                        ghostShift: s.pitchShift - (widget.opponent?.pitchShift ?? 0),
                                      );
                                      final judge = s.judge;
                                      if (judge == null ||
                                          !s.recording ||
                                          !context
                                              .watch<AppSettings>()
                                              .liveJudgements) {
                                        return roll;
                                      }
                                      // Live judgement pop-ups, drawn with
                                      // the roll's own geometry.
                                      return Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          roll,
                                          IgnorePointer(
                                            child: JudgementLayer(
                                              position: s.position,
                                              marks: judge.marks,
                                              minMidi: range.min,
                                              maxMidi: range.max,
                                              windowSeconds: s.windowSeconds,
                                              followNotes: true,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                            ),
                          ),
                        ),
                      ),
                      ...widget.above,
                    ],
                  ),
                ),
              );
              final a = widget.aspectRatio;
              if (a == null) return stage;
              // Largest a:1 box inside the available area, top-centred.
              var w = c.maxWidth, h = w / a;
              if (h > c.maxHeight) {
                h = c.maxHeight;
                w = h * a;
              }
              return Align(
                alignment: Alignment.topCenter,
                child: SizedBox(width: w, height: h, child: stage),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The meter panel, slid in from the left edge of the stage (over the keys
/// and the already-sung part, so upcoming notes on the right stay visible).
/// A tab on the left edge shows / hides it; the state is saved.
class _HudDrawer extends StatelessWidget {
  const _HudDrawer({required this.session});
  final SingSession session;

  static const _width = 280.0;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final shown = settings.hudVisible;
    final cs = Theme.of(context).colorScheme;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      left: shown ? 8 : -_width,
      top: 8,
      bottom: 8,
      width: _width + 28,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Scrolls when the stage is shorter than the panel (small windows).
          SizedBox(
            width: _width,
            child: SingleChildScrollView(child: _HudPanel(session: session)),
          ),
          // Pull tab
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Material(
              color: cs.surface.withValues(alpha: 0.88),
              elevation: 4,
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(10),
              ),
              child: InkWell(
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(10),
                ),
                onTap: () => settings.setHudVisible(!shown),
                child: Tooltip(
                  message: shown ? tr('sing.hudHide') : tr('sing.hudShow'),
                  child: SizedBox(
                    width: 26,
                    height: 56,
                    child: Icon(
                      shown ? Icons.chevron_left : Icons.speed,
                      size: 20,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Toolbar shown over the stage while editing notes.
class _EditBar extends StatelessWidget {
  const _EditBar({
    required this.canUndo,
    required this.hasEdits,
    required this.onUndo,
    required this.onRestore,
    required this.onDone,
  });
  final bool canUndo;
  final bool hasEdits;
  final VoidCallback onUndo;
  final VoidCallback onRestore;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final undoKey = Platform.isMacOS ? '⌘Z' : 'Ctrl+Z';
    return Material(
      color: cs.surface.withValues(alpha: 0.92),
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.edit_note, color: cs.primary),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Text(
                tr('edit.hint'),
                style: theme.textTheme.bodySmall,
                maxLines: 2,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: '${tr('edit.undo')} ($undoKey)',
              onPressed: canUndo ? onUndo : null,
              icon: const Icon(Icons.undo),
            ),
            TextButton(
              onPressed: hasEdits ? onRestore : null,
              child: Text(tr('edit.restore')),
            ),
            const SizedBox(width: 4),
            FilledButton(onPressed: onDone, child: Text(tr('edit.done'))),
          ],
        ),
      ),
    );
  }
}

/// "♩ 123 · 4/4" over the stage (opens the tempo dialog) with a metronome
/// toggle next to it.
class _TempoChip extends StatelessWidget {
  const _TempoChip({
    required this.grid,
    required this.metronomeOn,
    required this.onOpen,
    required this.onToggleMetronome,
  });
  final BeatGrid grid;
  final bool metronomeOn;
  final VoidCallback onOpen;
  final VoidCallback onToggleMetronome;

  @override
  Widget build(BuildContext context) {
    final bpm = grid.bpm;
    final label = bpm == null
        ? tr('tempo.chipNone')
        : '♩ ${bpm.toStringAsFixed(bpm == bpm.roundToDouble() ? 0 : 1)} · ${grid.beatsPerBar}/4';
    return Container(
      decoration: BoxDecoration(
        color: const Color(0x66000000),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: tr('tempo.chipTooltip'),
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(20),
              ),
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          Tooltip(
            message: metronomeOn
                ? tr('tempo.metronomeOff')
                : tr('tempo.metronomeOn'),
            child: IconButton(
              onPressed: grid.isEmpty ? null : onToggleMetronome,
              icon: MetronomeIcon(
                color: metronomeOn ? const Color(0xFFFFD60A) : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows or hides the song's video (MV) behind the roll, while previewing
/// or recording alike.
class _VideoButton extends StatelessWidget {
  const _VideoButton();

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final on = st.showVideo;
    return IconButton(
      tooltip: tr(on ? 'sing.videoOn' : 'sing.videoOff'),
      onPressed: () => st.setShowVideo(!on),
      icon: Icon(
        on ? Icons.videocam : Icons.videocam_off_outlined,
        color: on ? const Color(0xFFFFD60A) : Colors.white70,
      ),
    );
  }
}

/// Turns the live judgement pop-ups on or off (on by default).
class _LiveJudgementsButton extends StatelessWidget {
  const _LiveJudgementsButton();

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final on = st.liveJudgements;
    return IconButton(
      tooltip: tr(on ? 'sing.liveJudgementsOn' : 'sing.liveJudgementsOff'),
      onPressed: () => st.setLiveJudgements(!on),
      icon: Icon(
        on ? Icons.stars : Icons.stars_outlined,
        color: on ? const Color(0xFFFFD60A) : Colors.white70,
      ),
    );
  }
}

/// Round translucent backing for icon buttons drawn over the stage.
class _StageButton extends StatelessWidget {
  const _StageButton({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Color(0x66000000),
      shape: BoxShape.circle,
    ),
    child: child,
  );
}

class _HudPanel extends StatelessWidget {
  const _HudPanel({required this.session});
  final SingSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: cs.surface.withValues(alpha: 0.88),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ValueListenableBuilder<SingHud>(
          valueListenable: session.hud,
          builder: (context, hud, _) {
            final cents = hud.cents;
            final hasCents = !cents.isNaN;
            final color = !hasCents
                ? cs.onSurface.withValues(alpha: 0.5)
                : switch (PitchCategory.of(cents, lenience: session.lenience)) {
                    PitchCategory.good => const Color(0xFF4CD964),
                    PitchCategory.near => const Color(0xFFFFCC00),
                    _ => const Color(0xFFFF3B30),
                  };
            final level = ((hud.levelDb + 60) / 60).clamp(0.0, 1.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        label: tr('sing.note'),
                        value: hud.voiced ? hud.noteName : '—',
                        big: true,
                        color: color,
                      ),
                    ),
                    Expanded(
                      child: _Stat(
                        label: tr('results.refPitch'),
                        value: hud.refNoteName,
                        big: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(tr('sing.cents'), style: theme.textTheme.labelSmall),
                const SizedBox(height: 4),
                _CentsMeter(cents: hasCents ? cents : null, color: color),
                const SizedBox(height: 4),
                Text(
                  hasCents
                      ? '${cents >= 0 ? '+' : ''}${cents.toStringAsFixed(0)} ¢'
                      : '—',
                  style: theme.textTheme.titleMedium?.copyWith(color: color),
                ),
                const SizedBox(height: 12),
                VoiceKeyboardSection(session: session),
                const SizedBox(height: 12),
                Text(tr('sing.mic'), style: theme.textTheme.labelSmall),
                const SizedBox(height: 4),
                _GatedLevelMeter(level: level, levelDb: hud.levelDb),
                const SizedBox(height: 8),
                _LatencyRow(session: session),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "延遲補償: N ms" with a button that measures it again on this screen
/// (before singing only: the button is gone while recording).
class _LatencyRow extends StatelessWidget {
  const _LatencyRow({required this.session});
  final SingSession session;

  Future<void> _measure(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final sec = await session.recalibrateLatency();
      messenger?.showSnackBar(SnackBar(content: Text(tr('sing.latencyMeasured', {'ms': (sec * 1000).toStringAsFixed(0)}))));
    } on StateError {
      // Busy (recording or already measuring): the button is disabled then.
    } catch (e) {
      messenger?.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('${tr('settings.calibFail.title')}：${calibrationAdvice(e)}'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final s = session;
        return Row(children: [
          Expanded(
            child: Text(
              s.calibrating ? tr('settings.calibrating') : '${tr('sing.latency')}: ${(s.latencyCompensation * 1000).toStringAsFixed(0)} ms',
              style: theme.textTheme.labelSmall,
            ),
          ),
          if (!s.recording && !s.calibrating) ...[
            for (final (step, tip, icon) in [(-0.005, 'sing.latencyLess', Icons.remove), (0.005, 'sing.latencyMore', Icons.add)])
              Tooltip(
                message: tr(tip),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 14,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  padding: EdgeInsets.zero,
                  onPressed: s.ready ? () => s.setLatencyManually(s.latencyCompensation + step) : null,
                  icon: Icon(icon),
                ),
              ),
          ],
          // Only before singing: hidden while recording.
          if (s.calibrating)
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          else if (!s.recording)
            Tooltip(
              message: '${tr('sing.latencyRemeasure')}\n${tr('settings.calibrateHint')}',
              child: TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
                onPressed: s.ready ? () => _measure(context) : null,
                icon: const Icon(Icons.refresh, size: 14),
                label: Text(tr('sing.latencyRemeasureShort'), style: theme.textTheme.labelSmall),
              ),
            ),
        ]);
      },
    );
  }
}

/// Microphone level meter (PPM) whose noise-gate threshold is set by
/// clicking or dragging on the meter itself (far left = off). The gate is a
/// global setting: it is saved when changed and used for every song.
class _GatedLevelMeter extends StatelessWidget {
  const _GatedLevelMeter({required this.level, required this.levelDb});
  final double level; // 0..1 over -60..0 dBFS
  final double levelDb;

  static double _frac(double db) => ((db + 60) / 60).clamp(0.0, 1.0);

  void _setFromX(AppSettings settings, double x, double width) {
    final frac = (x / width).clamp(0.0, 1.0);
    final db = (-60 + 60 * frac).roundToDouble().clamp(
      AppSettings.noiseGateOff,
      AppSettings.noiseGateMax,
    );
    if (db != settings.noiseGateDb) settings.setNoiseGateDb(db);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final settings = context.watch<AppSettings>();
    final gateOn = settings.noiseGateEnabled;
    final gateDb = settings.noiseGateDb;
    final gateFrac = _frac(gateDb);
    final open = !gateOn || levelDb >= gateDb;
    const gold = Color(0xFFFFC107);
    return Tooltip(
      message: tr('sing.gateHint'),
      waitDuration: const Duration(milliseconds: 600),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 22,
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final gx = w * gateFrac;
                return MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) =>
                        _setFromX(settings, d.localPosition.dx, w),
                    onHorizontalDragStart: (d) =>
                        _setFromX(settings, d.localPosition.dx, w),
                    onHorizontalDragUpdate: (d) =>
                        _setFromX(settings, d.localPosition.dx, w),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // track
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 4,
                          bottom: 4,
                          child: Container(
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        // gated (ignored) zone
                        if (gateOn)
                          Positioned(
                            left: 0,
                            top: 4,
                            bottom: 4,
                            width: gx,
                            child: Container(
                              decoration: BoxDecoration(
                                color: cs.onSurface.withValues(alpha: 0.14),
                                borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        // level
                        Positioned(
                          left: 0,
                          top: 7,
                          bottom: 7,
                          width: w * level,
                          child: Container(
                            decoration: BoxDecoration(
                              color: level > 0.95
                                  ? cs.error
                                  : (open
                                        ? cs.primary
                                        : cs.onSurface.withValues(alpha: 0.35)),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        // threshold handle: line + triangles top and bottom
                        Positioned(
                          left: (gx - 6).clamp(-6.0, w - 6),
                          top: 0,
                          bottom: 0,
                          width: 12,
                          child: CustomPaint(
                            painter: _GateHandlePainter(
                              color: gateOn
                                  ? gold
                                  : cs.onSurfaceVariant.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '${levelDb.toStringAsFixed(0)} dBFS',
                style: theme.textTheme.labelSmall,
              ),
              const Spacer(),
              Icon(
                Icons.filter_alt_outlined,
                size: 12,
                color: gateOn ? gold : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 2),
              Text(
                '${tr('sing.gate')} ${gateOn ? '${gateDb.round()} dB' : tr('sing.gateOff')}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: gateOn ? gold : cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GateHandlePainter extends CustomPainter {
  _GateHandlePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final paint = Paint()..color = color;
    canvas.drawRect(Rect.fromLTWH(cx - 1, 3, 2, size.height - 6), paint);
    canvas.drawPath(
      Path()
        ..moveTo(cx - 5, 0)
        ..lineTo(cx + 5, 0)
        ..lineTo(cx, 5)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(cx - 5, size.height)
        ..lineTo(cx + 5, size.height)
        ..lineTo(cx, size.height - 5)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_GateHandlePainter old) => old.color != color;
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.big = false,
    this.color,
  });
  final String label;
  final String value;
  final bool big;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        Text(
          value,
          style:
              (big
                      ? theme.textTheme.headlineMedium
                      : theme.textTheme.titleMedium)
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _CentsMeter extends StatelessWidget {
  const _CentsMeter({required this.cents, required this.color});
  final double? cents;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 14,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final x = cents == null
              ? w / 2
              : (w / 2 + (cents!.clamp(-100, 100) / 100) * (w / 2 - 4));
          return Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Positioned(
                left: w / 2 - w / 4,
                width: w / 2,
                top: 0,
                bottom: 0,
                child: Container(
                  color: const Color(0xFF4CD964).withValues(alpha: 0.15),
                ),
              ),
              Positioned(
                left: w / 2 - 1,
                width: 2,
                top: 0,
                bottom: 0,
                child: Container(color: cs.onSurface.withValues(alpha: 0.4)),
              ),
              if (cents != null)
                Positioned(
                  left: x - 4,
                  width: 8,
                  top: 1,
                  bottom: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.session,
    required this.busy,
    required this.countdown,
    required this.onRecord,
    required this.onCancelCountdown,
    required this.onStop,
    required this.editing,
    required this.onToggleEdit,
    this.opponent,
    this.onPickOpponent,
    this.onDuet,
    this.duetBusy = false,
    this.opponentBusy = false,
    this.battleVoices,
  });

  /// The opponent is being loaded or scored for a part: no recording yet.
  final bool opponentBusy;

  /// In a battle: the button for both voices' levels (see BattleVoicesButton).
  final Widget? battleVoices;
  final bool editing;

  /// Duet: sing part A or B (null: the whole song); the parts are being
  /// worked out while [duetBusy].
  final ValueChanged<DuetPart?>? onDuet;
  final bool duetBusy;
  final VoidCallback onToggleEdit;
  final SingSession session;

  /// The shadow battle's opponent (null: none) and how to choose one.
  final BattleOpponent? opponent;
  final VoidCallback? onPickOpponent;
  final bool busy;

  /// 3-2-1 before recording (null otherwise); the record button cancels it.
  final int? countdown;
  final VoidCallback onRecord;
  final VoidCallback onCancelCountdown;
  final Future<void> Function() onStop;

  /// Volume tooltip: automatic (with the measured loudness) or manual.
  static String _volumeTip(SingSession s) {
    final l = s.loudness?.of(s.track.name);
    final level = '${tr('sing.volume')} ${SongLoudness.gainDb(s.volume) ?? tr('sing.mute')}\n';
    if (!s.volumeAuto) return level + tr('sing.volumeManual');
    if (l == null) return level + tr('sing.volumeAutoPending');
    return level + tr('sing.volumeAuto', {'lufs': l.lufs.toStringAsFixed(1), 'target': lufsLabel(s.services.settings.targetLufs)});
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final cs = Theme.of(context).colorScheme;
    final enabled = s.ready && !busy && !duetBusy && !opponentBusy && countdown == null;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: s.position,
                  builder: (context, pos, _) => SizedBox(
                    width: 100,
                    child: Text(
                      '${formatDuration(pos)} / ${formatDuration(s.duration)}',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ),
                Expanded(
                  child: ValueListenableBuilder<double>(
                    valueListenable: s.position,
                    builder: (context, pos, _) => Slider(
                      value: s.duration > 0 ? pos.clamp(0, s.duration) : 0,
                      max: s.duration > 0 ? s.duration : 1,
                      onChanged: enabled && !s.recording
                          ? (v) => s.seek(v)
                          : null,
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: s.recording
                      ? tr('sing.pauseLocked')
                      : s.playing
                          ? tr('sing.pause')
                          : tr('sing.play'),
                  onPressed: enabled && !s.recording ? s.togglePlay : null,
                  icon: Icon(s.playing ? Icons.pause : Icons.play_arrow),
                ),
                IconButton(
                  tooltip: tr('sing.restart'),
                  onPressed: enabled && !s.recording ? s.restart : null,
                  icon: const Icon(Icons.replay),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: tr('edit.tooltip'),
                  child: editing
                      ? FilledButton.icon(
                          onPressed: onToggleEdit,
                          icon: const Icon(Icons.edit_note),
                          label: Text(tr('edit.button')),
                        )
                      : OutlinedButton.icon(
                          onPressed: enabled && !s.recording
                              ? onToggleEdit
                              : null,
                          icon: const Icon(Icons.edit_note),
                          label: Text(tr('edit.button')),
                        ),
                ),
                const SizedBox(width: 8),
                // Both stems are loaded: switching is instant, recording too.
                // A battle is sung over the accompaniment: no choice then.
                if (opponent == null) ...[
                SegmentedButton<TrackKind>(
                  segments: [
                    ButtonSegment(
                      value: TrackKind.inst,
                      label: Text(tr('sing.inst')),
                      // Marked when it is a backing track the user imported.
                      icon: s.files.hasUserInst ? const Icon(Icons.library_music, size: 16) : null,
                      tooltip: s.files.hasUserInst ? tr('backing.tooltip') : null,
                      enabled: s.hasInst,
                    ),
                    ButtonSegment(
                      value: TrackKind.mix,
                      label: Text(tr('sing.original')),
                      enabled: s.hasMix,
                    ),
                    ButtonSegment(
                      value: TrackKind.midi,
                      label: Text(tr('sing.midiGuide')),
                      tooltip: tr('sing.midiGuideTip'),
                      enabled: s.canMidiGuide,
                    ),
                  ],
                  selected: {s.track},
                  showSelectedIcon: false,
                  // Disabled, the playing track stays marked.
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (st) => st.contains(WidgetState.disabled) && st.contains(WidgetState.selected)
                          ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12)
                          : null,
                    ),
                  ),
                  onSelectionChanged: enabled
                      ? (v) => s.setTrack(v.first)
                      : null,
                ),
                const SizedBox(width: 16),
                ],
                // Locked while recording: lock, label and value in the grey
                // of the disabled -/+ buttons.
                if (s.recording)
                  Tooltip(
                    message: tr('sing.keyLocked'),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.lock, size: 14, color: cs.onSurface.withValues(alpha: 0.38)),
                      const SizedBox(width: 2),
                      Text(tr('sing.pitchShift'), style: TextStyle(color: cs.onSurface.withValues(alpha: 0.38))),
                    ]),
                  )
                else
                  Text(tr('sing.pitchShift')),
                IconButton(
                  tooltip: s.recording ? tr('sing.keyLocked') : null,
                  onPressed: enabled && s.canChangeKey && s.pitchShift > -s.keyRange
                      ? () => s.setPitchShift(s.pitchShift - 1)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${s.pitchShift >= 0 ? '+' : ''}${s.pitchShift.toInt()}',
                    textAlign: TextAlign.center,
                    style: s.recording ? TextStyle(color: cs.onSurface.withValues(alpha: 0.38)) : null,
                  ),
                ),
                IconButton(
                  tooltip: s.recording ? tr('sing.keyLocked') : null,
                  onPressed: enabled && s.canChangeKey && s.pitchShift < s.keyRange
                      ? () => s.setPitchShift(s.pitchShift + 1)
                      : null,
                  icon: const Icon(Icons.add),
                ),
                const SizedBox(width: 8),
                // 240 px when there is room; shares the free space with the
                // spacer (and shrinks) on a narrow window instead of overflowing.
                Flexible(
                  flex: 3,
                  child: Tooltip(
                  message: _volumeTip(s),
                  // Very narrow: the AUTO mark goes (its state is in the tooltip).
                  child: LayoutBuilder(builder: (context, box) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.volume_up, size: 18),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 240),
                          // A bubble above the thumb shows the level in dB
                          // while it is dragged.
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(showValueIndicator: ShowValueIndicator.onDrag),
                            child: Slider(
                              value: SongLoudness.sliderFromGain(s.volume),
                              label: SongLoudness.gainDb(s.volume) ?? tr('sing.mute'),
                              onChanged: enabled ? (p) => s.setVolume(SongLoudness.gainFromSlider(p)) : null,
                            ),
                          ),
                        ),
                      ),
                      // Lit while the volume is automatic; grey once the
                      // slider was moved, and a click turns it back on.
                      if (box.maxWidth >= 120) InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: enabled && !s.volumeAuto ? s.setVolumeAuto : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Text(
                            'AUTO',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: s.volumeAuto ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.45),
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                    ],
                  )),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: tr('sing.octaveAlign'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.swap_vert, size: 18),
                      Switch(value: s.octaveAlign, onChanged: s.setOctaveAlign),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Shrinks with the volume on a narrow window.
                Flexible(
                  flex: 2,
                  child: Tooltip(
                  message: '${tr('sing.window')}: ${s.windowSeconds.toInt()} s',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.zoom_in, size: 18),
                      Flexible(
                        child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 100),
                        child: Slider(
                          value: s.windowSeconds,
                          min: 4,
                          max: 16,
                          divisions: 12,
                          onChanged: s.setWindowSeconds,
                        ),
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
                IconButton(
                  tooltip: tr('sing.resetSettings'),
                  onPressed: enabled && !s.recording
                      ? () {
                          s.resetToOriginal();
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            SnackBar(content: Text(tr('sing.resetDone'))),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.settings_backup_restore),
                ),
                const Spacer(),
                if (s.recording)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fiber_manual_record,
                          color: _recRed,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(tr('sing.recording')),
                      ],
                    ),
                  ),
                // Duet: which part to sing, chosen before recording.
                if (countdown == null && onDuet != null)
                  Padding(padding: const EdgeInsets.only(right: 8), child: _DuetButton(session: s, busy: duetBusy, enabled: !s.recording && !busy, onPick: onDuet!, battle: opponent != null)),
                // The shadow battle's opponent, chosen before recording.
                if (countdown == null && onPickOpponent != null)
                  Padding(padding: const EdgeInsets.only(right: 8), child: _BattleButton(opponent: opponent, busy: opponentBusy, onPressed: s.recording || busy || opponentBusy ? null : onPickOpponent)),
                if (countdown == null && battleVoices != null) Padding(padding: const EdgeInsets.only(right: 8), child: battleVoices),
                // The Resonance Field, cast before recording.
                if (countdown == null) Padding(padding: const EdgeInsets.only(right: 8), child: _FieldButton(session: s)),
                if (countdown != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _recRed,
                      side: const BorderSide(color: _recRed),
                    ),
                    onPressed: onCancelCountdown,
                    icon: const Icon(Icons.close),
                    label: Text('${tr('sing.cancelRecord')} ($countdown)'),
                  )
                else
                  FilledButton.icon(
                    style: s.recording
                        ? FilledButton.styleFrom(
                            backgroundColor: _recRed,
                            foregroundColor: Colors.white,
                          )
                        : null,
                    onPressed: enabled
                        ? (s.recording ? onStop : onRecord)
                        : null,
                    icon: Icon(s.recording ? Icons.stop : Icons.mic),
                    label: Text(
                      s.recording ? tr('sing.stop') : tr('sing.record'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Casts or lifts the Resonance Field before recording; lit while it is on.
class _FieldButton extends StatelessWidget {
  const _FieldButton({required this.session});
  final SingSession session;

  static const _cyan = Color(0xFF3FC8DE);

  Future<void> _toggle(BuildContext context) async {
    final s = session;
    if (s.fieldArmed) {
      await s.setFieldArmed(false);
      return;
    }
    final items = context.read<ItemService>();
    const kind = ItemKind.resonanceField;
    if (items.ownedOf(kind) > 0) {
      if (await s.setFieldArmed(true)) unawaited(ResultSfx.once(s.services.settings, 'field'));
      return;
    }
    final canBuy = items.canRedeem(kind);
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.wifi_tethering, color: _cyan, size: 36),
        title: Text(tr('items.resonanceField.name')),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(canBuy
              ? tr('field.askRedeem', {'cost': kind.cost, 'balance': items.balance})
              : tr('field.none', {'cost': kind.cost, 'balance': items.balance})),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('cancel'))),
          if (canBuy)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _cyan, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.wifi_tethering, size: 18),
              label: Text(tr('field.redeemCast', {'cost': kind.cost})),
            ),
        ],
      ),
    );
    if (go == true && await s.setFieldArmed(true, redeem: true)) unawaited(ResultSfx.once(s.services.settings, 'field'));
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final held = context.watch<ItemService>().ownedOf(ItemKind.resonanceField);
    final on = s.fieldArmed;
    // Small (an icon and how many are held), so the record button keeps
    // its room; the name and what it does are in the tooltip.
    final label = on ? '✓' : '× $held';
    return Tooltip(
      message: '${tr('items.resonanceField.name')}\n${on ? tr('field.onTip') : tr('field.tip')}',
      child: on
          ? FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _cyan, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact),
              onPressed: s.recording ? null : () => _toggle(context),
              icon: const Icon(Icons.wifi_tethering, size: 18),
              label: Text(label),
            )
          : OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: _cyan, side: BorderSide(color: _cyan.withValues(alpha: 0.6)), padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact),
              onPressed: s.recording ? null : () => _toggle(context),
              icon: const Icon(Icons.wifi_tethering, size: 18),
              label: Text(label),
            ),
    );
  }
}

const _ghost = PianoRollPainter.ghostColor;

/// Picks the duet part (A, B or the whole song) and whether the original
/// sings the other part; lit with the part while one is chosen.
class _DuetButton extends StatelessWidget {
  const _DuetButton({required this.session, required this.busy, required this.enabled, required this.onPick, this.battle = false});
  final SingSession session;

  /// In a battle the button names the part (分部 A) rather than the duet.
  final bool battle;
  final bool busy;
  final bool enabled;
  final ValueChanged<DuetPart?> onPick;

  static const _green = PianoRollPainter.duetTogether;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final part = s.duetPart;
    final icon = busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.people_alt, size: 18);
    final label = Text(part == null ? tr('duet.button') : tr(battle ? 'duet.onBattle' : 'duet.on', {'part': part == DuetPart.a ? 'A' : 'B'}));
    return PopupMenuButton<String>(
      enabled: enabled && !busy,
      tooltip: tr('duet.tip'),
      onSelected: (v) => switch (v) {
        'a' => onPick(DuetPart.a),
        'b' => onPick(DuetPart.b),
        'off' => onPick(null),
        'voice' => s.setDuetVoice(!s.duetVoice),
        _ => null,
      },
      itemBuilder: (_) => [
        PopupMenuItem(enabled: false, child: Text(tr('duet.pickTitle'), style: Theme.of(context).textTheme.labelMedium)),
        CheckedPopupMenuItem(value: 'a', checked: part == DuetPart.a, child: Text(tr('duet.singA'))),
        CheckedPopupMenuItem(value: 'b', checked: part == DuetPart.b, child: Text(tr('duet.singB'))),
        CheckedPopupMenuItem(value: 'off', checked: part == null, child: Text(tr('duet.off'))),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(value: 'voice', checked: s.duetVoice, enabled: s.hasMix, child: Tooltip(message: tr('duet.voiceTip'), child: Text(tr('duet.voice')))),
      ],
      child: IgnorePointer(
        child: part == null
            ? OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: _green, side: BorderSide(color: _green.withValues(alpha: 0.6)), padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact),
                onPressed: enabled ? () {} : null,
                icon: icon,
                label: label,
              )
            : FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1FA971), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact),
                onPressed: enabled ? () {} : null,
                icon: icon,
                label: label,
              ),
      ),
    );
  }
}

String _playerName(String player) => player.isEmpty ? tr('replays.unknownPlayer') : player;

/// Chooses the shadow battle's opponent; lit with their name while one is set.
class _BattleButton extends StatelessWidget {
  const _BattleButton({required this.opponent, required this.onPressed, this.busy = false});
  final BattleOpponent? opponent;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final o = opponent;
    final Widget icon = busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sports_kabaddi, size: 18);
    final style = (o == null ? OutlinedButton.styleFrom : FilledButton.styleFrom)(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      visualDensity: VisualDensity.compact,
    );
    return Tooltip(
      message: o == null ? tr('battle.tip') : tr('battle.onTip', {'player': _playerName(o.player), 'total': o.total.toStringAsFixed(1)}),
      child: o == null
          ? OutlinedButton.icon(
              style: style.copyWith(
                foregroundColor: const WidgetStatePropertyAll(_ghost),
                side: WidgetStatePropertyAll(BorderSide(color: _ghost.withValues(alpha: 0.6))),
              ),
              onPressed: onPressed,
              icon: icon,
              label: Text(tr('battle.button')),
            )
          : FilledButton.icon(
              style: style.copyWith(
                backgroundColor: const WidgetStatePropertyAll(Color(0xFF7C5BD6)),
                foregroundColor: const WidgetStatePropertyAll(Colors.white),
              ),
              onPressed: onPressed,
              icon: icon,
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(_playerName(o.player), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
    );
  }
}

/// The imported replays of this song to sing against. Pops a record whose
/// replay is the one chosen (null: no battle); dismissing changes nothing.
class _OpponentDialog extends StatelessWidget {
  const _OpponentDialog({required this.choices, this.current});
  final List<ImportedReplay> choices;
  final String? current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = MaterialLocalizations.of(context);
    return AlertDialog(
      icon: const Icon(Icons.sports_kabaddi, color: _ghost, size: 36),
      title: Text(tr('battle.pickTitle')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 420),
        child: choices.isEmpty
            ? Text(tr('battle.empty'))
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('battle.pickBody'), style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final r in choices)
                          ListTile(
                            selected: r.id == current,
                            selectedTileColor: _ghost.withValues(alpha: 0.12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            leading: Icon(r.id == current ? Icons.check_circle : Icons.person, color: r.id == current ? _ghost : cs.onSurfaceVariant),
                            title: Text(_playerName(r.player), maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(loc.formatShortDate(r.createdAt)),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(r.total.toStringAsFixed(1), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: rankColor(r.rank))),
                              const SizedBox(width: 8),
                              RankChip(rank: r.rank),
                            ]),
                            onTap: () => Navigator.of(context).pop((replay: r)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        if (current != null) TextButton(onPressed: () => Navigator.of(context).pop((replay: null)), child: Text(tr('battle.none'))),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr(choices.isEmpty ? 'close' : 'cancel'))),
      ],
    );
  }
}

/// The race at the top of the stage. Before recording it names the
/// opponent; while recording it compares the running in-tune figures (see
/// [RunningAccuracy]) with a tug-of-war bar.
class _BattleBoard extends StatefulWidget {
  const _BattleBoard({required this.session, required this.opponent});
  final SingSession session;
  final BattleOpponent opponent;

  @override
  State<_BattleBoard> createState() => _BattleBoardState();
}

class _BattleBoardState extends State<_BattleBoard> {
  RunningAccuracy? _mine;
  DateTime? _stamp;

  /// The singer's figure, started again with each take; in a duet, on the
  /// singer's own part and the lines sung together only.
  RunningAccuracy _mineFor(SingSession s) {
    final notes = s.judgedNotes;
    if (_mine == null || _stamp != s.recordStartedAt || _mine!.notes != notes) {
      _stamp = s.recordStartedAt;
      _mine = RunningAccuracy(notes, s.trace);
    }
    return _mine!;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final o = widget.opponent;
    final theme = Theme.of(context);
    final name = _playerName(o.player);
    return ListenableBuilder(
      listenable: Listenable.merge([s, s.position]),
      builder: (context, _) {
        final Widget body;
        if (!s.recording) {
          body = Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.sports_kabaddi, size: 16, color: _ghost),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                o.part == null ? tr('battle.vs', {'player': name}) : tr('battle.vsPart', {'player': name, 'part': o.part == DuetPart.a ? 'A' : 'B'}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(color: Colors.white),
              ),
            ),
            const SizedBox(width: 8),
            Text(o.total.toStringAsFixed(1), style: theme.textTheme.labelLarge?.copyWith(color: rankColor(o.rank), fontWeight: FontWeight.w800)),
            const SizedBox(width: 6),
            RankChip(rank: o.rank),
          ]);
        } else {
          final pos = s.position.value;
          final settle = (s.latencyCompensation + 0.35).clamp(0.35, 1.2);
          final mine = _mineFor(s).at(pos, settle: settle);
          final theirs = o.race.at(pos, settle: settle);
          final a = mine?.share, b = theirs?.share;
          String pct(double? v) => v == null ? '–' : '${(v * 100).round()}%';
          final String status;
          Color statusColor = Colors.white70;
          if (a == null || b == null) {
            status = tr('battle.waiting');
          } else {
            final d = ((a - b) * 100).round();
            if (d > 0) {
              status = tr('battle.ahead', {'d': d});
              statusColor = const Color(0xFF4CD964);
            } else if (d < 0) {
              status = tr('battle.behind', {'d': -d});
              statusColor = const Color(0xFFFF6B6B);
            } else {
              status = tr('battle.tied');
            }
          }
          // The bar: the singer's share of the two figures, half and half before any note.
          final frac = (a == null || b == null || a + b <= 0) ? 0.5 : a / (a + b);
          final numStyle = theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()]);
          final you = theme.colorScheme.primary;
          body = Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('battle.you'), style: theme.textTheme.labelMedium?.copyWith(color: Colors.white70)),
              const SizedBox(width: 6),
              SizedBox(width: 48, child: Text(pct(a), textAlign: TextAlign.right, style: numStyle?.copyWith(color: you))),
              SizedBox(
                width: 110,
                child: Text(status, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelMedium?.copyWith(color: statusColor, fontWeight: FontWeight.w700)),
              ),
              SizedBox(width: 48, child: Text(pct(b), style: numStyle?.copyWith(color: _ghost))),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 90),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelMedium?.copyWith(color: Colors.white70)),
              ),
            ]),
            const SizedBox(height: 4),
            SizedBox(
              width: 260,
              height: 6,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Row(children: [
                  Expanded(flex: (frac * 1000).round().clamp(1, 999), child: ColoredBox(color: you)),
                  Expanded(flex: 1000 - (frac * 1000).round().clamp(1, 999), child: const ColoredBox(color: _ghost)),
                ]),
              ),
            ),
          ]);
        }
        return Tooltip(
          message: s.recording ? tr('battle.liveTip') : tr('battle.ghostLegend', {'player': name}),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xCC12141B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _ghost.withValues(alpha: 0.45)),
            ),
            child: body,
          ),
        );
      },
    );
  }
}

/// Recording red: the frame, REC badge, countdown ring and stop button.
/// (The theme's error colour is a pale pink on the dark theme.)
const _recRed = Color(0xFFE5484D);

/// What the sing screen is doing, shown by the badge and the red frame.
enum _SingMode { practice, countdown, recording }

/// The mode badge left of the song title: grey "practice, not scored" or a
/// red "REC" (its dot pulses while a take is being recorded).
class _ModeBadge extends StatefulWidget {
  const _ModeBadge({required this.mode});
  final _SingMode mode;

  @override
  State<_ModeBadge> createState() => _ModeBadgeState();
}

class _ModeBadgeState extends State<_ModeBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_ModeBadge old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.mode == _SingMode.recording) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final practice = widget.mode == _SingMode.practice;
    final fg = practice ? cs.onSurfaceVariant : Colors.white;
    final text = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: fg,
      fontWeight: FontWeight.w600,
    );
    final badge = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: practice ? cs.surfaceContainerHighest : _recRed,
        borderRadius: BorderRadius.circular(999),
        border: practice ? Border.all(color: cs.outlineVariant) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: switch (widget.mode) {
          _SingMode.practice => [
            Icon(Icons.headphones, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(tr('sing.modePreview'), style: text),
          ],
          _SingMode.countdown => [
            Icon(Icons.timer_outlined, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(tr('sing.modeCountdown'), style: text),
          ],
          _SingMode.recording => [
            FadeTransition(
              opacity: Tween(begin: 1.0, end: 0.25).animate(_pulse),
              child: Icon(Icons.fiber_manual_record, size: 14, color: fg),
            ),
            const SizedBox(width: 4),
            Text('REC', style: text?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Text(tr('sing.modeRecording'), style: text),
          ],
        },
      ),
    );
    return practice
        ? Tooltip(message: tr('sing.modePreviewTip'), child: badge)
        : badge;
  }
}

/// The 3-2-1 before a take: a big number over a dimmed stage.
class _CountdownOverlay extends StatelessWidget {
  const _CountdownOverlay({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black45,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 168,
              height: 168,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black54,
                border: Border.all(color: _recRed, width: 6),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: Tween(begin: 1.6, end: 1.0).animate(a),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: Text(
                  '$count',
                  key: ValueKey(count),
                  style: const TextStyle(
                    fontSize: 96,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('sing.countdownHint'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
