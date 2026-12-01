// A small picture of the OBS setlist page (setlist_overlay_page.dart) with
// sample songs, drawn as the page draws itself (its colours, sizes and
// layout at 480×720, scaled down), so the options in the setlist dialog
// show what they do as they are picked.
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../scoring/models.dart';
import '../../state/i18n.dart';

/// The page's options, as in its URL query.
class SetlistPreview extends StatelessWidget {
  const SetlistPreview({super.key, required this.max, required this.newestFirst, required this.theme, required this.scale, required this.scores, required this.range, this.width = 200});

  /// Last N songs (0: all).
  final int max;
  final bool newestFirst;

  /// glass | dark | light (as the page's ?theme=).
  final String theme;
  final double scale;
  final bool scores;
  final String range;
  final double width;

  static const _titles = ['夜に駆ける', '晴天', '小幸運', 'Lemon', '告白氣球', '怪物', '孤勇者', '青花瓷', 'アイドル', '若把你', '稻香', '演員'];
  static const _scores = [86.4, 91.2, 78.9, 95.6, 88.0, 97.3, 84.1, 92.8, 99.1, 89.5, 93.7, 96.2];

  static const _rankColors = {'SSS': Color(0xFFFFD60A), 'SS': Color(0xFFBF5AF2), 'S': Color(0xFFFF375F), 'A': Color(0xFFFF9F0A), 'B': Color(0xFF30D158), 'C': Color(0xFF64D2FF)};
  static Color _rc(String r) => _rankColors[r] ?? const Color(0xFF9A9FA8);
  static const _accent = Color(0xFFB388FF);
  static const _pink = Color(0xFFFF4F8B);

  @override
  Widget build(BuildContext context) {
    final light = theme == 'light';
    final panel = switch (theme) {
      'dark' => const Color(0xFF141022),
      'light' => const Color(0xEBFFFFFF),
      _ => const Color(0xB8120E20),
    };
    final text = light ? const Color(0xFF1B1630) : const Color(0xFFF4F1FF);
    final sub = light ? const Color(0xFF5D5675) : const Color(0xFFB9B2D6);
    final line = light ? const Color(0x14000000) : const Color(0x14FFFFFF);
    final rowBg = light ? const Color(0x0A000000) : const Color(0x0DFFFFFF);
    final fs = 16 * scale;

    // Sample songs: the last one has a viewer cheer.
    final all = [
      for (var i = 0; i < _titles.length; i++)
        (n: i + 1, title: _titles[i], time: '20:${(i * 4 + 2).toString().padLeft(2, '0')}', score: _scores[i], cheer: i == _titles.length - 1 ? 2 : 0),
    ];
    var songs = max > 0 && max < all.length ? all.sublist(all.length - max) : all;
    if (newestFirst) songs = songs.reversed.toList();

    Widget row(({int n, String title, String time, double score, int cheer}) s) {
      final latest = s.n == all.length;
      final rank = rankForTotal(s.score);
      final rc = _rc(rank);
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: rowBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.transparent)),
        child: Row(children: [
          Container(
            width: fs * 0.85 * 1.9,
            height: fs * 0.85 * 1.9,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: latest ? null : const Color(0x14FFFFFF),
              gradient: latest ? const LinearGradient(colors: [_accent, _pink], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
            ),
            child: Text('${s.n}', style: TextStyle(fontSize: fs * 0.85, fontWeight: FontWeight.w900, color: latest ? Colors.white : sub)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: fs * 1.02, fontWeight: FontWeight.w800, color: text)),
              const SizedBox(height: 2),
              Text('${s.time} · Demo', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: fs * 0.74, color: sub)),
            ]),
          ),
          if (s.cheer > 0) ...[
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(colors: [Color(0xFFFF7AA8), _pink], begin: Alignment.topLeft, end: Alignment.bottomRight),
                boxShadow: [BoxShadow(color: _pink.withValues(alpha: 0.5), blurRadius: 12)],
              ),
              child: Text(tr('setlist.overlay.cheer', {'n': s.cheer}), style: TextStyle(fontSize: fs * 0.72, fontWeight: FontWeight.w900, color: Colors.white)),
            ),
          ],
          if (scores) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: fs * 1.3 * 3.2),
              child: Text(s.score.toStringAsFixed(1),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: fs * 1.3, fontWeight: FontWeight.w900, color: rc, fontFeatures: const [FontFeature.tabularFigures()], shadows: [Shadow(color: rc, blurRadius: 14)])),
            ),
            const SizedBox(width: 8),
            Container(
              constraints: BoxConstraints(minWidth: fs * 0.78 * 2.6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                color: rank == 'SSS' ? null : rc,
                gradient: rank == 'SSS' ? const LinearGradient(colors: [Color(0xFFFFF3A6), Color(0xFFFFD60A), Color(0xFFFFB300)], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
              ),
              child: Text(rank, textAlign: TextAlign.center, style: TextStyle(fontSize: fs * 0.78, fontWeight: FontWeight.w900, color: const Color(0xFF141022))),
            ),
          ],
        ]),
      );
    }

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(children: [
        Container(
          width: fs * 1.05 * 2.2,
          height: fs * 1.05 * 2.2,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(colors: [_accent, _pink], begin: Alignment.topLeft, end: Alignment.bottomRight),
            boxShadow: [BoxShadow(color: _pink.withValues(alpha: 0.45), blurRadius: 18)],
          ),
          child: Text('🎤', style: TextStyle(fontSize: fs * 1.05)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => LinearGradient(colors: light ? const [Color(0xFF4A2D8F), Color(0xFFC2185B)] : const [Colors.white, Color(0xFFFFD6E5), Color(0xFFD9C6FF)]).createShader(r),
              child: Text(tr('setlist.overlay.title'), maxLines: 1, style: TextStyle(fontSize: fs * 1.25, fontWeight: FontWeight.w900, letterSpacing: fs * 1.25 * 0.04, color: Colors.white)),
            ),
            const SizedBox(height: 2),
            Text(range, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: fs * 0.78, color: sub)),
          ]),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: _accent.withValues(alpha: 0.18),
            border: Border.all(color: _accent.withValues(alpha: 0.45)),
          ),
          child: Text(tr('setlist.overlay.songs', {'n': all.length}), style: TextStyle(fontSize: fs * 1.05, fontWeight: FontWeight.w900, color: text)),
        ),
      ]),
    );

    Widget panelBox = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: line),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 50, offset: Offset(0, 18))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        header,
        Container(height: 2, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Colors.transparent, _accent, _pink, Colors.transparent]))),
        Flexible(
          child: SingleChildScrollView(
            // Oldest first: the page keeps the latest (bottom) in view.
            reverse: !newestFirst,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
            child: Column(children: [for (final s in songs) row(s)]),
          ),
        ),
      ]),
    );
    if (theme == 'glass') {
      panelBox = ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: panelBox),
      );
    }

    // The page at OBS's suggested 480×720, over a stand-in for the stream.
    final page = SizedBox(
      width: 480,
      height: 720,
      child: Stack(children: [
        const Positioned.fill(child: _StreamBackdrop()),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Align(alignment: Alignment.topCenter, child: panelBox),
          ),
        ),
      ]),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: width,
        height: width * 1.5,
        child: FittedBox(child: MediaQuery.withNoTextScaling(child: page)),
      ),
    );
  }
}

/// Something like a stream behind the page, so the glass and light styles
/// show what they do.
class _StreamBackdrop extends StatelessWidget {
  const _StreamBackdrop();

  @override
  Widget build(BuildContext context) {
    Widget blob(Alignment a, double size, Color c) => Align(
          alignment: a,
          child: Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)]))),
        );
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2B3A67), Color(0xFF5B3A75), Color(0xFF1F6F78)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Stack(children: [
        blob(const Alignment(-0.9, -0.6), 360, const Color(0x99FFB347)),
        blob(const Alignment(0.9, 0.2), 420, const Color(0x8848C6EF)),
        blob(const Alignment(-0.4, 0.9), 380, const Color(0x88FF6FA8)),
      ]),
    );
  }
}
