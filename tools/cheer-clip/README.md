# Cheer clip

Source of `docs/media/cheer.gif` and `site/assets/cheer.{mp4,jpg}`: a drawn
(not recorded) 15 s loop showing 觀眾應援 (viewer cheers). 直播工具 is in
直播模式 with 觀眾應援 on and 綠界, 歐付寶 and YouTube connected. A YouTube Super
Chat of US$15.00 (NT$489) plays the full-screen cheer celebration: the last
song's score counts from 88.6 A to 91.6 S, with 應援 +3 分 and 點數 +48. Back on the
page, the row counts up with its 應援 +3 badge, and the OBS setlist page (半透明
style, 大 text, drawn as a 480x720 browser source) flashes the row, pops its
badge and counts up. It is a [HyperFrames](https://hyperframes.heygen.com)
project; the scene is `compositions/cheer.html` (1920x1164, twice the 960x582 of
the other clips). The viewer, songs, artists and scores are made up for the clip.

Re-render after editing (needs Node.js 22+ and FFmpeg; run from this folder):

```bash
npx --yes hyperframes@0.8.220 check
npx --yes hyperframes@0.8.220 render --quality looks --output out/cheer.mp4
ffmpeg -y -i out/cheer.mp4 -vf "fps=12,scale=960:582:flags=lanczos,split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" ../../docs/media/cheer.gif
ffmpeg -y -i out/cheer.mp4 -vf "scale=960:582:flags=lanczos" -an -c:v libx264 -pix_fmt yuv420p -crf 24 -preset slow -movflags +faststart ../../site/assets/cheer.mp4
ffmpeg -y -ss 6.0 -i out/cheer.mp4 -frames:v 1 -vf "scale=960:582:flags=lanczos" -q:v 3 ../../site/assets/cheer.jpg
```

The GIF uses 96 colours, not 128 like the other clips, to stay under 4 MB (the
spinning rays behind the celebration change most of the frame).

The text uses PingFang TC, Arial Black and Helvetica Neue through `local()`, so
render on macOS. `assets/app_icon.png` is a copy of the app's icon.

In `compositions/cheer.html` the counts, ranks and the celebration's burst are
drawn from one clock tween (`render(t)`); the times of the story are the `T_*`
constants at the top of the script. The burst is the app's
`CelebrationBurstPainter` at 1.33x.
