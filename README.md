<p align="center">
  <img src="docs/icon.png" width="160" alt="Karaoke Battle">
</p>

<h1 align="center">Karaoke Battle</h1>

<p align="center">
  <a href="#下載"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/%E4%B8%8B%E8%BC%89-macOS%20%7C%20Windows-2EA44F?style=for-the-badge"><img src="https://img.shields.io/badge/%E4%B8%8B%E8%BC%89-macOS%20%7C%20Windows-2EA44F?style=for-the-badge" height="36" alt="下載"></picture></a>
  <br>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest"><img src="https://img.shields.io/github/v/release/Hikari-Tsai/karaoke-battle?label=latest%20release" alt="最新版本"></a>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases"><img src="https://img.shields.io/github/downloads/Hikari-Tsai/karaoke-battle/total?label=downloads" alt="總下載次數"></a>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/actions/workflows/build.yml"><img src="https://github.com/Hikari-Tsai/karaoke-battle/actions/workflows/build.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
</p>

<p align="center"><b>中文</b> · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a></p>

在本機執行的卡拉 OK 評分系統。貼上 YouTube 連結或拖入影音檔，App 會在本機完成
人聲分離、旋律轉譜與參考音高抽取；演唱時以捲簾式鋼琴卷軸顯示參考旋律與即時
F0 曲線，結束後依音準、節奏、安定度、顫音、抑揚與長音給出量化分數。

<p align="center"><img src="docs/media/guide.gif" width="720" alt="開導唱演唱：捲簾式鋼琴卷軸上的參考旋律與即時音高曲線"></p>

<p align="center"><sub>示範歌曲：多帕 Topa〈冬天．我們不說再見〉</sub></p>

* macOS（Universal, Apple Silicon + Intel）與 Windows x64，Flutter 桌面 App + C++ 原生引擎。
* 所有模型在首次執行時從 Hugging Face `aaatmy/*` 下載並以 SHA-256 驗證，安裝包不含模型。每次啟動都會檢查模型是否完整，缺少或損壞時要先補下載才能進入曲庫。
* Windows 以 CUDA 為主要加速路徑（自動偵測、缺漏時提示安裝驅動並下載 CUDA 執行環境），
  備援為 DirectML 與 CPU；macOS 使用 CPU（部分模型嘗試 CoreML）。備援不影響評分準確度，只影響備歌速度。

## 下載

<p align="center">
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest/download/KaraokeBattle-macos-universal.dmg"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/macOS-Apple%20Silicon%20%2B%20Intel-F2F2F2?style=for-the-badge&logo=apple&logoColor=black&labelColor=D9D9D9"><img src="https://img.shields.io/badge/macOS-Apple%20Silicon%20%2B%20Intel-000000?style=for-the-badge&logo=apple&logoColor=white&labelColor=1F1F1F" height="44" alt="下載 macOS 版（Apple Silicon + Intel）"></picture></a>
  &nbsp;
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest/download/KaraokeBattle-windows-x64.zip"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4?style=for-the-badge&labelColor=005A9E&logo=data:image/svg%2bxml;base64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0id2hpdGUiPjxwYXRoIGQ9Ik0wIDBoMTEuMnYxMS4ySDB6TTEyLjggMEgyNHYxMS4ySDEyLjh6TTAgMTIuOGgxMS4yVjI0SDB6TTEyLjggMTIuOEgyNFYyNEgxMi44eiIvPjwvc3ZnPg=="><img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4?style=for-the-badge&labelColor=005A9E&logo=data:image/svg%2bxml;base64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0id2hpdGUiPjxwYXRoIGQ9Ik0wIDBoMTEuMnYxMS4ySDB6TTEyLjggMEgyNHYxMS4ySDEyLjh6TTAgMTIuOGgxMS4yVjI0SDB6TTEyLjggMTIuOEgyNFYyNEgxMi44eiIvPjwvc3ZnPg==" height="44" alt="下載 Windows 版（10／11 x64）"></picture></a>
</p>

<p align="center">免費、開源（MIT）· <a href="docs/INSTALL.md">安裝說明</a> · <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases">所有版本與更新紀錄</a> · <a href="docs/PRIVACY.md">隱私權政策</a></p>

<p align="center"><sub>macOS：打開 DMG 拖到「應用程式」，第一次請在 App 上按右鍵 →「打開」。<br>Windows：解壓縮後執行 <code>karaoke_battle.exe</code>。首次啟動會自動下載模型（約 500 MB）。</sub></p>

## 功能

以下畫面都是實際操作 App 錄下來的（示範歌曲為 Josh Woodward 的〈Swansong〉，CC BY 授權）。GIF 沒有聲音。

### 任何歌都能變成卡拉 OK

貼上 YouTube 連結或拖入影音檔，App 在背景自動分離人聲、做出伴奏、轉出旋律音符與參考音高，好了就能唱；可以一次排好幾首。

<p align="center"><img src="docs/media/add-song.gif" width="720" alt="貼上 YouTube 連結後在背景備歌"></p>

### 即時看到自己哪裡走音

鋼琴卷軸捲動顯示原唱的每個音符，你唱的音高即時畫成曲線：綠色是準、黃色差一點、紅色偏掉了，一看就懂。每個音唱下去就會像音遊一樣跳出 PERFECT／GREAT／GOOD／MISS 字卡（右上的星星按鈕可關閉）。

<p align="center"><img src="docs/media/sing.gif" width="720" alt="演唱畫面：捲動的鋼琴卷軸、即時音高曲線、判定字卡與歌詞"></p>

### AI 音域鍵盤與一鍵移調

儀表板上的鋼琴鍵盤直接把這首歌的音域填在琴鍵上，並標出男生、女生的舒適音域，告訴你這個 key 適合誰、偏高還是偏低。還沒開始錄，對著麥克風唱幾個音，唱得到的音就會在鍵盤上留下橘點，自己的音域和歌曲一比就知道。按「一鍵移調」選男生、女生或你自己的音域，伴奏、音符和鍵盤一起滑到適合的 key；錄製時鍵盤即時亮出樂譜的音（藍）和你唱的音（橘）。

<p align="center"><img src="docs/media/voice-range.gif" width="720" alt="音域鍵盤：歌曲的音域對照男生、女生的舒適音域，唱一段音階量出自己的音域，再用一鍵移調移到自己的音域"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 升降 Key 與人聲返送

升降 Key 讓伴奏與參考音符一起移調（錄製中會鎖住，一次錄音只用一個調）；右上角的人聲返送把你的聲音和音樂一起送到耳機，OBS 擷取 App 音訊時直播也會有人聲，還能加上 Hall 殘響。

<p align="center"><img src="docs/media/key-voice.gif" width="720" alt="按升降 Key 讓伴奏與音符一起移調，開啟人聲返送把你的聲音和音樂送到耳機，再開 Hall 殘響並調整混合比例"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 分數與分享圖卡

唱完立刻給出 0 到 100 分、D 到 SSS 等級與六項子分數：唱在調上、跟得上拍子大約 80 分，要拿 91 分以上的 S 得音準和節奏都很穩，唱錯字或忘詞不扣分。一鍵做成分享圖卡（可貼到 X、Instagram、Threads）。每項子分數旁的 ⓘ 說明怎麼計分，也附上進步的小訣竅。還能一鍵匯出 1080p 演唱影片：MV 背景、捲動樂譜、你的音高線、歌詞和判定字卡，最後加上分數卡。每次演唱都留在曲庫，最高分一目了然。

<p align="center"><img src="docs/media/results.gif" width="720" alt="唱完看總分、等級與六項子分數，做成分享圖卡，再匯出 1080p 演唱影片"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 音遊風格的判定字卡

演唱中和回放時都會像音遊一樣在播放線上跳出 PERFECT／GREAT／GOOD／MISS 判定。演唱中的字卡只看拍點、開口就跳出來，標出 FAST／LATE；回放時同時看時間和音準，再加上 HIGH／LOW，一眼看出是快慢還是高低出了問題。重播檔可以匯出成 zip（評分資料加上演唱錄音）傳給朋友，對方匯入後就能看你的演唱。回放時可以即時開關殘響、調整比例，用 MIX 拉桿調整人聲與音樂的音量。

<p align="center"><img src="docs/media/replay.gif" width="720" alt="回放時在播放線上跳出 PERFECT、GREAT、GOOD、MISS 判定，FAST／LATE 和 HIGH／LOW 標出是快慢還是高低出了問題，再即時開關殘響、調整 MIX"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 合唱模式

演唱畫面錄音鈕旁按「合唱」，選「我唱 A 分部」或「我唱 B 分部」。App 用 [Duet Arranger](https://huggingface.co/aaatmy/duet-arranger) 模型依歌詞和時間自動分部：哪幾句兩人一起唱、在哪裡換人由模型判斷，再讓兩人唱的長度差不多、每段不會太短、在停頓處換人（第一次使用時才下載，約 650 KB）。歌詞前面標上「你」（金色）、「對方」（藍色）或「合唱」（綠色），鋼琴卷軸上方有同色的色帶，輪到對方的段落整段變暗。勾選「對方由原唱演唱」時，輪到對方就自動切到原曲，像跟原唱合唱。只判定、只計分你的句子和合唱的句子，對方的句子不會出現 MISS；結果頁會標示「合唱・A 分部」。

<p align="center"><img src="docs/media/duet.gif" width="720" alt="按「合唱」選「我唱 A 分部」，歌詞標上你、對方、合唱並以金、藍、綠色區分，卷軸上方出現色帶、音符跟著換成同樣的顏色、對方段落變暗；錄音時只有你的句子和合唱句跳出判定，結果頁標示「合唱・A 分部」"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 對戰

用朋友傳來的重播檔當對手：在「重播/對戰」頁的重播卡片按「對戰」。對手唱的音高以淡藍色曲線跟著播放出現在鋼琴卷軸上，並自動移到你唱的 key；卷軸上方的對戰板即時比較雙方的音準命中率，顯示領先或落後幾 %，下方有拔河條。唱完結果頁多一張「對戰結果」卡，用正式總分判定勝利、惜敗或平手，六個分項並排比較，按「再戰一次」直接再比。只有分享的人匯出時勾選「接受挑戰」才能對戰；合唱時開對戰，對手會唱另一個分部。

<p align="center"><img src="docs/media/battle.gif" width="720" alt="在重播/對戰頁對朋友小明的重播按「對戰」，演唱時你的音高線和對手的淡藍音高線一起出現，對戰板即時顯示音準命中率的領先落後與拔河條，結果頁的對戰結果卡顯示勝利、91.2 : 88.6 與六個分項比較"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 道具系統

成就、每日登入和直播的觀眾應援都會送道具點數，可以在個人資料的「我的背包」兌換道具；每天 05:00 也會免費補充基礎道具。

* **修音魔杖**（每日補到 5 支）：在結果頁勾選唱壞的音，按「使用魔杖」，先看預估分數和等級變化再確認。修過的音變成金色發光，音準和節奏變完美並重新計分；原始分數仍保留，也可以重置。
* **共鳴結界**（每日補到 2 個）：錄音前展開，這次錄音的音準範圍和節奏時間窗都放寬一倍，每顆音外圍多一圈青色光暈。
* **弱點眼鏡**（永久）：逐音分析多一欄「魔杖 +分」，告訴你修哪一顆音最划算。

<p align="center"><img src="docs/media/items.gif" width="720" alt="我的背包顯示道具點數與修音魔杖、共鳴結界、弱點眼鏡；演唱畫面展開共鳴結界後每顆音出現青色光暈；結果頁勾選三顆音使用修音魔杖，預估 88.6 → 91.4、A 升 S，音符變成金色"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 觀眾應援與 OBS 歌單

打開「直播工具」的「觀眾應援」，接上綠界、歐付寶或 YouTube 直播（讀取超級留言，不需要 API Key；第一次要用自己的頻道在聊天室打驗證碼）。觀眾贊助時，最後唱的那首歌每滿 NT$150 加 1 分，播放滿版應援動畫，分數往上跳、等級跟著更新，並標上「應援 +N」；你也會得到道具點數。在 OBS 新增「瀏覽器」來源、貼上歌單網頁的網址，今天唱過的歌、分數和應援特效就會出現在直播畫面上。偵測到直播軟體時，畫面上的網址和檔案路徑會自動遮蔽。

<p align="center"><img src="docs/media/cheer.gif" width="720" alt="直播工具頁收到 YouTube 超級留言 NT$489，全螢幕應援動畫讓最後一首歌從 88.6 A 加到 91.6 S，頁面和 OBS 歌單網頁同步顯示「應援 +3」"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 成就與個人資料

側邊欄最上方的「個人資料」有一個跟著節拍唱歌的 Q 版頭像，貼著你拿過的最高評價。下方的成就分成新手入門、累積、實力、評價收集、直播、對戰、隱藏成就等類別，多數分銅、銀、金三階，達成時播放滿版的解鎖動畫；隱藏成就達成前只顯示「???」。獲得的點數可以兌換道具。

<p align="center"><img src="docs/media/achievements.gif" width="720" alt="個人資料頁：會唱歌的 Q 版頭像貼著 SS 評價貼紙，成就統計與銅銀金疊卡，接著全螢幕解鎖「每日一曲」金牌，再解鎖隱藏成就「夜貓子」"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### AI 演唱建議

在結果頁按「AI演唱建議」，App 會把這次演唱整理成一份 Markdown 檔：每句歌詞的音準與節奏、高低音區的表現、長音，以及和之前幾次演唱的比較，並附上給 AI 的指示。下載或複製後貼到 Claude、ChatGPT、Gemini 等 AI 助理（大語言模型），就能得到引用歌詞與時間點的演唱建議和練習方法。也可以在設定填入自己的 Claude 或 OpenAI API Key，按「問 AI」直接在 App 裡看到建議；還沒填 Key 時，App 會先帶你去填再繼續。分析檔只有評分數據與歌詞，不含錄音；除非你按下「問 AI」，App 不會把它傳到任何地方。使用 AI 會消耗你少許的 LLM Token。

<p align="center"><img src="docs/media/ai-advice.gif" width="720" alt="按 AI演唱建議下載分析檔，貼給 AI 助理，得到三條引用歌詞與時間點的演唱建議"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 手動修正音符

按「編輯音符」，把音符上下拖曳就能修正，拖曳時會播放正弦波讓你試聽音高（GIF 沒有聲音）；改錯了隨時可以還原成自動轉譜的結果。

<p align="center"><img src="docs/media/edit-notes.gif" width="720" alt="按編輯音符，把轉錯的音符拖到原唱的音高上，再還原成自動轉譜的結果"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

### 匯入與編輯歌詞

YouTube 影片有字幕就直接當歌詞，用圓體（jf open 粉圓）顯示，中文、日文假名與英文都好讀。沒有字幕或是本機檔案時，App 會跳出視窗讓你選：

* **匯入字幕檔**：SRT、VTT、LRC。
* **貼上歌詞(AI對齊)**：整首貼上就自動對上時間。預設用備歌時轉出的音符對時，幾秒就好；也可以選「AI 聽歌對時」，先聽出唱的字再對時。
* **用 AI 產生字幕**：OpenAI Whisper 語音辨識，會自動偵測演唱語言，也可以手動指定。模型第一次使用時才詢問下載（Windows 約 6.2 GB，在顯示卡上執行；Mac 用 int8 版約 1.8 GB，在 CPU 上執行）。
* **自己輸入**。

<p align="center"><img src="docs/media/lyrics.gif" width="720" alt="沒有字幕時的四種歌詞來源：匯入字幕檔、貼上歌詞、用 AI 產生字幕、自己輸入；貼上整首歌詞後依音符自動對時，播放時歌詞逐字上色"></p>

<p align="center"><sub>這一段是示意動畫，不是實際操作的錄影。</sub></p>

預覽畫面的歌詞按鈕也有這些選項，還能用 ◀ ▶ 把字幕提早或延後（雙箭頭一次 0.5 秒）。歌曲卡片選單的「編輯字幕」可以逐行修改文字與時間：邊聽邊按 Enter 打點、整體位移、拆行合併，並匯出成 SRT 或 LRC。原本的 YouTube 字幕會保留，隨時可以切回。

<p align="center"><img src="docs/media/lyrics-editor.gif" width="720" alt="編輯字幕：邊播放邊按 Enter 打點，再匯出 SRT 或 LRC"></p>

### 熱門歌單

左側的「熱門歌單」分頁顯示好樂迪、錢櫃、JOYSOUND、DAM 的點歌排行與 KKBOX 的單曲榜，資料來自每天更新的[KTV 熱門榜單](https://hikari-tsai.github.io/ktv-charts)。另有「VTuber 翻唱」分頁，列出台灣 VTuber 最常翻唱的歌，可以直接點開每位 VTuber 的翻唱影片。可切換語言、分類與日／週／月榜，顯示名次、上週名次的升降、歌名、歌手與統計期間，每首歌另附曲風、BPM、發行年份與發行公司，以及畫在小鍵盤刻度上的副歌音域：量過自己的音域時，會疊上你的音域，並用顏色標出唱不唱得上去（滑鼠移上去可看建議升降幾 Key）。想不到要唱什麼時可以直接挑熱門歌。有收錄的歌曲會有「試聽」選單，可以在瀏覽器開啟 Apple Music、Spotify 或 KKBOX 的歌曲頁面，也有「在 YouTube 搜尋」按鈕。榜單會存在本機，連不上網路時顯示上次的內容；每個分頁最下方有前往該來源官網排行榜的連結。

## 技術特點

* 原生 C++ 引擎，免 Python
* Mac Universal；Windows：CUDA／DirectML／CPU
* 安裝包約 60 MB
* 本機人聲分離、GAME 轉譜、SwiftF0 音高
* 六項子分數：DTW 對齊、八度等價、自動移調
* 不辨識歌詞，唱錯字不扣分
* 即時音高 DSP（MPM，10 ms）／SwiftF0 可切換，評分一律以 SwiftF0 重新分析整段錄音
* 延遲校正對齊錄音與伴奏，節奏判定窗依曲速（Beat This 節拍偵測）調整
* 歌詞自動對時：依 GAME 音符或 Whisper 聽歌
* 嚴謹的評分算法，兼具娛樂性與客觀性
* 自行匯入伴奏的自動對齊（曲庫「⋯」選單的「匯入伴奏…」）：三階段對齊，先經過快速傅立葉轉換（FFT）取得包絡線對齊之後，利用音軌計算餘弦相似取得精細對齊，最後再經過演算法重複校驗。

完整說明見 [docs/TECH.md](docs/TECH.md)。

## 架構

詳見 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)、[docs/BACKENDS.md](docs/BACKENDS.md)、[docs/BUILD.md](docs/BUILD.md)。

| 層 | 內容 |
| --- | --- |
| `app/` | Flutter UI：曲庫、備歌管線、演唱畫面（捲簾 MIDI + 即時 F0）、結果、設定；Dart 評分模組 |
| `engine/` | C++17 引擎（dart:ffi）：ONNX Runtime 動態載入、MDX-Net 分離、GAME 轉譜、SwiftF0 音高、miniaudio 即時音訊與播放時鐘、signalsmith-stretch 升降 key |
| `scripts/` | ORT、sidecar（yt-dlp / ffmpeg / deno）與 CUDA pack 的版本清單與下載腳本 |
| `.github/workflows/` | macOS universal 與 Windows 的 CI 打包 |

## 模型

| 模型 | 用途 | 作者 | 授權 |
| --- | --- | --- | --- |
| [aaatmy/game-large-onnx](https://huggingface.co/aaatmy/game-large-onnx) / [game-small-onnx](https://huggingface.co/aaatmy/game-small-onnx) | 人聲轉 MIDI（GAME 1.0 Large / Small） | Team OpenVPI | 權重 CC BY-NC-SA 4.0（非商業），程式碼 MIT |
| [aaatmy/uvr-mdx-net-onnx](https://huggingface.co/aaatmy/uvr-mdx-net-onnx) | 人聲分離 Kim_Vocal_2 | KimberleyJensen（經 UVR 散布） | 無授權檔；作者公開許可聲明 |
| 同上 | 伴奏分離 UVR-MDX-NET-Inst_HQ_4 | UVR 核心開發者 Anjok07、aufr33 | MIT（依 UVR 聲明） |
| [aaatmy/swift-f0-onnx](https://huggingface.co/aaatmy/swift-f0-onnx) | 即時與離線 F0 | Lars Nieradzik | MIT |
| [aaatmy/beat-this-onnx](https://huggingface.co/aaatmy/beat-this-onnx) | 節拍、重拍與 BPM（拍線、節拍器） | CPJKU（Foscarin、Schlüter、Widmer） | MIT |
| [aaatmy/kuromoji-ipadic-pack](https://huggingface.co/aaatmy/kuromoji-ipadic-pack) | 日文歌詞的羅馬拼音（遇到日文歌詞才下載） | kuromoji.js（Takuya Asano）、mecab-ipadic（NAIST） | Apache-2.0、IPADIC 條款 |
| [aaatmy/duet-arranger](https://huggingface.co/aaatmy/duet-arranger) | 合唱與合唱對戰的 A／B 分部（兩個小型樹模型，第一次使用時才下載） | Hikari-Tsai | MIT |
| [aaatmy/whisper-large-v3-onnx](https://huggingface.co/aaatmy/whisper-large-v3-onnx) | 沒有字幕的歌辨識歌詞、為貼上的歌詞對時（Whisper large-v3，選用，第一次使用時才下載） | OpenAI | Apache-2.0 |

GAME、MDX-Net 與 SwiftF0 的鏡像都是上游官方檔案的原樣複製（未重新訓練、量化或匯出），只加上 manifest 與 SHA-256；Whisper 的鏡像是 onnx-community 對 openai/whisper-large-v3 所做 ONNX 匯出（含 int8 量化版）的原樣複製。
GAME 權重為非商業授權，整個 App 的使用因此受該條款約束。

## 評分

演唱結束後把錄下的 F0 曲線與原唱（GAME 音符加 SwiftF0 參考曲線）對齊比較，給出六項子分數：
**音準**（Raw Chroma Accuracy）、**節奏**（像音遊一樣逐音判定 PERFECT／GREAT／GOOD／MISS，時間窗依 BPM 縮放）、**安定度**、
**顫音**、**抑揚**（能量曲線相關性）、**長音**，加權後換算成 0 到 100 分並給出 D 到 SSS 的等級：唱在調上、跟得上拍子大約 80 分，唱得好的 85 分以上，91 分以上（S）要音準和節奏都很穩。評分不辨識歌詞，唱錯字或忘詞用哼的都不扣分。評分規則改版時，舊的演唱紀錄會用保存的音高自動重算，新舊分數可以直接比較。

演唱中的判定字卡為了降低延遲只看拍點（FAST／LATE），回放時的字卡同時看時間和音準（再加 HIGH／LOW）；字卡只是顯示，分數以唱完後對整段錄音的評分為準。

三個設計重點：**八度音視為同一個音**（唱高八度或低八度都算正確）、**允許整體移調**
（全曲只用一個半音位移量，自動估計），以及**容許原唱的滑音與 GAME 的轉譜誤差**：每個 frame
的目標同時有原唱的 F0 曲線與 GAME 音符音高，演唱符合任一個就算對，跟著原唱滑或把音唱直都可以。
完整的對齊方法、指標定義、公式與校準結果見 [docs/SCORING.md](docs/SCORING.md)
（[English](docs/SCORING.en.md)、[日本語](docs/SCORING.ja.md)）。

## 安裝與使用

從上方「[下載](#下載)」區下載 DMG 或 zip 安裝。macOS 第一次請在 App 上按右鍵「打開」（未公證）；Windows 在 SmartScreen 選「仍要執行」。
首次啟動會下載模型（約 500 MB）與外部工具，Windows 另可選擇下載 CUDA 執行環境。
新增歌曲（YouTube 連結或拖入檔案）後等待備歌完成，按「預覽」進入演唱頁，可先聽導唱或伴奏並看鋼琴卷軸，戴上耳機按「開始錄製」才開始評分。演唱頁右上角的麥克風按鈕可開啟人聲返送（Vocal Return），把自己的聲音和音樂一起送到輸出，同一個面板也能開關 Hall 殘響並調整混合比例，回放時也會套用。旁邊的星星按鈕可開關即時判定字卡（預設開啟）。有新版本時，左側導覽列最下方的「關於」會跳出提示。錄音、計分與匯出的重播檔一律使用乾聲。若評分沒完成，可在曲庫展開該首歌，按演唱紀錄旁的「評分」重新評分。
完整步驟、資料位置與常見問題見 [docs/INSTALL.md](docs/INSTALL.md)。

## 建置

```bash
# 引擎（macOS，universal）
scripts/fetch_ort.sh
cmake -S engine -B engine/build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build engine/build -j

# App
cd app && flutter pub get && flutter run -d macos
```

開發模式下 App 會自動在 `engine/build/` 找引擎與 `engine/third_party/onnxruntime/` 找 ORT。

## 回報問題與參與

最主要的測試方式就是實際拿來唱。遇到問題請按 App 左側導覽列最下方的「回報問題」，或到 [Issues](https://github.com/Hikari-Tsai/karaoke-battle/issues) 回報；需要附哪些資訊與如何貢獻程式碼，見 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 致謝

### 早期測試者

感謝在正式版之前參與測試、回報問題的朋友們：

* **天櫻咲樂**（[YouTube](https://www.youtube.com/@sakura-0327)・[X](https://x.com/Huayu_Sakura)・[Twitch](https://www.twitch.tv/mayurasakura)）：測試 50XX 系列顯示卡；發現 GPU 張量運算的錯誤、CPU／GPU 切換的錯誤與錄製時的字卡錯誤；提供編輯模式的 UI 建議、評分演算法建議與排行榜的靈感；直播實測。
* **多帕**（[YouTube](https://www.youtube.com/@Topa1120.channel)・[X](https://x.com/topa1120)・[Twitch](https://www.twitch.tv/topa_1120)）：發現 yt-dlp 的錯誤；測試 30XX 與 50XX 系列顯示卡；提供評分演算法與最高分刷新時機的建議，以及自動對齊字幕的想法；直播實測。
* **可樂月月**（[YouTube](https://www.youtube.com/@colamoonie)・[X](https://x.com/colamoonie)・[Twitch](https://www.twitch.tv/colamoonie)）：提供字幕 In／Out 的建議與優化、增加人工導入字幕功能、提供 Whisper 轉字幕的想法；發現處理中按下取消會死當的錯誤、樂曲之間的音量落差，以及部分情況下 F0 繪製錯誤。
* **妮亞露**（[YouTube](https://www.youtube.com/@Nyaru_NeSh1)・[X](https://x.com/Nyaru_nesh1)・[Twitch](https://www.twitch.tv/nyaru_nesh1)）：測試 30XX 系列顯示卡；發現部分歌曲初始化會被阻擋的問題、錄製時體感上的延遲，以及「再唱一次」會重置設定的問題；提供匯入字幕時提示來源、刪除時確認永久刪除、下載失敗時直接顯示「重新下載」按鈕的想法；發現下載的歌曲之間音量落差大，並提出在背景做母帶後期處理的想法。
* **貝拉子**（[X](https://x.com/NigNigt)・[Twitch](https://www.twitch.tv/belarco_)）：發現 FFmpeg 下載點的版本與路徑問題。
* **東爺**：發現中文路徑的錯誤。
* **あはあは**（[YouTube](https://www.youtube.com/@ahaaha0725)・[X](https://x.com/ahaaha0725)）：回放調整音量功能、左側放置鍵盤視覺、預覽狀態增加音高偵測與模擬練習；提出回放時可調整總音量的音量條；發現伴奏／導唱切換的延遲（改為同時載入並在背景轉檔）、AI 字幕與手動輸入的歌詞沒有羅馬拼音的問題；提出 MIDI 導唱的想法；測試台語歌；增加 12 度音進階模式；提供歌詞本的 UI 想法；發現升降 Key 錄製後回放時音高線跑掉的顯示錯誤，以及回放時伴奏無法切換成原曲或 MIDI 的問題。
* **皮卡**：原曲回測、回授反偵測、回放延遲問題。
* **羽之扉扉**（[YouTube](https://www.youtube.com/@uchififi)・[X](https://x.com/uchi_fifi)・[Twitch](https://www.twitch.tv/uchififi)）：發現練習模式與比賽模式易混淆的問題。
* **魷魷已損壞**（[YouTube](https://www.youtube.com/@yuyu4vtuber)・[X](https://x.com/yuyu_vtuber)・[Twitch](https://www.twitch.tv/yuyu4vtuber)）：提供自行匯入伴奏的想法。
* **莓子熊**（[YouTube](https://www.youtube.com/@mecokuma)・[X](https://x.com/mecokuma)）：建議增加歌單、OBS 整合、隱藏歌單、關閉 MV 等功能。

也感謝在 GitHub 回報問題的使用者：tobiki1205（[#6 無法下載](https://github.com/Hikari-Tsai/karaoke-battle/issues/6)）、evelyn1030118（[#5 延遲測量沒有發出咖咖聲音](https://github.com/Hikari-Tsai/karaoke-battle/issues/5)）、dainanavt87-bit（[#4 無法更新 yt-dlp](https://github.com/Hikari-Tsai/karaoke-battle/issues/4)）。

### 模型與函式庫

完整的引用格式（含 BibTeX）與各上游的要求見 [docs/CITATIONS.md](docs/CITATIONS.md)。

* **GAME 1.0 Small / Large**（旋律轉譜模型）by **Team OpenVPI**，
  來源 [openvpi/GAME v1.0.3](https://github.com/openvpi/GAME/releases/tag/v1.0.3)，
  授權 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)。
  模型由 yqzhishen 發布，資料標註由 挚彬Club、YQ之神、小狼、幽寂 提供。本 App 使用官方 ONNX 檔案，未做修改；不為 openvpi 所背書。
* **[Kim_Vocal_2](https://github.com/KimberleyJensen/kmdx-net_music-source-separation)**（人聲分離）by **KimberleyJensen**，獨立訓練、經 UVR 散布；上游無授權檔，依作者
  [公開許可聲明](https://github.com/KimberleyJensen/kmdx-net_music-source-separation/issues/3)（2026-10-02）使用。
* **UVR-MDX-NET-Inst_HQ_4**（伴奏分離）by **[Ultimate Vocal Remover](https://github.com/Anjok07/ultimatevocalremovergui)** 核心開發者 **Anjok07 與 aufr33**（MIT，依 UVR 的署名要求）。
* MDX-Net 架構與訓練程式來自 **[kuielab](https://github.com/kuielab/mdx-net)**（Choi et al., *TFC-TDF-U-Net*, ISMIR 2020；Kim et al., *KUIELab-MDX-Net*, MDX Workshop @ ISMIR 2021）。
  引擎的分離程式移植自 [python-audio-separator](https://github.com/nomadkaraoke/python-audio-separator)（MIT）。
* **[SwiftF0](https://arxiv.org/abs/2508.18440)** by Lars Nieradzik（*SwiftF0: Fast and Accurate Monophonic Pitch Detection*, arXiv:2508.18440, 2025）。
* 評分指標的定義取自 **[mir_eval](https://github.com/craffel/mir_eval)**（Raffel et al., ISMIR 2014）與旋律抽取評估文獻（Poliner et al. 2007；Salamon et al. 2014）；
  即時音高追蹤用 **MPM**（McLeod & Wyvill, ICMC 2005）；對齊用 Sakoe-Chiba 帶狀 DTW（1978）。
* 升降 key 使用 [Signalsmith Stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch)，音訊 I/O 使用 [miniaudio](https://github.com/mackron/miniaudio)，推論使用 [ONNX Runtime](https://onnxruntime.ai)。
* 歌詞辨識使用 **[OpenAI Whisper](https://github.com/openai/whisper)** large-v3（Radford et al., *Robust Speech Recognition via Large-Scale Weak Supervision*, ICML 2023），ONNX 由 onnx-community 匯出。
* 合唱分部使用 [Duet Arranger](https://github.com/Hikari-Tsai/duet-arranger)（MIT）。
* 歌詞字型為 justfont 的 [jf open 粉圓](https://github.com/justfont/open-huninn-font)（SIL OFL 1.1）。
* 人聲殘響使用 Ghost Note Audio 的 [Cloud Seed](https://github.com/GhostNoteAudio/CloudSeedCore) 演算法（MIT）。本專案與 Ghost Note Audio 無關。

## 法律聲明

本 App 內建呼叫 yt-dlp 下載影音僅供使用者在本機個人使用；下載 YouTube 內容可能違反
YouTube 服務條款，使用者須自行承擔。App 不會上傳或散布任何歌曲資料。

熱門歌單的資料來自各 KTV 業者官網（好樂迪、錢櫃、JOYSOUND、DAM）與 KKBOX 風雲榜，經[KTV 熱門榜單](https://hikari-tsai.github.io/ktv-charts)每天整理一次，版權與商標屬於各業者；本專案與這些業者無關。App 不會直接連到業者網站；試聽是在瀏覽器開啟各音樂平台自己的歌曲頁面，App 不下載也不播放任何試聽音檔。

## 授權

程式碼採 MIT 授權，見 [LICENSE](LICENSE)。第三方元件見 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
