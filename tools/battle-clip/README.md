# Battle clip

Source of `docs/media/battle.gif` and `site/assets/battle.{mp4,jpg}`: a drawn
(not recorded) 16 s loop showing a battle against a friend's replay: on the
Replays / Battles page the Battle button is greyed out on a replay exported without
"Accept challenges" and lit on one that accepts them; the sing screen records
with the friend's light blue pitch line beside your own and the battle board
comparing both in-tune figures with its tug-of-war bar; the results show the
battle result card (win, the difference, the six sub-scores side by side, the
higher side lit) and the Rematch button. It is a
[HyperFrames](https://hyperframes.heygen.com) project; the scene is
`compositions/battle.html` (1920x1164, twice the 960x582 of the other clips). The
players, songs, lines and scores are made up for the clip.

Re-render after editing (needs Node.js 22+ and FFmpeg; run from this folder):

```bash
npx hyperframes check
npx hyperframes render --quality looks --output out/battle.mp4
ffmpeg -y -i out/battle.mp4 -vf "fps=12,scale=960:582:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" ../../docs/media/battle.gif
ffmpeg -y -i out/battle.mp4 -vf "scale=960:582:flags=lanczos" -an -c:v libx264 -pix_fmt yuv420p -crf 24 -preset slow -movflags +faststart ../../site/assets/battle.mp4
ffmpeg -y -ss 9.6 -i out/battle.mp4 -frames:v 1 -vf "scale=960:582:flags=lanczos" -q:v 3 ../../site/assets/battle.jpg
```

The text uses PingFang TC and Arial Black through `local()`, so render on macOS.

In `compositions/battle.html` the sing roll scrolls 200 px a second from 4.8 s,
so a note at `left: x` reaches the playhead (x = 500) at `4.8 + (x - 500) / 200`
seconds. The two pitch lines, the green in-tune fills and the `DOTS` table (where
each line crosses the playhead) were computed from the note list; move them
together. The race figures are the `RACE` table in the script.
