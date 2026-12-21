<p align="center">
  <img src="docs/icon.png" width="160" alt="Karaoke Battle">
</p>

<h1 align="center">Karaoke Battle</h1>

<p align="center">
  <a href="#download"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/Download-macOS%20%7C%20Windows-2EA44F?style=for-the-badge"><img src="https://img.shields.io/badge/Download-macOS%20%7C%20Windows-2EA44F?style=for-the-badge" height="36" alt="Download"></picture></a>
  <br>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest"><img src="https://img.shields.io/github/v/release/Hikari-Tsai/karaoke-battle?label=latest%20release" alt="Latest release"></a>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases"><img src="https://img.shields.io/github/downloads/Hikari-Tsai/karaoke-battle/total?label=downloads" alt="Total downloads"></a>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/actions/workflows/build.yml"><img src="https://github.com/Hikari-Tsai/karaoke-battle/actions/workflows/build.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
</p>

<p align="center"><a href="README.md">中文</a> · <b>English</b> · <a href="README.ja.md">日本語</a></p>

A karaoke scoring system that runs on your own machine. Paste a YouTube link or drop in an audio or video file, and the app
performs vocal separation, melody transcription and reference pitch extraction locally on your machine. While you
sing, a scrolling piano roll shows the reference melody alongside your live F0 curve; when you finish, you get
quantitative scores for pitch, rhythm, stability, vibrato, expression and long tone.

<p align="center"><img src="docs/media/guide.gif" width="720" alt="Singing with the guide vocal: reference melody and live pitch curve on the scrolling piano roll"></p>

<p align="center"><sub>Demo song: 多帕 Topa, "冬天．我們不說再見"</sub></p>

* macOS (Universal, Apple Silicon + Intel) and Windows x64; a Flutter desktop app with a native C++ engine.
* All models are downloaded from Hugging Face `aaatmy/*` on first run and verified with SHA-256; the installer does not bundle any models. Every launch checks that the models are complete; anything missing or damaged has to be downloaded again before the library opens.
* On Windows, CUDA is the primary acceleration path (detected automatically; if anything is missing, the app prompts you to install the driver and downloads the CUDA runtime),
  with DirectML and CPU as fallbacks. macOS uses the CPU (some models try CoreML). Fallbacks do not affect scoring accuracy, only song preparation speed.

## Download

<p align="center">
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest/download/KaraokeBattle-macos-universal.dmg"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/macOS-Apple%20Silicon%20%2B%20Intel-F2F2F2?style=for-the-badge&logo=apple&logoColor=black&labelColor=D9D9D9"><img src="https://img.shields.io/badge/macOS-Apple%20Silicon%20%2B%20Intel-000000?style=for-the-badge&logo=apple&logoColor=white&labelColor=1F1F1F" height="44" alt="Download for macOS (Apple Silicon + Intel)"></picture></a>
  &nbsp;
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest/download/KaraokeBattle-windows-x64.zip"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4?style=for-the-badge&labelColor=005A9E&logo=data:image/svg%2bxml;base64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0id2hpdGUiPjxwYXRoIGQ9Ik0wIDBoMTEuMnYxMS4ySDB6TTEyLjggMEgyNHYxMS4ySDEyLjh6TTAgMTIuOGgxMS4yVjI0SDB6TTEyLjggMTIuOEgyNFYyNEgxMi44eiIvPjwvc3ZnPg=="><img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4?style=for-the-badge&labelColor=005A9E&logo=data:image/svg%2bxml;base64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0id2hpdGUiPjxwYXRoIGQ9Ik0wIDBoMTEuMnYxMS4ySDB6TTEyLjggMEgyNHYxMS4ySDEyLjh6TTAgMTIuOGgxMS4yVjI0SDB6TTEyLjggMTIuOEgyNFYyNEgxMi44eiIvPjwvc3ZnPg==" height="44" alt="Download for Windows (10 / 11 x64)"></picture></a>
</p>

<p align="center">Free and open source (MIT) · <a href="docs/INSTALL.md">Installation guide</a> · <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases">All versions and release notes</a> · <a href="docs/PRIVACY.en.md">Privacy policy</a></p>

<p align="center"><sub>macOS: open the DMG and drag the app to Applications; the first time, right-click the app and choose Open.<br>Windows: unzip and run <code>karaoke_battle.exe</code>. The models (about 500 MB) download on first launch.</sub></p>

## Features

Every clip below was recorded from the running app (demo song: "Swansong" by Josh Woodward, CC BY). The GIFs have no sound.

### Turn any song into karaoke

Paste a YouTube link or drop in a media file. In the background the app separates the vocals, builds the accompaniment, and transcribes the melody notes and reference pitch; when it is done you can sing. You can queue several songs at once.

<p align="center"><img src="docs/media/add-song.gif" width="720" alt="Pasting a YouTube link prepares the song in the background"></p>

### See exactly which notes went off

A scrolling piano roll shows every note of the original singer, and your pitch is drawn live on top of it: green is on pitch, yellow is close, red is off, readable at a glance. Each note also pops a rhythm-game PERFECT / GREAT / GOOD / MISS judgement as you sing it (the star button at the top right turns them off).

<p align="center"><img src="docs/media/sing.gif" width="720" alt="Singing screen: scrolling piano roll, live pitch line, judgements and lyrics"></p>

### AI range keyboard and one-click key change

A piano keyboard on the dashboard fills in the song's range right on the keys, next to the comfortable male and female ranges, and tells you whom the key suits and whether it is too high or too low. Before you record, sing a few notes into the mic: every note you can hold leaves an orange dot, so your own range sits right next to the song's. "One-click key" moves the backing, the notes and the keyboard into a male, a female or your own range. While you record, the keyboard lights the score's note (blue) and the note you sing (orange).

<p align="center"><img src="docs/media/voice-range.gif" width="720" alt="Range keyboard: the song's range next to the comfortable male and female ranges, a sung scale that finds your own range, then One-click key moves the song into it"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Key shift and vocal return

Key moves the accompaniment and the reference notes together (it is locked while you record: one take, one key). The vocal return at the top right sends your voice to the headphones along with the music (and to the stream when OBS captures the app's audio), with an optional hall reverb.

<p align="center"><img src="docs/media/key-voice.gif" width="720" alt="The key buttons move the accompaniment and the notes together; the vocal return sends your voice and the music to the headphones; hall reverb with its mix"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Scores and share cards

Right after you sing you get a 0–100 score, a rank from D to SSS and six sub-scores: staying in tune and on the beat gets you around 80, an S (91+) takes steady pitch and rhythm throughout, and wrong words cost nothing. One click turns it into a share card for X, Instagram or Threads. The ⓘ next to each sub-score explains how it is scored, with tips to improve. You can also export a 1080p video of your take: the music video behind the scrolling notes, your pitch line, lyrics and judgements, ending on your score. Every take stays in the library, with your best score on top.

<p align="center"><img src="docs/media/results.gif" width="720" alt="The total score, rank and six sub-scores after a take, then the share card and the exported 1080p performance video"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Rhythm-game style judgements

While you sing and in the replay, PERFECT / GREAT / GOOD / MISS judgements pop up at the playhead, rhythm-game style. While you sing they judge timing only, so they pop up the moment you come in, tagged FAST / LATE; in the replay they weigh timing and pitch together and add HIGH / LOW, so you can see at a glance whether a note was early, late, sharp or flat. Export a replay as a zip (the score data plus your vocal recording) and send it to a friend; they import it and watch your take. In the replay you can switch the reverb and its mix live, and the MIX slider balances your voice against the music.

<p align="center"><img src="docs/media/replay.gif" width="720" alt="Replay with PERFECT, GREAT, GOOD and MISS judgements on the playhead, FAST / LATE and HIGH / LOW tags showing whether the timing or the pitch was off, then switching the reverb and moving MIX live"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Duet mode

On the sing screen, press "Duet" next to the record button and choose "I sing part A" or "I sing part B". The app splits the song from its lyrics and their timing with the [Duet Arranger](https://huggingface.co/aaatmy/duet-arranger) model: it judges which lines are sung together and where the singer changes, then keeps both parts about as long, no turn too short, and the changes at pauses (downloaded the first time, about 650 KB). Each lyric line is tagged "You" (gold), "Partner" (blue) or "Together" (green), a band in the same colours runs above the piano roll, and the partner's stretches are darkened. With "The original sings the other part" ticked, the original song plays on the partner's lines, so you sing a duet with the original singer. Only your lines and the together lines are judged and scored, so the partner's lines never show a MISS; the results page is labelled "Duet · part A".

<p align="center"><img src="docs/media/duet.gif" width="720" alt="Pressing Duet and choosing I sing part A: the lyrics get gold You, blue Partner and green Together tags, a band appears over the piano roll, the notes take the same colours and the partner's stretch darkens; while recording only your lines and the together line show judgements, and the results page is labelled Duet · part A"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Battles

Sing against a replay a friend sent you: press "Battle" on its card on the Replays / Battles page. The opponent's pitch runs along the piano roll as a light blue line, moved to your key; the battle board above the roll compares your in-tune percentages live, shows who is ahead and by how much, and swings a tug-of-war bar. After you sing, the results page adds a battle result card: the final totals decide the win, loss or draw, the six sub-scores sit side by side, and "Rematch" starts the next round. You can only battle a replay whose owner ticked "Accept challenges" when exporting it; in duet mode the opponent sings the other part.

<p align="center"><img src="docs/media/battle.gif" width="720" alt="Pressing Battle on a friend's replay on the Replays / Battles page; while recording your pitch line and the opponent's light blue line run on the same piano roll, the battle board shows who is ahead with a tug-of-war bar, and the battle result card shows the win, 91.2 : 88.6 and the six sub-scores side by side"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Items

Achievements, the daily login bonus and viewer cheers on stream all earn item points, which you redeem for items under "My bag" on your profile; the basic items are also topped up free every day at 05:00.

* **Tuning Wand** (topped up to 5 a day): on the results page, tick the notes that went wrong and press "Use wand"; you see the estimated score and rank change before you confirm. The tuned notes turn gold and glow, their pitch and timing become perfect and the take is rescored. The original score is kept and you can reset it.
* **Resonance Field** (topped up to 2 a day): cast it before you record, and the pitch range and the timing windows of that take are twice as wide; every note gets a cyan halo.
* **Weakness Glasses** (permanent): the note analysis gets a "Wand +" column that shows which notes are worth tuning.

<p align="center"><img src="docs/media/items.gif" width="720" alt="My bag shows the item points and the Tuning Wand, Resonance Field and Weakness Glasses; on the sing screen the Resonance Field puts a cyan halo around every note; on the results page three notes are picked for the wand, the estimate shows 88.6 → 91.4 and A → S, and the notes turn gold"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Viewer cheers and the OBS setlist

Turn on "Viewer cheers" on the Live tools page and connect ECPay, O'Pay or a YouTube live stream (it reads Super Chats with no API key; the first time, you type a code in the chat from your own channel). When a viewer donates, the last song you sang gains 1 point for every full NT$150: a full-screen cheer animation counts the score up, the rank updates and the song is tagged "Cheers +N"; you also earn item points. Add a Browser source in OBS with the setlist web page's address, and today's songs, scores and cheer effects show on your stream. While a streaming app is running, addresses and file paths on screen are masked automatically.

<p align="center"><img src="docs/media/cheer.gif" width="720" alt="The Live tools page receives a NT$489 YouTube Super Chat; a full-screen cheer animation raises the last song from 88.6 A to 91.6 S, and the page and the OBS setlist web page both show Cheers +3"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Achievements and profile

"Profile" at the top of the sidebar has a chibi avatar that sings along to the beat, with a sticker of your best rank. Below it, the achievements come in categories such as Getting started, Totals, Skill, Ranks, Live, Battles and Secret, most with bronze, silver and gold tiers. Each unlock plays a full-screen animation, and secret achievements show only "???" until you earn them. The points you earn buy items.

<p align="center"><img src="docs/media/achievements.gif" width="720" alt="The profile page: a singing chibi avatar with an SS rank sticker, the achievement stats and the bronze, silver and gold card decks, then a full-screen gold unlock of Daily singer and a secret unlock of Night owl"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### AI singing tips

Press "AI singing tips" on the results screen and the app writes this take up as a Markdown file: pitch and timing for every lyric line, how the high and low notes went, the long notes, and how it compares with your earlier takes, together with instructions for the AI. Download or copy it and paste it into an AI assistant (a large language model) such as Claude, ChatGPT or Gemini to get singing advice and exercises that quote the lyric line and the time. Or enter your own Claude or OpenAI API key in Settings and press "Ask AI" to see the advice right in the app; if no key is saved yet, the app takes you to enter one and then carries on. The file holds only scoring data and lyrics, no recording, and the app sends it nowhere unless you press "Ask AI". Using an AI spends a small number of your LLM tokens.

<p align="center"><img src="docs/media/ai-advice.gif" width="720" alt="Pressing AI singing tips downloads the analysis file; pasted into an AI assistant, it returns three pieces of advice that quote the lyric line and time"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Fix notes by hand

Press "Edit notes" and drag a note up or down to fix it. While you drag, a sine tone plays the new pitch (not audible in the GIF). You can restore the original transcription at any time.

<p align="center"><img src="docs/media/edit-notes.gif" width="720" alt="Pressing Edit notes, dragging a wrongly transcribed note onto the pitch of the original vocal, then restoring the automatic transcription"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

### Import and edit lyrics

When the YouTube video has subtitles they become the lyrics, shown in a rounded typeface (jf open huninn) that reads well in Chinese, Japanese kana and English. When it has none, or the song is a local file, the app asks what to do:

* **Import a subtitle file**: SRT, VTT or LRC.
* **Paste lyrics (AI alignment)**: paste the whole song and it is timed automatically, by default from the notes found when the song was prepared (done in seconds), or with "AI listening", which hears the words first.
* **Generate lyrics with AI**: OpenAI Whisper speech recognition, which detects the sung language or takes the one you pick. The model is only downloaded when first used, after asking (about 6.2 GB on Windows, where it runs on the GPU; the 1.8 GB int8 build on Mac, where it runs on the CPU).
* **Type them in**.

<p align="center"><img src="docs/media/lyrics.gif" width="720" alt="The four lyric sources for a song without subtitles: import a subtitle file, paste the lyrics, generate them with AI, or type them in; pasted lyrics are timed from the notes and colour in word by word during playback"></p>

<p align="center"><sub>This clip is an illustration, not a recording of the app.</sub></p>

The lyrics button in Preview offers the same choices and moves the lyrics earlier or later with ◀ ▶ (double arrows: 0.5 s). "Edit lyrics…" in a song's menu edits the text and times line by line: press Enter as each line starts while the song plays, shift everything at once, split or merge lines, and export to SRT or LRC. The original YouTube subtitles are kept, so you can switch back at any time.

<p align="center"><img src="docs/media/lyrics-editor.gif" width="720" alt="The lyrics editor: pressing Enter on each line while the song plays, then exporting to SRT or LRC"></p>

### Hot songs

The "Hot songs" tab shows the request charts of Holiday KTV, Cashbox Party, JOYSOUND and DAM and the KKBOX single charts, from the daily-updated [KTV Charts](https://hikari-tsai.github.io/ktv-charts) site. A "VTuber covers" tab lists the songs Taiwanese VTubers cover most, with each VTuber's cover video a click away. Switch between languages, genres and daily, weekly or monthly charts and see the rank, the movement since last week, song, artist and the counting period. Each song also shows its genre, BPM, release year and record label, and its chorus range drawn on a small keyboard scale: once you have measured your own range it is laid underneath, and the colour tells you whether you can sing it (hover for how many keys to shift). Handy when you can't decide what to sing. Songs that a service carries get a "Listen" menu that opens them on Apple Music, Spotify or KKBOX in your browser, and every song has a "Search on YouTube" button. The charts are kept on your computer, so the last copy shows when you are offline; each tab ends with a link to the chart on the source's website.

## Architecture

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/BACKENDS.md](docs/BACKENDS.md) and [docs/BUILD.md](docs/BUILD.md) for details.

| Layer | Contents |
| --- | --- |
| `app/` | Flutter UI: song library, song preparation pipeline, singing screen (scrolling MIDI + live F0), results, settings; Dart scoring module |
| `engine/` | C++17 engine (dart:ffi): dynamic loading of ONNX Runtime, MDX-Net separation, GAME transcription, SwiftF0 pitch, miniaudio real-time audio and playback clock, signalsmith-stretch key shifting |
| `scripts/` | Version manifests and download scripts for ORT, sidecars (yt-dlp / ffmpeg / deno) and the CUDA pack |
| `.github/workflows/` | CI packaging for macOS universal and Windows |

## Models

| Model | Purpose | Author | License |
| --- | --- | --- | --- |
| [aaatmy/game-large-onnx](https://huggingface.co/aaatmy/game-large-onnx) / [game-small-onnx](https://huggingface.co/aaatmy/game-small-onnx) | Vocals to MIDI (GAME 1.0 Large / Small) | Team OpenVPI | Weights CC BY-NC-SA 4.0 (non-commercial), code MIT |
| [aaatmy/uvr-mdx-net-onnx](https://huggingface.co/aaatmy/uvr-mdx-net-onnx) | Vocal separation, Kim_Vocal_2 | KimberleyJensen (distributed via UVR) | No license file; author's public permission statement |
| Same as above | Accompaniment separation, UVR-MDX-NET-Inst_HQ_4 | UVR core developers Anjok07, aufr33 | MIT (per UVR's statement) |
| [aaatmy/swift-f0-onnx](https://huggingface.co/aaatmy/swift-f0-onnx) | Real-time and offline F0 | Lars Nieradzik | MIT |
| [aaatmy/beat-this-onnx](https://huggingface.co/aaatmy/beat-this-onnx) | Beats, downbeats and BPM (beat grid, metronome) | CPJKU (Foscarin, Schlüter, Widmer) | MIT |
| [aaatmy/kuromoji-ipadic-pack](https://huggingface.co/aaatmy/kuromoji-ipadic-pack) | Romanization of Japanese lyrics (downloaded only when a song has Japanese lyrics) | kuromoji.js (Takuya Asano), mecab-ipadic (NAIST) | Apache-2.0, IPADIC terms |
| [aaatmy/duet-arranger](https://huggingface.co/aaatmy/duet-arranger) | Parts A / B for duets and duet battles (two small tree models, downloaded on first use) | Hikari-Tsai | MIT |
| [aaatmy/whisper-large-v3-onnx](https://huggingface.co/aaatmy/whisper-large-v3-onnx) | Lyrics recognition for songs without subtitles and timing of pasted lyrics (Whisper large-v3, optional, downloaded on first use) | OpenAI | Apache-2.0 |

The GAME, MDX-Net and SwiftF0 mirrors are verbatim copies of the official upstream files (not retrained, quantized or re-exported), with only a manifest and SHA-256 hashes added; the Whisper mirror is a verbatim copy of onnx-community's ONNX export of openai/whisper-large-v3 (including its int8 quantized build).
The GAME weights are licensed for non-commercial use only, so use of the app as a whole is subject to those terms.

## Scoring

When you finish singing, the recorded F0 curve is aligned and compared with the original vocals (GAME notes plus a SwiftF0 reference curve), producing six sub-scores:
**pitch** (Raw Chroma Accuracy), **rhythm** (rhythm-game style PERFECT / GREAT / GOOD / MISS per note, with windows scaled by BPM), **stability**,
**vibrato**, **expression** (correlation of energy curves) and **long tone**. Their weighted total is mapped to a 0–100 score with a rank from D to SSS: staying in tune and on the beat gets you around 80, good singing 85 or more, and an S (91+) takes steady pitch and rhythm throughout. The words are not recognised, so wrong lyrics or humming through a forgotten line cost nothing. When the scoring rules change, older takes are re-scored from their saved pitch so old and new scores compare directly.

The judgement pop-ups shown while singing judge timing only (FAST / LATE) to keep the delay short; the replay pop-ups weigh timing and pitch together and add HIGH / LOW. They are display only, and the score comes from the whole recording after the take.

Three key design points: **notes an octave apart count as the same note** (singing an octave higher or lower is still correct), **global transposition is allowed**
(a single semitone offset for the whole song, estimated automatically), and **slides in the original vocals and GAME transcription errors are tolerated**: each frame's
target includes both the original singer's F0 curve and the GAME note pitch, and matching either one counts as correct, so you can follow the original's slides or sing the notes straight.
For the full alignment method, metric definitions, formulas and calibration results, see [docs/SCORING.en.md](docs/SCORING.en.md).

## Installation and usage

Download the DMG or zip from the [Download](#download) section above and install it. On macOS, the first time you launch it, right-click the app and choose "Open" (it is not notarized); on Windows, choose "Run anyway" in SmartScreen.
The first launch downloads the models (about 500 MB) and external tools; on Windows you can also choose to download the CUDA runtime.
After adding a song (a YouTube link or a dropped file), wait for song preparation to finish, then press "Preview" to open the singing screen. You can listen to the guide vocal or the accompaniment and view the piano roll first; put on headphones and press "Start recording" to begin scoring. The microphone button at the top right of the singing screen opens a panel that turns on the vocal return, which sends your voice to the output together with the music; the same panel switches a hall reverb on or off and sets its mix, and replays use it too. The star button next to it turns the live judgement pop-ups on or off (on by default). When a new version is out, a bubble appears on "About" at the bottom of the left rail. Recording, scoring and exported replay files always use the dry voice. If scoring did not finish, expand the song in the library and press "Score" next to the take to score it again.
For the full steps, data locations and FAQ, see [docs/INSTALL.md](docs/INSTALL.md) (Chinese).

## Building

```bash
# Engine (macOS, universal)
scripts/fetch_ort.sh
cmake -S engine -B engine/build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build engine/build -j

# App
cd app && flutter pub get && flutter run -d macos
```

In development mode, the app automatically looks for the engine in `engine/build/` and for ORT in `engine/third_party/onnxruntime/`.

## Reporting problems and contributing

The main way to test is simply to sing with it. If something goes wrong, press "Report a problem" at the bottom of the app's navigation bar or open an [issue](https://github.com/Hikari-Tsai/karaoke-battle/issues). See [CONTRIBUTING.en.md](CONTRIBUTING.en.md) for what to include and how to contribute code.

## Acknowledgments

### Early testers

Thanks to the friends who tested the app and reported problems before the official release:

* **天櫻咲樂** ([YouTube](https://www.youtube.com/@sakura-0327) · [X](https://x.com/Huayu_Sakura) · [Twitch](https://www.twitch.tv/mayurasakura)): Tested 50XX-series GPUs; found the GPU tensor-operation bug, the CPU/GPU switching bug and the on-screen card bug while recording; suggested edit-mode UI and scoring changes and inspired the leaderboard; tested it live on stream.
* **多帕** ([YouTube](https://www.youtube.com/@Topa1120.channel) · [X](https://x.com/topa1120) · [Twitch](https://www.twitch.tv/topa_1120)): Found the yt-dlp error; tested 30XX- and 50XX-series GPUs; suggested scoring changes and when the best score should refresh, and proposed automatic lyric alignment; tested it live on stream.
* **可樂月月** ([YouTube](https://www.youtube.com/@colamoonie) · [X](https://x.com/colamoonie) · [Twitch](https://www.twitch.tv/colamoonie)): Suggested and refined lyric In/Out timing, added the manual lyrics import, and the idea of Whisper-based lyrics; found the freeze when cancelling during processing, the loudness gap between songs, and the F0 curve being drawn wrong in some cases.
* **妮亞露** ([YouTube](https://www.youtube.com/@Nyaru_NeSh1) · [X](https://x.com/Nyaru_nesh1) · [Twitch](https://www.twitch.tv/nyaru_nesh1)): Tested 30XX-series GPUs; found songs whose setup could be blocked, the felt latency while recording, and "Sing again" resetting the settings; proposed showing where imported lyrics come from, confirming permanent deletes and a visible "Download again" button after a failed download; found the large loudness differences between downloaded songs and proposed mastering them in the background.
* **貝拉子** ([X](https://x.com/NigNigt) · [Twitch](https://www.twitch.tv/belarco_)): Found the FFmpeg download version and path problems.
* **東爺**: Found the bug with Chinese characters in paths.
* **あはあは** ([YouTube](https://www.youtube.com/@ahaaha0725) · [X](https://x.com/ahaaha0725)): Volume adjustment in replays, the keyboard on the left of the piano roll, and pitch detection with practice in preview; suggested a master volume bar for replays; found the delay when switching between the accompaniment and the guide vocal (now both load together and convert in the background) and that AI and hand-typed lyrics had no romaji; proposed the MIDI guide; tested Taiwanese songs; added the advanced mode that widens the key range to ±12; gave the idea for the lyrics sheet; found the sung pitch line drifting in replays of takes recorded in another key, and that replays could not switch the backing to the original song or the MIDI guide.
* **皮卡**: Backtesting with the original song, feedback detection, and the replay delay problem.
* **羽之扉扉** ([YouTube](https://www.youtube.com/@uchififi) · [X](https://x.com/uchi_fifi) · [Twitch](https://www.twitch.tv/uchififi)): Found that practice mode and contest mode were easy to mix up.
* **魷魷已損壞** ([YouTube](https://www.youtube.com/@yuyu4vtuber) · [X](https://x.com/yuyu_vtuber) · [Twitch](https://www.twitch.tv/yuyu4vtuber)): Suggested importing your own backing track.
* **莓子熊** ([YouTube](https://www.youtube.com/@mecokuma) · [X](https://x.com/mecokuma)): Suggested the setlist, OBS integration, hiding songs from the library and turning off the music video, among other features.

Thanks also to the users who reported issues on GitHub: tobiki1205 ([#6 無法下載](https://github.com/Hikari-Tsai/karaoke-battle/issues/6)), evelyn1030118 ([#5 延遲測量沒有發出咖咖聲音](https://github.com/Hikari-Tsai/karaoke-battle/issues/5)), dainanavt87-bit ([#4 無法更新 yt-dlp](https://github.com/Hikari-Tsai/karaoke-battle/issues/4)).

### Models and libraries

For full citation formats (including BibTeX) and each upstream project's requirements, see [docs/CITATIONS.md](docs/CITATIONS.md) (Chinese).

* **GAME 1.0 Small / Large** (melody transcription models) by **Team OpenVPI**,
  from [openvpi/GAME v1.0.3](https://github.com/openvpi/GAME/releases/tag/v1.0.3),
  licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
  Models released by yqzhishen; data labeling provided by 挚彬Club, YQ之神, 小狼 and 幽寂. This app uses the official ONNX files without modification; it is not endorsed by openvpi.
* **[Kim_Vocal_2](https://github.com/KimberleyJensen/kmdx-net_music-source-separation)** (vocal separation) by **KimberleyJensen**, trained independently and distributed via UVR. The upstream has no license file; it is used under the author's
  [public permission statement](https://github.com/KimberleyJensen/kmdx-net_music-source-separation/issues/3) (2026-10-02).
* **UVR-MDX-NET-Inst_HQ_4** (accompaniment separation) by **[Ultimate Vocal Remover](https://github.com/Anjok07/ultimatevocalremovergui)** core developers **Anjok07 and aufr33** (MIT, credited per UVR's attribution requirements).
* The MDX-Net architecture and training code come from **[kuielab](https://github.com/kuielab/mdx-net)** (Choi et al., *TFC-TDF-U-Net*, ISMIR 2020; Kim et al., *KUIELab-MDX-Net*, MDX Workshop @ ISMIR 2021).
  The engine's separation code is ported from [python-audio-separator](https://github.com/nomadkaraoke/python-audio-separator) (MIT).
* **[SwiftF0](https://arxiv.org/abs/2508.18440)** by Lars Nieradzik (*SwiftF0: Fast and Accurate Monophonic Pitch Detection*, arXiv:2508.18440, 2025).
* Scoring metric definitions are taken from **[mir_eval](https://github.com/craffel/mir_eval)** (Raffel et al., ISMIR 2014) and the melody extraction evaluation literature (Poliner et al. 2007; Salamon et al. 2014);
  real-time pitch tracking uses **MPM** (McLeod & Wyvill, ICMC 2005); alignment uses Sakoe-Chiba band DTW (1978).
* Key shifting uses [Signalsmith Stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch), audio I/O uses [miniaudio](https://github.com/mackron/miniaudio), and inference uses [ONNX Runtime](https://onnxruntime.ai).
* Lyrics recognition uses **[OpenAI Whisper](https://github.com/openai/whisper)** large-v3 (Radford et al., *Robust Speech Recognition via Large-Scale Weak Supervision*, ICML 2023), exported to ONNX by onnx-community.
* Duet parts come from [Duet Arranger](https://github.com/Hikari-Tsai/duet-arranger) (MIT).
* The lyrics typeface is [jf open huninn](https://github.com/justfont/open-huninn-font) by justfont (SIL OFL 1.1).
* The vocal reverb uses the [Cloud Seed](https://github.com/GhostNoteAudio/CloudSeedCore) algorithm by Ghost Note Audio (MIT). This project is not affiliated with Ghost Note Audio.

## Legal notice

The app's built-in use of yt-dlp to download audio and video is solely for the user's personal, local use. Downloading YouTube content may violate
YouTube's Terms of Service, and users do so at their own risk. The app does not upload or distribute any song data.

The data in the Hot songs tab comes from each operator's website (Holiday KTV, Cashbox Party, JOYSOUND, DAM) and the KKBOX charts, collected once a day by [KTV Charts](https://hikari-tsai.github.io/ktv-charts); the data and trademarks belong to those companies, and this project is not affiliated with any of them. The app never contacts the operators' websites itself. Listening opens each music service's own song page in your browser; the app does not download or play any preview audio.

## License

The code is licensed under MIT; see [LICENSE](LICENSE). For third-party components, see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
