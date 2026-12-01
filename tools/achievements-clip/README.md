# Achievements clip

Source of `docs/media/achievements.gif` and `site/assets/achievements.{mp4,jpg}`: a
drawn (not recorded) 13.6 s loop of the profile page and the achievements. The
singing avatar bobs to the beat with its best-rank sticker popping on and the
library overview counting up; the page scrolls down to 成就, where the 成就統計
card counts up and the 累積 cards (three-card tier decks) come in; then the
full-screen unlock for 每日一曲 (gold, +200 點) and the secret one for 夜貓子
(padlock, flash, orange 隱藏成就解鎖！, +50 點), and the page again with the new
gold card. It is a [HyperFrames](https://hyperframes.heygen.com) project; the scene
is `compositions/achievements.html` (1920x1164, twice the 960x582 of the other
clips). The name, the numbers, the ID and the dates are made up for the clip.

The avatar is the app's own male art (`app/assets/avatars/svg/full_badge/male.svg`,
split into layers and moved the way `singing_avatar.dart` moves it); the look
picker uses the PNGs from `app/assets/avatars/png/head_badge`. The celebration's
rays, rings, confetti and sparks are drawn on a canvas with the numbers from
`achievement_celebration.dart`. Icons come from Flutter's Material Icons font
(`assets/fonts`, copied from the Flutter SDK with its licence).

Re-render after editing (needs Node.js 22+ and FFmpeg; run from this folder):

```bash
npx hyperframes check
npx hyperframes render --quality looks --output out/achievements.mp4
ffmpeg -y -i out/achievements.mp4 -vf "fps=10,scale=960:582:flags=lanczos,split[a][b];[a]palettegen=max_colors=48:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" ../../docs/media/achievements.gif
ffmpeg -y -i out/achievements.mp4 -vf "scale=960:582:flags=lanczos" -an -c:v libx264 -pix_fmt yuv420p -crf 24 -preset slow -movflags +faststart ../../site/assets/achievements.mp4
ffmpeg -y -ss 7.2 -i out/achievements.mp4 -frames:v 1 -vf "scale=960:582:flags=lanczos" -q:v 3 ../../site/assets/achievements.jpg
```

The GIF is 10 fps and 48 colours (not 12 and 128 like the others): the turning
rays and the confetti change most of the frame, and at 12 fps it comes out over
4 MB.

The text uses PingFang TC and Arial Black through `local()`, so render on macOS.
`check` reports contrast errors for the white icons on the bronze, silver and gold
medals and for the page dimmed behind the celebration; both are how the app looks.
