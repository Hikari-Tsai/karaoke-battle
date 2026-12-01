// "Export replay": saves a .zip (with the profile's name as the player) holding the
// replay JSON and the dry a cappella vocal, which someone else can import.
// For a song from a local file (which the receiver does not have) it also
// asks whether to pack the song in: including it carries a copyright
// reminder, leaving it out explains what the receiver will need.
// Accepting the challenge asks first: the receiver may also use the take on
// a stream and share a take sung against it with this one's voice. A take
// sung in a battle may take its opponent along (their voice, line and notes)
// when that opponent agreed to the same.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/song_library.dart';
import '../../state/app_services.dart';
import '../../state/battle_view.dart';
import '../../state/i18n.dart';
import '../../state/lyrics.dart';
import '../lyrics/lyrics_actions.dart' show lyricTrackLabel;
import '../widgets/error_report.dart';
import '../widgets/app_dialog.dart';

/// Base name for the exported files: `<title> <score>` without characters
/// file systems reject (and no leading or doubled dots).
String replayBaseName(String title, double? total) {
  var safe = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').replaceAll(RegExp(r'\.{2,}'), '.').replaceAll(RegExp(r'\s+'), ' ').trim();
  safe = safe.replaceFirst(RegExp(r'^[.\s]+'), '');
  final base = safe.isEmpty ? 'replay' : (safe.length > 80 ? safe.substring(0, 80).trim() : safe);
  return total == null ? base : '$base ${total.toStringAsFixed(1)}';
}

Future<void> showExportReplayDialog(BuildContext context, {required Song song, required TakeInfo take}) {
  return showDialog<void>(context: context, builder: (_) => _ExportReplayDialog(song: song, take: take));
}

/// Asks to agree to what accepting the challenge allows; true when agreed.
Future<bool> confirmAcceptChallenge(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      Widget point(IconData icon, String text) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(text)),
            ]),
          );
      return AppDialog(
        icon: const Icon(Icons.sports_kabaddi, size: 30),
        title: Text(tr('export.consentTitle')),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('export.consentBody')),
            point(Icons.mic_external_on, tr('export.consentBattle')),
            point(Icons.live_tv, tr('export.consentStream')),
            point(Icons.ios_share, tr('export.consentReshare')),
            const SizedBox(height: 12),
            Text(tr('export.consentNo'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(tr('export.consentAgree'))),
        ],
      );
    },
  );
  return ok == true;
}

/// The include-the-opponent choice of a battle take, as a tile: greyed out
/// with the reason when the opponent did not agree to sharing.
class OpponentTile extends StatelessWidget {
  const OpponentTile({super.key, required this.player, required this.consent, required this.value, required this.onChanged, this.forVideo = false});
  final String player;
  final bool consent;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool forVideo;

  @override
  Widget build(BuildContext context) {
    final name = player.isEmpty ? tr('replays.unknownPlayer') : player;
    return CheckboxListTile(
      value: consent && value,
      onChanged: consent && onChanged != null ? (v) => onChanged!(v ?? false) : null,
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(tr(forVideo ? 'export.opponentVideo' : 'export.opponent', {'player': name})),
      subtitle: Text(tr(consent ? 'export.opponentNote' : 'export.opponentNoConsent', {'player': name})),
    );
  }
}

/// Before a battle take's video: include the opponent or not. Null: cancelled.
class OpponentChoiceDialog extends StatefulWidget {
  const OpponentChoiceDialog({super.key, required this.player, required this.consent, this.forVideo = false});
  final String player;
  final bool consent;
  final bool forVideo;

  @override
  State<OpponentChoiceDialog> createState() => _OpponentChoiceDialogState();
}

class _OpponentChoiceDialogState extends State<OpponentChoiceDialog> {
  bool _include = false;

  @override
  Widget build(BuildContext context) => AppDialog(
        icon: const Icon(Icons.sports_kabaddi, size: 30),
        title: Text(tr('export.opponentTitle')),
        content: SizedBox(
          width: 440,
          child: OpponentTile(player: widget.player, consent: widget.consent, value: _include, forVideo: widget.forVideo, onChanged: (v) => setState(() => _include = v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.of(context).pop(widget.consent && _include), child: Text(tr('export.opponentNext'))),
        ],
      );
}

class _ExportReplayDialog extends StatefulWidget {
  const _ExportReplayDialog({required this.song, required this.take});
  final Song song;
  final TakeInfo take;

  @override
  State<_ExportReplayDialog> createState() => _ExportReplayDialogState();
}

class _ExportReplayDialogState extends State<_ExportReplayDialog> {
  bool _busy = false;
  String? _error;

  /// Names of the user's own subtitle tracks that go into the replay.
  List<String> _lyrics = const [];

  /// Songs from a local file: whether to pack the song in (null: not chosen yet).
  bool? _includeSong;
  bool get _localSong => widget.song.sourceType == SourceType.file;

  /// Rough size of the included song (MP3 192 kbps), in MB, when known:
  /// with the backing track when there is one, and the song alone.
  String? _songMb;
  String? _songOnlyMb;

  /// The song has a cover image, which goes with the included song.
  bool _hasCover = false;

  /// The user imported a backing track for the song: it goes with it too.
  bool _hasBacking = false;

  /// Lets the receiver sing a shadow battle against this take (off unless
  /// ticked).
  bool _acceptsChallenge = false;

  /// A battle take: the opponent's name and whether they agreed to sharing
  /// (null: not a battle), and whether to take them along (off unless ticked).
  ({String player, bool consent})? _battle;
  bool _includeOpponent = false;

  @override
  void initState() {
    super.initState();
    final services = context.read<AppServices>();
    BattleView.sharing(services, widget.take).then((b) {
      if (mounted) setState(() => _battle = b);
    });
    try {
      final f = File(services.library.files(widget.song).lyricsJson);
      final shared = f.existsSync() ? sharedLyrics(Lyrics.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>)) : null;
      _lyrics = [for (final t in shared?.tracks ?? const <LyricTrack>[]) lyricTrackLabel(t)];
    } catch (_) {}
    if (_localSong) {
      _hasCover = File(services.library.files(widget.song).coverJpg).existsSync();
      _hasBacking = services.library.files(widget.song).hasUserInst;
      var seconds = widget.song.durationSec;
      if (seconds == null) {
        // mix.wav: 44.1 kHz 32-bit float stereo, near enough for an estimate.
        final mix = File(services.library.files(widget.song).mixWav);
        if (mix.existsSync()) seconds = mix.lengthSync() / (44100 * 2 * 4);
      }
      // The song, and the backing track at the same rate.
      if (seconds != null && seconds > 0) {
        _songOnlyMb = (seconds * 192000 / 8 / 1e6).toStringAsFixed(1);
        _songMb = (seconds * 192000 / 8 / 1e6 * (_hasBacking ? 2 : 1)).toStringAsFixed(1);
      }
    }
  }

  Future<void> _export() async {
    final services = context.read<AppServices>();
    final player = services.settings.playerName.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final base = replayBaseName(widget.song.title, widget.take.total);
      final zip = await services.replays.export(
        song: widget.song,
        files: services.library.files(widget.song),
        take: widget.take,
        player: player,
        baseName: base,
        includeSong: _includeSong == true,
        acceptsChallenge: _acceptsChallenge,
        opponent: _includeOpponent && (_battle?.consent ?? false) ? await BattleView.load(services, widget.song, widget.take) : null,
      );
      final uri = await FilePicker.saveFile(
        dialogTitle: tr('export.saveTitle'),
        fileName: '$base.zip',
        bytes: zip,
        mimeType: 'application/zip',
      );
      if (!mounted) return;
      if (uri == null) {
        setState(() => _busy = false);
        return;
      }
      unawaited(services.achievements.recordEvent('share.replay'));
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(SnackBar(content: Text(tr('export.done', {'path': uri.toFilePath()}))));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasVoice = File(widget.take.wav).existsSync();
    return AppDialog(
      canClose: !_busy, // as the cancel button
      scrollable: true,
      title: Text(tr('export.title')),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('export.body'), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            _contents(theme, hasVoice),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _acceptsChallenge,
              onChanged: _busy
                  ? null
                  : (v) async {
                      // Ticking it asks to agree to what it allows first.
                      if (v == true && !await confirmAcceptChallenge(context)) return;
                      if (mounted) setState(() => _acceptsChallenge = v ?? false);
                    },
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(tr('export.acceptChallenge')),
              subtitle: Text(tr('export.acceptChallengeNote')),
            ),
            if (_battle != null)
              OpponentTile(player: _battle!.player, consent: _battle!.consent, value: _includeOpponent, onChanged: _busy ? null : (v) => setState(() => _includeOpponent = v)),
            if (_localSong) ...[
              const SizedBox(height: 12),
              _songChoice(theme),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        if (_error != null && !_busy) ReportBugButton(error: _error!, where: 'export replay'),
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(tr('cancel'))),
        FilledButton.icon(
          onPressed: _busy || (_localSong && _includeSong == null) ? null : _export,
          icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_alt),
          label: Text(tr('export.save')),
        ),
      ],
    );
  }

  /// What the .zip will hold, item by item (the song's files follow the
  /// choice below as it is made).
  Widget _contents(ThemeData theme, bool hasVoice) {
    final cs = theme.colorScheme;
    final include = _includeSong;
    Widget item(IconData icon, String text, {bool off = false}) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: off ? cs.outline : cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: off ? cs.onSurfaceVariant : null))),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('export.inZip'), style: theme.textTheme.labelLarge),
      item(Icons.data_object, tr('export.item.json')),
      hasVoice ? item(Icons.mic, tr('export.contents')) : item(Icons.mic_off, tr('export.noVoice'), off: true),
      if (_battle != null && _battle!.consent && _includeOpponent) item(Icons.sports_kabaddi, tr('export.item.opponent', {'player': _battle!.player})),
      _lyrics.isNotEmpty
          ? item(Icons.subtitles_outlined, tr('export.lyrics', {'names': _lyrics.join('、')}))
          : item(Icons.subtitles_off_outlined, tr('export.item.noLyrics'), off: true),
      if (_localSong)
        if (include == null)
          item(Icons.help_outline, tr('export.item.songPending'), off: true)
        else if (include) ...[
          item(Icons.library_music_outlined, tr('export.item.song', {'size': _songOnlyMb == null ? '' : tr('export.item.about', {'mb': _songOnlyMb!})})),
          if (_hasBacking) item(Icons.queue_music, tr('export.withBacking')),
          if (_hasCover) item(Icons.image_outlined, tr('export.withCover')),
        ] else
          item(Icons.music_off_outlined, tr('export.item.noSong'), off: true)
      else
        item(Icons.smart_display_outlined, tr('export.item.youtube'), off: true),
    ]);
  }

  /// Include the song or not, each with what it means.
  Widget _songChoice(ThemeData theme) {
    final cs = theme.colorScheme;
    final include = _includeSong;
    final note = include == null ? null : tr(include ? 'export.includeSongNote' : 'export.excludeSongNote');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer.withValues(alpha: 0.35),
        border: Border.all(color: cs.tertiary.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.warning_amber_rounded, size: 20, color: cs.tertiary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('export.localSong'), style: theme.textTheme.bodyMedium)),
          ]),
          const SizedBox(height: 4),
          RadioGroup<bool>(
            groupValue: include,
            onChanged: (v) {
              if (!_busy) setState(() => _includeSong = v);
            },
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              RadioListTile<bool>(
                value: true,
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr('export.includeSong')),
                subtitle: _songMb == null && !_hasCover && !_hasBacking
                    ? null
                    : Text([
                        if (_hasBacking || _hasCover)
                          tr('export.extras', {
                            'items': [if (_hasBacking) tr('export.withBacking'), if (_hasCover) tr('export.withCover')].join(tr('export.and')),
                          }),
                        if (_songMb != null) tr('export.songSize', {'mb': _songMb!}),
                      ].join(' · ')),
              ),
              RadioListTile<bool>(
                value: false,
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr('export.excludeSong')),
              ),
            ]),
          ),
          if (note != null)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(include! ? Icons.copyright : Icons.info_outline, size: 18, color: include ? cs.error : cs.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(child: Text(note, style: theme.textTheme.bodySmall?.copyWith(color: include ? cs.error : null))),
            ])
          else
            Text(tr('export.chooseSong'), style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}
