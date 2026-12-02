# Duet clip

Source of `docs/media/duet.gif` and `site/assets/duet.{mp4,jpg}`: a drawn
(not recorded) 15.5 s loop showing duet mode (合唱模式). On the sing screen the
合唱 button opens its menu with 「對方由原唱演唱」 ticked, 「我唱 A 分部」 is
picked, and the lyrics get their 你 / 對方 / 合唱 tags (gold / blue / green)
while coloured bands appear over the piano roll, its notes turn the same
colours and the other part's stretches darken. While recording, your lines and the together line show your pitch line
and judgement pop-ups; the 對方 line gets neither, and no MISS. The take ends on
the results screen with the 「合唱・A 分部」 label under the score. It is a
[HyperFrames](https://hyperframes.heygen.com) project; the scene is
`compositions/duet.html` (1920x1164, twice the 960x582 of the other clips). The
song, the lyric lines and the scores are made up for the clip.

Re-render after editing (needs Node.js 22+ and FFmpeg; run from this folder):

```bash
npx --yes hyperframes@0.8.220 check
npx --yes hyperframes@0.8.220 render --quality looks --output out/duet.mp4
ffmpeg -y -i out/duet.mp4 -vf "fps=12,scale=960:582:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" ../../docs/media/duet.gif
ffmpeg -y -i out/duet.mp4 -vf "scale=960:582:flags=lanczos" -an -c:v libx264 -pix_fmt yuv420p -crf 24 -preset slow -movflags +faststart ../../site/assets/duet.mp4
ffmpeg -y -ss 10.6 -i out/duet.mp4 -frames:v 1 -vf "scale=960:582:flags=lanczos" -q:v 3 ../../site/assets/duet.jpg
```

The text uses PingFang TC and Arial Black through `local()`, so render on macOS.

In `compositions/duet.html` the roll scrolls 200 px a second from 4 s, so a note
at `left: x` crosses the playhead at `4 + (x - 500) / 200` seconds. The pop-up
times in the script and the lyric wipes follow from that; move them together.
