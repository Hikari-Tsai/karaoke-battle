// Vocal return (hear yourself through the app) and the hall reverb on the
// voice: one stage button with a panel for the sing / replay screens, and a
// settings block.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/settings.dart';
import '../../state/i18n.dart';
import 'app_dialog.dart';

const _onColor = Color(0xFFFFD60A);

/// Asks once for headphones before the first vocal return (speakers feed back).
Future<bool> confirmVocalReturn(BuildContext context) async {
  final st = context.read<AppSettings>();
  if (st.vocalReturnWarned) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AppDialog(
      icon: const Icon(Icons.headphones, size: 32),
      title: Text(tr('voiceFx.warnTitle')),
      content: SizedBox(width: 420, child: Text(tr('voiceFx.warnBody'))),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(tr('voiceFx.warnOk'))),
      ],
    ),
  );
  if (ok == true) await st.setVocalReturnWarned(true);
  return ok == true;
}

Future<void> toggleVocalReturn(BuildContext context) async {
  final st = context.read<AppSettings>();
  if (st.vocalReturn) {
    await st.setVocalReturn(false);
    return;
  }
  if (await confirmVocalReturn(context)) await st.setVocalReturn(true);
}

/// The voice button over the stage: one mic icon (yellow while the return
/// or the reverb is on) that opens a panel with the vocal return switch, the
/// reverb switch and the mix. [onPreview] gets every reverb change (instant
/// feedback); [onClosed] runs when the panel closes after a change. Replays
/// have no microphone, so [showReturn] hides the return there and the button
/// shows the reverb's wave icon instead of the mic. [onReturnGain] gets the
/// return's level while its slider moves (saved when it is let go).
class VoiceFxButton extends StatefulWidget {
  const VoiceFxButton({
    super.key,
    this.onPreview,
    this.onClosed,
    this.showReturn = true,
    this.offColor = Colors.white,
    this.onReturnGain,
  });
  final void Function(bool on, double mix)? onPreview;
  final VoidCallback? onClosed;
  final bool showReturn;
  final ValueChanged<double>? onReturnGain;

  /// Icon colour while everything is off (white over the stage).
  final Color offColor;

  @override
  State<VoiceFxButton> createState() => _VoiceFxButtonState();
}

class _VoiceFxButtonState extends State<VoiceFxButton> {
  final _controller = MenuController();
  bool _changed = false;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final active = (widget.showReturn && st.vocalReturn) || st.reverbOn;
    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(-280, 4),
      onClose: () {
        if (_changed) widget.onClosed?.call();
        _changed = false;
      },
      menuChildren: [
        _VoiceFxPanel(
          showReturn: widget.showReturn,
          onReturnGain: widget.onReturnGain,
          onReverbChanged: (on, mix) {
            _changed = true;
            widget.onPreview?.call(on, mix);
          },
        ),
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: tr(widget.showReturn ? 'voiceFx.button' : 'voiceFx.reverb'),
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
        icon: Icon(
          widget.showReturn ? (active ? Icons.mic : Icons.mic_none) : Icons.waves,
          color: active ? _onColor : widget.offColor,
        ),
      ),
    );
  }
}

class _VoiceFxPanel extends StatefulWidget {
  const _VoiceFxPanel({required this.onReverbChanged, required this.showReturn, this.onReturnGain});
  final void Function(bool on, double mix) onReverbChanged;
  final bool showReturn;
  final ValueChanged<double>? onReturnGain;

  @override
  State<_VoiceFxPanel> createState() => _VoiceFxPanelState();
}

class _VoiceFxPanelState extends State<_VoiceFxPanel> {
  late double _mix = context.read<AppSettings>().reverbMix;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    Widget row(IconData icon, String title, String? hint, bool value, ValueChanged<bool> onChanged) => Row(children: [
          Icon(icon, size: 20, color: value ? _onColor : theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: theme.textTheme.titleSmall),
              if (hint != null) Text(hint, style: muted),
            ]),
          ),
          Switch(value: value, onChanged: onChanged),
        ]);
    return SizedBox(
      width: 320,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showReturn) ...[
              row(Icons.headphones, tr('voiceFx.vocalReturn'), tr('voiceFx.returnShort'), st.vocalReturn,
                  (v) => v ? toggleVocalReturn(context) : st.setVocalReturn(false)),
              _GainSlider(value: st.vocalReturnGain, enabled: st.vocalReturn, onPreview: widget.onReturnGain, onEnd: st.setVocalReturnGain),
              const Divider(height: 20),
            ],
            row(Icons.waves, tr('voiceFx.reverb'), null, st.reverbOn, (v) {
              st.setReverbOn(v);
              widget.onReverbChanged(v, _mix);
            }),
            Row(children: [
              const SizedBox(width: 30),
              Text(tr('voiceFx.mix')),
              Expanded(
                child: Slider(
                  value: _mix,
                  onChanged: !st.reverbOn
                      ? null
                      : (v) {
                          setState(() => _mix = v);
                          widget.onReverbChanged(true, v);
                        },
                  onChangeEnd: (v) => st.setReverbMix(v),
                ),
              ),
              SizedBox(width: 48, child: Text('${(_mix * 100).round()}%', textAlign: TextAlign.end)),
            ]),
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 2),
              child: Text(
                widget.showReturn && st.reverbOn && !st.vocalReturn
                    ? '${tr('voiceFx.reverbNeedsReturn')}\n${tr('voiceFx.reverbHint')}'
                    : tr('voiceFx.reverbHint'),
                style: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A battle's voices, in one button beside the battle button: the singer's
/// (the vocal return and its level) and the opponent's, heard in a duet
/// battle ([partnerVoice]): its level and the hall reverb on it. The levels
/// are previewed through [onReturnGain] / [onPartnerGain] while a slider
/// moves and saved when it is let go; a reverb change is saved and then
/// [onPartnerReverb] mixes their voice again ([mixing] meanwhile). [locked]
/// (recording): the reverb cannot change.
class BattleVoicesButton extends StatefulWidget {
  const BattleVoicesButton({
    super.key,
    required this.partnerVoice,
    this.mixing = false,
    this.locked = false,
    this.onReturnGain,
    this.onPartnerGain,
    this.onPartnerReverb,
  });
  final bool partnerVoice, mixing, locked;
  final ValueChanged<double>? onReturnGain, onPartnerGain;
  final VoidCallback? onPartnerReverb;

  @override
  State<BattleVoicesButton> createState() => _BattleVoicesButtonState();
}

class _BattleVoicesButtonState extends State<BattleVoicesButton> {
  final _controller = MenuController();

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(0, 4),
      menuChildren: [_BattleVoicesPanel(button: widget)],
      builder: (context, controller, _) => Tooltip(
        message: tr('battleVoices.tip'),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact),
          onPressed: () => controller.isOpen ? controller.close() : controller.open(),
          icon: widget.mixing ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.tune, size: 18),
          label: Text(tr('battleVoices.button')),
        ),
      ),
    );
  }
}

class _BattleVoicesPanel extends StatefulWidget {
  const _BattleVoicesPanel({required this.button});
  final BattleVoicesButton button;

  @override
  State<_BattleVoicesPanel> createState() => _BattleVoicesPanelState();
}

class _BattleVoicesPanelState extends State<_BattleVoicesPanel> {
  double? _mix;

  @override
  Widget build(BuildContext context) {
    final b = widget.button;
    final st = context.watch<AppSettings>();
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    Widget head(IconData icon, String title, String? hint, {Widget? trailing}) => Row(children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: theme.textTheme.titleSmall),
              if (hint != null) Text(hint, style: muted),
            ]),
          ),
          ?trailing,
        ]);
    final partner = b.partnerVoice;
    final canReverb = partner && !b.locked && !b.mixing;
    final mix = _mix ?? st.partnerReverbMix;
    return SizedBox(
      width: 340,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            head(Icons.person, tr('battleVoices.mine'), st.vocalReturn ? tr('voiceFx.returnShort') : tr('battleVoices.mineOff'),
                trailing: Switch(value: st.vocalReturn, onChanged: (v) => v ? toggleVocalReturn(context) : st.setVocalReturn(false))),
            _GainSlider(value: st.vocalReturnGain, enabled: st.vocalReturn, onPreview: b.onReturnGain, onEnd: st.setVocalReturnGain),
            const Divider(height: 20),
            head(Icons.sports_kabaddi, tr('voiceFx.partnerVoice'), partner ? tr('voiceFx.partnerVoiceHint') : tr('battleVoices.noPartner')),
            _GainSlider(value: st.partnerVoiceGain, enabled: partner, onPreview: b.onPartnerGain, onEnd: st.setPartnerVoiceGain),
            Row(children: [
              const SizedBox(width: 30),
              Expanded(child: Text(tr('voiceFx.reverb'))),
              Switch(
                value: st.partnerReverbOn,
                onChanged: canReverb
                    ? (v) async {
                        await st.setPartnerReverbOn(v);
                        b.onPartnerReverb?.call();
                      }
                    : null,
              ),
            ]),
            Row(children: [
              const SizedBox(width: 30),
              Text(tr('voiceFx.mix')),
              Expanded(
                child: Slider(
                  value: mix,
                  onChanged: canReverb && st.partnerReverbOn ? (v) => setState(() => _mix = v) : null,
                  onChangeEnd: (v) async {
                    await st.setPartnerReverbMix(v);
                    if (mounted) setState(() => _mix = null);
                    b.onPartnerReverb?.call();
                  },
                ),
              ),
              SizedBox(width: 48, child: Text('${(mix * 100).round()}%', textAlign: TextAlign.end)),
            ]),
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 2),
              child: Text(b.mixing ? tr('battleVoices.mixing') : (b.locked ? tr('battleVoices.reverbLocked') : tr('battleVoices.reverbHint')), style: muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// A voice level, 0 to 200 %: [onPreview] while it moves, [onEnd] (to save)
/// when it is let go.
class _GainSlider extends StatefulWidget {
  const _GainSlider({required this.value, required this.enabled, required this.onEnd, this.onPreview});
  final double value;
  final bool enabled;
  final Future<void> Function(double) onEnd;
  final ValueChanged<double>? onPreview;

  @override
  State<_GainSlider> createState() => _GainSliderState();
}

class _GainSliderState extends State<_GainSlider> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final v = _drag ?? widget.value;
    return Row(children: [
      const SizedBox(width: 30),
      Text(tr('voiceFx.level')),
      Expanded(
        child: Slider(
          value: v.clamp(0.0, 2.0),
          max: 2,
          divisions: 40,
          onChanged: widget.enabled
              ? (x) {
                  setState(() => _drag = x);
                  widget.onPreview?.call(x);
                }
              : null,
          onChangeEnd: (x) async {
            await widget.onEnd(x);
            if (mounted) setState(() => _drag = null);
          },
        ),
      ),
      SizedBox(width: 48, child: Text('${(v * 100).round()}%', textAlign: TextAlign.end)),
    ]);
  }
}

/// Settings block: vocal return switch, reverb switch and mix.
class VoiceFxSettings extends StatelessWidget {
  const VoiceFxSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.headphones),
          title: Text(tr('voiceFx.vocalReturn')),
          subtitle: Text(tr('voiceFx.vocalReturnHint')),
          value: st.vocalReturn,
          onChanged: (v) => v ? toggleVocalReturn(context) : st.setVocalReturn(false),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.waves),
          title: Text(tr('voiceFx.reverb')),
          subtitle: Text(tr('voiceFx.reverbHint')),
          value: st.reverbOn,
          onChanged: st.setReverbOn,
        ),
        Row(children: [
          const SizedBox(width: 40),
          Text(tr('voiceFx.mix')),
          Expanded(child: _MixSlider(enabled: st.reverbOn)),
        ]),
        Text(tr('voiceFx.credit'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class _MixSlider extends StatefulWidget {
  const _MixSlider({required this.enabled});
  final bool enabled;

  @override
  State<_MixSlider> createState() => _MixSliderState();
}

class _MixSliderState extends State<_MixSlider> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final v = _drag ?? st.reverbMix;
    return Row(children: [
      Expanded(
        child: Slider(
          value: v,
          onChanged: widget.enabled ? (x) => setState(() => _drag = x) : null,
          onChangeEnd: (x) {
            st.setReverbMix(x);
            setState(() => _drag = null);
          },
        ),
      ),
      SizedBox(width: 44, child: Text('${(v * 100).round()}%', textAlign: TextAlign.end)),
    ]);
  }
}
