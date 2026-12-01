# Items clip

Source of `docs/media/items.gif` and `site/assets/items.{mp4,jpg}`: a drawn
(not recorded) 16 s loop showing the item system in three steps: 我的背包 on the
profile (the 道具點數 wallet counting up, 我的道具 with 修音魔杖 × 5, 共鳴結界 × 2 and
弱點眼鏡 × 1, the 道具商店 below, and the 每日5:00補充基礎道具 tooltip), casting the
共鳴結界 on the sing screen before recording (a cyan halo appears around every
note), and the 修音魔杖 on the results page (the 弱點眼鏡's 「魔杖 +分」 column,
three notes ticked, 「使用魔杖 × 3」, the confirm dialog with the estimate 88.6 →
91.4 and A → S, then the notes turning gold, the total counting up to 91.4 S and
the 原始分數 line). It is a [HyperFrames](https://hyperframes.heygen.com) project;
the scene is `compositions/items.html` (1920x1164, twice the 960x582 of the other
clips). The song, lyrics, notes, points and scores are made up for the clip.

Re-render after editing (needs Node.js 22+ and FFmpeg; run from this folder):

```bash
npx --yes hyperframes@0.8.220 check
npx --yes hyperframes@0.8.220 render --quality looks --output out/items.mp4
ffmpeg -y -i out/items.mp4 -vf "fps=12,scale=960:582:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" ../../docs/media/items.gif
ffmpeg -y -i out/items.mp4 -vf "scale=960:582:flags=lanczos" -an -c:v libx264 -pix_fmt yuv420p -crf 24 -preset slow -movflags +faststart ../../site/assets/items.mp4
ffmpeg -y -ss 14.6 -i out/items.mp4 -frames:v 1 -vf "scale=960:582:flags=lanczos" -q:v 3 ../../site/assets/items.jpg
```

The text uses PingFang TC through `local()`, so render on macOS.

The wallet, backpack and shop drawings follow `WalletPainter`, `BackpackPainter`
and `ShopPainter` in `app/lib/ui/profile/items_view.dart`, and the glasses follow
`GlassesPainter`; the item colours are `itemShades` there. The estimate in the
dialog is the sum of the three ticked notes' 「魔杖 +分」 (1.12 + 0.94 + 0.78), so
change them together; S starts at 91 and A at 86.
