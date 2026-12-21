<p align="center">
  <img src="docs/icon.png" width="160" alt="Karaoke Battle">
</p>

<h1 align="center">Karaoke Battle</h1>

<p align="center">
  <a href="#ダウンロード"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/%E3%83%80%E3%82%A6%E3%83%B3%E3%83%AD%E3%83%BC%E3%83%89-macOS%20%7C%20Windows-2EA44F?style=for-the-badge"><img src="https://img.shields.io/badge/%E3%83%80%E3%82%A6%E3%83%B3%E3%83%AD%E3%83%BC%E3%83%89-macOS%20%7C%20Windows-2EA44F?style=for-the-badge" height="36" alt="ダウンロード"></picture></a>
  <br>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest"><img src="https://img.shields.io/github/v/release/Hikari-Tsai/karaoke-battle?label=latest%20release" alt="最新リリース"></a>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases"><img src="https://img.shields.io/github/downloads/Hikari-Tsai/karaoke-battle/total?label=downloads" alt="総ダウンロード数"></a>
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/actions/workflows/build.yml"><img src="https://github.com/Hikari-Tsai/karaoke-battle/actions/workflows/build.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT ライセンス"></a>
</p>
<p align="center"><a href="README.md">中文</a> · <a href="README.en.md">English</a> · <b>日本語</b></p>

手元の PC で動くカラオケ採点システムです。YouTube のリンクを貼り付けるか動画・音声ファイルをドラッグ＆ドロップすると、アプリがローカルで
ボーカル分離、メロディの採譜、参照ピッチの抽出を行います。歌唱中はスクロール式のピアノロールに参照メロディとリアルタイムの
F0 曲線を表示し、歌い終わると音程、リズム、安定感、ビブラート、抑揚、ロングトーンに基づいて定量的なスコアを出します。

<p align="center"><img src="docs/media/guide.gif" width="720" alt="ガイドボーカルで歌唱中：スクロールするピアノロールに参照メロディとリアルタイムのピッチ曲線"></p>

<p align="center"><sub>デモ曲：多帕 Topa「冬天．我們不說再見」</sub></p>

* macOS（Universal、Apple Silicon + Intel）と Windows x64 に対応した、Flutter デスクトップアプリ + C++ ネイティブエンジンです。
* すべてのモデルは初回実行時に Hugging Face の `aaatmy/*` からダウンロードされ、SHA-256 で検証されます。インストーラーにモデルは含まれません。起動のたびにモデルがそろっているか確認し、足りない・壊れている場合はダウンロードし直してからライブラリに入ります。
* Windows では CUDA を主な高速化経路としています（自動検出し、不足している場合はドライバーのインストールを案内して CUDA ランタイムをダウンロードします）。
  フォールバックは DirectML と CPU です。macOS は CPU を使用します（一部のモデルでは CoreML を試行します）。フォールバックは採点の精度には影響せず、曲の準備の速度にのみ影響します。

## ダウンロード

<p align="center">
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest/download/KaraokeBattle-macos-universal.dmg"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/macOS-Apple%20Silicon%20%2B%20Intel-F2F2F2?style=for-the-badge&logo=apple&logoColor=black&labelColor=D9D9D9"><img src="https://img.shields.io/badge/macOS-Apple%20Silicon%20%2B%20Intel-000000?style=for-the-badge&logo=apple&logoColor=white&labelColor=1F1F1F" height="44" alt="macOS 版をダウンロード（Apple Silicon + Intel）"></picture></a>
  &nbsp;
  <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases/latest/download/KaraokeBattle-windows-x64.zip"><picture><source media="(prefers-color-scheme: dark)" srcset="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4?style=for-the-badge&labelColor=005A9E&logo=data:image/svg%2bxml;base64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0id2hpdGUiPjxwYXRoIGQ9Ik0wIDBoMTEuMnYxMS4ySDB6TTEyLjggMEgyNHYxMS4ySDEyLjh6TTAgMTIuOGgxMS4yVjI0SDB6TTEyLjggMTIuOEgyNFYyNEgxMi44eiIvPjwvc3ZnPg=="><img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4?style=for-the-badge&labelColor=005A9E&logo=data:image/svg%2bxml;base64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0id2hpdGUiPjxwYXRoIGQ9Ik0wIDBoMTEuMnYxMS4ySDB6TTEyLjggMEgyNHYxMS4ySDEyLjh6TTAgMTIuOGgxMS4yVjI0SDB6TTEyLjggMTIuOEgyNFYyNEgxMi44eiIvPjwvc3ZnPg==" height="44" alt="Windows 版をダウンロード（10／11 x64）"></picture></a>
</p>

<p align="center">無料・オープンソース（MIT）· <a href="docs/INSTALL.md">インストール手順</a> · <a href="https://github.com/Hikari-Tsai/karaoke-battle/releases">すべてのバージョンと更新履歴</a> · <a href="docs/PRIVACY.ja.md">プライバシーポリシー</a></p>

<p align="center"><sub>macOS：DMG を開いてアプリを「アプリケーション」へドラッグ。初回はアプリを右クリック →「開く」。<br>Windows：解凍して <code>karaoke_battle.exe</code> を実行。初回起動時にモデル（約 500 MB）を自動でダウンロードします。</sub></p>

## 機能

以下はすべて実際にアプリを操作して録画した画面です（デモ曲は Josh Woodward の「Swansong」、CC BY）。GIF に音声はありません。

### どんな曲もカラオケに

YouTube のリンクを貼るか動画・音声ファイルをドロップするだけ。アプリがバックグラウンドでボーカルを分離して伴奏を作り、メロディの音符と基準ピッチを書き起こします。終わればすぐ歌えます。複数の曲をまとめて準備することもできます。

<p align="center"><img src="docs/media/add-song.gif" width="720" alt="YouTube のリンクを貼るとバックグラウンドで曲を準備"></p>

### どの音を外したかがすぐわかる

スクロールするピアノロールに原曲の音符がすべて表示され、自分の音程がリアルタイムに線で描かれます。緑は正確、黄色は惜しい、赤は外れ。ひと目で分かります。歌った音ごとに音ゲーのような PERFECT／GREAT／GOOD／MISS の判定も表示されます（右上の星ボタンでオフにできます）。

<p align="center"><img src="docs/media/sing.gif" width="720" alt="歌唱画面：スクロールするピアノロール、リアルタイムの音程ライン、判定表示と歌詞"></p>

### AI 音域キーボードとワンクリック移調

ダッシュボードのピアノ鍵盤に曲の音域がそのまま塗られ、男性・女性の歌いやすい音域と並べて、このキーが誰向きか、高いか低いかを教えてくれます。録音前でもマイクに向かって何音か歌えば、出せた音に鍵盤上でオレンジの点が付き、自分の音域と曲の音域をすぐ見比べられます。「ワンクリック移調」で男性・女性・自分の音域を選ぶと、伴奏・音符・鍵盤がそろって合うキーへ移ります。録音中は楽譜の音（青）と歌っている音（オレンジ）がリアルタイムに光ります。

<p align="center"><img src="docs/media/voice-range.gif" width="720" alt="音域キーボード：曲の音域を男性・女性の歌いやすい音域と見比べ、音階を歌って自分の音域を測り、ワンクリック移調で自分の音域へ移す"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### キー変更とボーカルリターン

キーを変えると伴奏と基準の音符が一緒に移調されます（録音中はロックされ、1 回の録音は 1 つのキーです）。右上のボーカルリターンで自分の声を音楽と一緒にヘッドホンへ返せます（OBS でアプリの音声をキャプチャすれば配信にも声が乗ります）。ホールリバーブも掛けられます。

<p align="center"><img src="docs/media/key-voice.gif" width="720" alt="キーを上げると伴奏と音符が一緒に移調し、ボーカルリターンで自分の声と音楽をヘッドホンに送り、ホールリバーブをかけてミックスを調整する"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### スコアとシェアカード

歌い終わるとすぐ、0〜100 点の総合得点、D〜SSS のランク、6 項目のサブスコアが出ます。音程とリズムが合っていれば 80 点前後、S（91 点以上）には音程もリズムも安定した歌唱が必要で、歌詞の間違いは減点されません。ワンクリックでシェア用のカードにして X、Instagram、Threads に投稿できます。各サブスコアの ⓘ で採点方法と上達のコツを確認できます。MV を背景に、スクロールする音符・自分の音程ライン・歌詞・判定を重ね、最後に得点を表示する 1080p の歌唱動画も書き出せます。歌った記録はすべてライブラリに残り、最高点もひと目でわかります。

<p align="center"><img src="docs/media/results.gif" width="720" alt="歌い終わると総合得点、ランク、6 つのサブスコアが表示され、シェアカードを作り、1080p の歌唱動画を書き出す"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### 音ゲー風の判定表示

歌唱中もリプレイでも、音ゲーのように再生位置で PERFECT／GREAT／GOOD／MISS の判定が表示されます。歌唱中の判定はタイミングだけを見るので歌い出した瞬間に表示され、FAST／LATE のタグが付きます。リプレイではタイミングと音程の両方を見て HIGH／LOW も付くので、早い・遅い・高い・低いがひと目で分かります。リプレイは zip（採点データと歌声の録音）に書き出して友達に送れ、相手は読み込むだけであなたの歌唱を見られます。リプレイではリバーブのオン・オフや量をその場で変えられ、MIX スライダーで声と音楽のバランスを調整できます。

<p align="center"><img src="docs/media/replay.gif" width="720" alt="リプレイで再生ライン上に PERFECT・GREAT・GOOD・MISS の判定が表示され、FAST／LATE と HIGH／LOW でタイミングと音程のどちらがずれたかが分かり、リバーブと MIX をその場で調整"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### デュエットモード

歌唱画面の録音ボタンの横にある「デュエット」を押し、「A パートを歌う」か「B パートを歌う」を選びます。アプリが [Duet Arranger](https://huggingface.co/aaatmy/duet-arranger) モデルで歌詞とタイミングからパートを自動で分けます。どの行を一緒に歌うか、どこで交代するかをモデルが判断し、二人の歌う長さがほぼ同じで、短すぎる区間がなく、間で交代するように割り振ります（初回使用時にダウンロード、約 650 KB）。歌詞の各行には「あなた」（金）、「相手」（青）、「一緒に」（緑）のタグが付き、ピアノロールの上に同じ色の帯が表示され、相手の区間は暗くなります。「相手パートは原曲の歌手が歌う」にチェックすると、相手の行では原曲が流れ、原曲の歌手とデュエットしている感覚で歌えます。判定と採点は自分の行と一緒に歌う行だけなので、相手の行に MISS は出ません。結果画面には「デュエット・A パート」と表示されます。

<p align="center"><img src="docs/media/duet.gif" width="720" alt="デュエットを押して A パートを歌うを選ぶと、歌詞に金のあなた、青の相手、緑の一緒にのタグが付き、ピアノロール上に帯が現れ、音符も同じ色になって相手の区間が暗くなり、録音中は自分の行と一緒に歌う行だけに判定が出て、結果画面にデュエット・A パートと表示される"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### 対戦

友達から届いたリプレイを対戦相手にできます。「リプレイ/対戦」画面でそのリプレイのカードの「対戦」を押すと、相手の音程が水色の線になってピアノロールに流れ、自分のキーに自動で合わせられます。ロール上の対戦ボードが音程の命中率をリアルタイムで比べてリードやビハインドを % で示し、その下で綱引きバーが動きます。歌い終わると結果画面に「対戦結果」カードが加わり、正式な総合得点で勝利・惜敗・引き分けを決め、6 つの項目を並べて比較します。「再戦」を押せばすぐにもう一度対戦できます。対戦できるのは、持ち主が書き出し時に「挑戦を受け付ける」にチェックしたリプレイだけです。デュエットモードで対戦すると、相手はもう一方のパートを歌います。

<p align="center"><img src="docs/media/battle.gif" width="720" alt="リプレイ/対戦画面で友達のリプレイの対戦を押すと、録音中は自分の音程線と相手の水色の線が同じピアノロールに流れ、対戦ボードが綱引きバーでリードを示し、対戦結果カードに勝利、91.2 : 88.6 と 6 項目の比較が表示される"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### アイテム

実績、毎日のログインボーナス、配信での視聴者の応援でアイテムポイントがたまり、プロフィールの「マイバッグ」でアイテムと交換できます。基本アイテムは毎日 05:00 に無料で補充されます。

* **チューニングの杖**（毎日 5 本まで補充）：結果画面で外した音にチェックを入れて「杖を使う」を押すと、確定する前に予想される得点とランクの変化が表示されます。直した音は金色に光り、音程とタイミングが完璧になって採点し直されます。元の得点は残り、リセットもできます。
* **共鳴の結界**（毎日 2 個まで補充）：録音前に展開すると、その録音では音程の許容範囲とタイミングの判定幅が 2 倍になり、すべての音符に水色の光が付きます。
* **弱点メガネ**（永久）：音符ごとの分析に「杖 +点」の列が加わり、どの音を直すと得かが分かります。

<p align="center"><img src="docs/media/items.gif" width="720" alt="マイバッグにアイテムポイントとチューニングの杖、共鳴の結界、弱点メガネが表示され、歌唱画面で共鳴の結界を展開すると全音符に水色の光が付き、結果画面で 3 つの音に杖を使うと予想 88.6 → 91.4、A → S が出て音符が金色になる"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### 視聴者の応援と OBS セトリ

「配信ツール」の「視聴者の応援」をオンにして、ECPay（綠界）、O'Pay（歐付寶）、YouTube のライブ配信をつなぎます（スーパーチャットを読み取り、API キーは不要です。初回は自分のチャンネルからチャットに確認コードを書き込みます）。視聴者から支援が届くと、最後に歌った曲に NT$150 ごとに 1 点が加算され、全画面の応援アニメーションで得点が上がり、ランクも更新されて「応援 +N」が付きます。自分にもアイテムポイントが入ります。OBS に「ブラウザ」ソースを追加してセトリのウェブページのアドレスを貼れば、今日歌った曲と得点、応援のエフェクトが配信画面に表示されます。配信ソフトの起動中は、画面上のアドレスやファイルのパスが自動で隠されます。

<p align="center"><img src="docs/media/cheer.gif" width="720" alt="配信ツール画面に NT$489 の YouTube スーパーチャットが届き、全画面の応援アニメーションで最後の曲が 88.6 A から 91.6 S に上がり、画面と OBS セトリのウェブページに応援 +3 が表示される"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### 実績とプロフィール

サイドバー最上部の「プロフィール」には、リズムに合わせて歌うちびキャラのアバターがいて、これまでの最高ランクのステッカーが貼られています。その下の実績は、はじめの一歩・積み重ね・実力・評価コレクション・配信・対戦・隠し実績などのカテゴリに分かれ、多くは銅・銀・金の 3 段階です。解除すると全画面のアニメーションが流れ、隠し実績は達成するまで「???」としか表示されません。たまったポイントはアイテムと交換できます。

<p align="center"><img src="docs/media/achievements.gif" width="720" alt="プロフィール画面で SS ステッカー付きのちびキャラが歌い、実績の統計と銅・銀・金の重なったカードが表示され、全画面で毎日一曲のゴールドが解除され、続いて隠し実績の夜ふかしが解除される"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### AI歌唱アドバイス

結果画面で「AI歌唱アドバイス」を押すと、今回の歌唱を Markdown ファイルにまとめます。歌詞の行ごとの音程とリズム、高音域・低音域の出来、ロングトーン、以前の歌唱との比較に、AI への指示が付いています。ダウンロードまたはコピーして Claude・ChatGPT・Gemini などの AI アシスタント（大規模言語モデル）に貼り付けると、歌詞と時間を引用した歌唱アドバイスと練習方法がもらえます。設定に自分の Claude か OpenAI の API キーを入力しておけば、「AI に聞く」を押すだけでアプリ内にアドバイスが表示されます。キーが未入力のときは、入力画面に案内してから続行します。ファイルには採点データと歌詞だけが入り、録音は含まれません。「AI に聞く」を押さない限り、アプリがどこかへ送信することはありません。AI の利用では LLM のトークンを少し消費します。

<p align="center"><img src="docs/media/ai-advice.gif" width="720" alt="AI歌唱アドバイスを押して分析ファイルをダウンロードし、AI アシスタントに貼り付けると、歌詞と時間を引用した 3 つのアドバイスが返ってくる"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### 音符を手で直せる

「音符を編集」を押し、音符を上下にドラッグすれば直せます。ドラッグ中は正弦波で音程を試聴できます（GIF では聞こえません）。いつでも自動採譜の結果に戻せます。

<p align="center"><img src="docs/media/edit-notes.gif" width="720" alt="「音符を編集」を押し、採譜を誤った音符を原曲ボーカルの音程までドラッグし、自動採譜の結果に戻す"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

### 歌詞の読み込みと編集

YouTube の動画に字幕があればそのまま歌詞になり、丸ゴシック体（jf open 粉圓）で表示します。中国語、かな、英語のどれも読みやすい書体です。字幕がない動画やローカルファイルでは、次から選べます。

* **字幕ファイルを読み込む**：SRT・VTT・LRC。
* **歌詞を貼り付け（AI 同期）**：1 曲分を貼り付けると自動でタイミングを合わせます。既定では曲の準備で取り出した音符を使い（数秒で完了）、「AI で聞き取り」を選ぶと歌詞を聞き取ってから合わせます。
* **AI で字幕を作成**：OpenAI Whisper 音声認識。歌唱言語は自動判定、手動指定も可。モデルは初回使用時に確認してからダウンロードします（Windows は約 6.2 GB で GPU 実行、Mac は int8 版約 1.8 GB で CPU 実行）。
* **自分で入力**。

<p align="center"><img src="docs/media/lyrics.gif" width="720" alt="字幕がない曲の 4 つの歌詞ソース：字幕ファイルの読み込み、歌詞の貼り付け、AI で作成、自分で入力。貼り付けた歌詞は音符で自動的にタイミングが合い、再生すると 1 文字ずつ色が付く"></p>

<p align="center"><sub>このクリップはイメージで、実際の操作を録画したものではありません。</sub></p>

プレビューの歌詞ボタンにも同じ項目があり、◀ ▶ で字幕を早めたり遅らせたりできます（二重矢印は 0.5 秒）。曲メニューの「歌詞を編集…」では文字と時間を 1 行ずつ直せます。再生しながら各行の頭で Enter を押して打点するほか、全体をずらす、行の分割・結合、SRT・LRC での書き出しもできます。元の YouTube 字幕は残るので、いつでも戻せます。

<p align="center"><img src="docs/media/lyrics-editor.gif" width="720" alt="歌詞エディタ：再生しながら各行で Enter を押して打点し、SRT・LRC に書き出し"></p>

### 人気曲

左の「人気曲」タブでは、ホリデイKTV・銭櫃（キャッシュボックス）・JOYSOUND・DAM のリクエストランキングと KKBOX のシングルランキングを、毎日更新される[KTV ランキング](https://hikari-tsai.github.io/ktv-charts)から表示します。「VTuber カバー」タブでは台湾の VTuber がよくカバーする曲を表示し、各 VTuber のカバー動画をすぐ開けます。言語・ジャンル・日間／週間／月間を切り替えて、順位・前週からの変動・曲名・歌手・集計期間を表示します。各曲にはジャンル・BPM・発売年・レーベルと、小さな鍵盤スケール上に描いたサビの音域も表示されます。自分の音域を測っていればその下に重ねて表示し、歌えるかどうかを色で示します（マウスを重ねると何キー移調するとよいかが分かります）。何を歌うか迷ったときに便利です。配信サービスにある曲には「試聴」メニューがあり、Apple Music・Spotify・KKBOX の曲ページをブラウザで開けます。「YouTube で検索」ボタンもあります。ランキングはこのパソコンに保存され、オフラインのときは前回の内容を表示します。各タブの最後に公式サイトのランキングへのリンクがあります。

## アーキテクチャ

詳細は [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)（英語）、[docs/BACKENDS.md](docs/BACKENDS.md)（英語）、[docs/BUILD.md](docs/BUILD.md)（英語）をご覧ください。

| レイヤー | 内容 |
| --- | --- |
| `app/` | Flutter UI：曲ライブラリ、曲の準備パイプライン、歌唱画面（スクロール MIDI + リアルタイム F0）、結果、設定；Dart 採点モジュール |
| `engine/` | C++17 エンジン（dart:ffi）：ONNX Runtime の動的ロード、MDX-Net 分離、GAME 採譜、SwiftF0 ピッチ、miniaudio によるリアルタイム音声と再生クロック、signalsmith-stretch によるキー変更 |
| `scripts/` | ORT、sidecar（yt-dlp / ffmpeg / deno）、CUDA pack のバージョン一覧とダウンロードスクリプト |
| `.github/workflows/` | macOS universal と Windows の CI パッケージング |

## モデル

| モデル | 用途 | 作者 | ライセンス |
| --- | --- | --- | --- |
| [aaatmy/game-large-onnx](https://huggingface.co/aaatmy/game-large-onnx) / [game-small-onnx](https://huggingface.co/aaatmy/game-small-onnx) | ボーカルの MIDI 変換（GAME 1.0 Large / Small） | Team OpenVPI | 重み CC BY-NC-SA 4.0（非商用）、コード MIT |
| [aaatmy/uvr-mdx-net-onnx](https://huggingface.co/aaatmy/uvr-mdx-net-onnx) | ボーカル分離 Kim_Vocal_2 | KimberleyJensen（UVR 経由で配布） | ライセンスファイルなし；作者による公開の許諾表明 |
| 同上 | 伴奏分離 UVR-MDX-NET-Inst_HQ_4 | UVR コア開発者 Anjok07、aufr33 | MIT（UVR の表記に準拠） |
| [aaatmy/swift-f0-onnx](https://huggingface.co/aaatmy/swift-f0-onnx) | リアルタイム・オフライン F0 | Lars Nieradzik | MIT |
| [aaatmy/beat-this-onnx](https://huggingface.co/aaatmy/beat-this-onnx) | 拍・小節頭・BPM（拍線、メトロノーム） | CPJKU（Foscarin、Schlüter、Widmer） | MIT |
| [aaatmy/kuromoji-ipadic-pack](https://huggingface.co/aaatmy/kuromoji-ipadic-pack) | 日本語歌詞のローマ字表記（日本語歌詞がある場合のみダウンロード） | kuromoji.js（Takuya Asano）、mecab-ipadic（NAIST） | Apache-2.0、IPADIC 条項 |
| [aaatmy/duet-arranger](https://huggingface.co/aaatmy/duet-arranger) | デュエットとデュエット対戦の A／B パート分け（小さな木モデル 2 つ、初回使用時にダウンロード） | Hikari-Tsai | MIT |
| [aaatmy/whisper-large-v3-onnx](https://huggingface.co/aaatmy/whisper-large-v3-onnx) | 字幕のない曲の歌詞認識と、貼り付けた歌詞のタイミング合わせ（Whisper large-v3、任意、初回使用時にダウンロード） | OpenAI | Apache-2.0 |

GAME・MDX-Net・SwiftF0 のミラーは上流の公式ファイルをそのままコピーしたもので（再学習・量子化・再エクスポートは行っていません）、manifest と SHA-256 を追加しているだけです。Whisper のミラーは onnx-community による openai/whisper-large-v3 の ONNX エクスポート（int8 量子化版を含む）をそのままコピーしたものです。
GAME の重みは非商用ライセンスのため、アプリ全体の利用もその条項の制約を受けます。

## 採点

歌唱終了後、録音した F0 曲線を原曲の歌声（GAME の音符と SwiftF0 の参照曲線）と整列させて比較し、6 項目のサブスコアを算出します：
**音程**（Raw Chroma Accuracy）、**リズム**（音ゲーのように音符ごとに PERFECT／GREAT／GOOD／MISS を判定、判定幅は BPM で拡縮）、**安定感**、
**ビブラート**、**抑揚**（エネルギー曲線の相関）、**ロングトーン**。これらの加重合計を 0〜100 点に換算し、D〜SSS のランクを出します。音程とリズムが合っていれば 80 点前後、上手なら 85 点以上、S（91 点以上）には音程もリズムも安定した歌唱が必要です。歌詞は認識しないので、歌詞の間違いや忘れた部分をハミングしても減点されません。採点ルールが変わったときは、過去の録音を保存済みの音高から自動で再採点するので、新旧の点数をそのまま比べられます。

歌唱中の判定は遅延を短くするためタイミングだけを見て（FAST／LATE）、リプレイの判定はタイミングと音程の両方を見ます（HIGH／LOW も付きます）。表示のみで、点数は歌い終わった後に録音全体から採点した結果です。

設計上のポイントは三つです：**オクターブ違いは同じ音とみなす**（1 オクターブ上や下で歌っても正解）、**全体の移調を許容する**
（全曲で一つの半音シフト量のみを使用し、自動推定）、そして**原曲歌唱のポルタメントと GAME の採譜誤差を許容する**ことです。各 frame
の目標には原曲の F0 曲線と GAME の音符ピッチの両方があり、どちらかに合っていれば正解とします。原曲に合わせて音を滑らせても、音をまっすぐ歌っても構いません。
整列手法、指標の定義、数式、キャリブレーション結果の詳細は [docs/SCORING.ja.md](docs/SCORING.ja.md) をご覧ください。

## インストールと使い方

上の「[ダウンロード](#ダウンロード)」から DMG または zip をダウンロードしてインストールしてください。macOS では初回、アプリを右クリックして「開く」を選んでください（未公証のため）。Windows では SmartScreen で「実行」を選んでください。
初回起動時にモデル（約 500 MB）と外部ツールをダウンロードします。Windows では CUDA ランタイムのダウンロードも選択できます。
曲を追加（YouTube リンクまたはファイルのドラッグ＆ドロップ）したら曲の準備が終わるまで待ち、「プレビュー」を押して歌唱画面に入ります。先にガイドボーカルや伴奏を聴きながらピアノロールを確認でき、ヘッドホンを着けて「録音開始」を押すと採点が始まります。歌唱画面右上のマイクボタンを押すとパネルが開き、ボーカルリターンをオンにすると自分の声が音楽と一緒に出力されます。同じパネルでホールリバーブのオン／オフとミックスを調整でき、リプレイにも適用されます。隣の星ボタンでリアルタイム判定のオン／オフを切り替えられます（初期設定はオン）。新しいバージョンが出ると、左のナビゲーション下部の「このアプリについて」に吹き出しが表示されます。録音・採点・書き出したリプレイファイルは常にドライの声を使います。採点が完了しなかった場合は、ライブラリで曲を展開し、歌唱記録の横の「採点する」を押すと採点し直せます。
手順の詳細、データの保存場所、よくある質問は [docs/INSTALL.md](docs/INSTALL.md)（中国語）をご覧ください。

## ビルド

```bash
# エンジン（macOS、universal）
scripts/fetch_ort.sh
cmake -S engine -B engine/build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build engine/build -j

# App
cd app && flutter pub get && flutter run -d macos
```

開発モードでは、アプリが自動的に `engine/build/` からエンジンを、`engine/third_party/onnxruntime/` から ORT を探します。

## 問題の報告と協力

いちばん大事なテストは実際に歌って使うことです。問題があればアプリ左側のナビゲーションの一番下にある「問題を報告」を押すか、[Issues](https://github.com/Hikari-Tsai/karaoke-battle/issues) に報告してください。報告に書く内容やコードでの貢献については [CONTRIBUTING.ja.md](CONTRIBUTING.ja.md) を参照してください。

## 謝辞

### 早期テスター

正式版の前にテストに参加し、問題を報告してくれた仲間の皆さんに感謝します。

* **天櫻咲樂**（[YouTube](https://www.youtube.com/@sakura-0327)・[X](https://x.com/Huayu_Sakura)・[Twitch](https://www.twitch.tv/mayurasakura)）：50XX シリーズの GPU でテスト。GPU のテンソル演算のバグ、CPU／GPU 切り替えのバグ、録画時の字幕カードのバグを発見。編集モードの UI と採点アルゴリズムを提案し、ランキングのアイデアをくれました。配信での実地テスト。
* **多帕**（[YouTube](https://www.youtube.com/@Topa1120.channel)・[X](https://x.com/topa1120)・[Twitch](https://www.twitch.tv/topa_1120)）：yt-dlp のエラーを発見。30XX と 50XX シリーズの GPU でテスト。採点アルゴリズムとハイスコア更新タイミングを提案し、歌詞の自動アライメントのアイデアをくれました。配信での実地テスト。
* **可樂月月**（[YouTube](https://www.youtube.com/@colamoonie)・[X](https://x.com/colamoonie)・[Twitch](https://www.twitch.tv/colamoonie)）：歌詞の In／Out の提案と改善、歌詞の手動読み込み機能の追加、Whisper による歌詞起こしのアイデア。処理中にキャンセルするとフリーズするバグ、曲ごとの音量差、一部の状況で F0 が正しく描画されない問題を発見。
* **妮亞露**（[YouTube](https://www.youtube.com/@Nyaru_NeSh1)・[X](https://x.com/Nyaru_nesh1)・[Twitch](https://www.twitch.tv/nyaru_nesh1)）：30XX シリーズの GPU でテスト。一部の曲で準備が止まってしまう問題、録音時の体感遅延、「もう一度歌う」で設定がリセットされる問題を発見。歌詞を読み込むときに出典を示す、削除時に完全削除を確認する、ダウンロード失敗時に「再ダウンロード」ボタンを表に出す、というアイデアをくれました。ダウンロードした曲どうしの音量差が大きいことを発見し、バックグラウンドでのマスタリング処理を提案。
* **貝拉子**（[X](https://x.com/NigNigt)・[Twitch](https://www.twitch.tv/belarco_)）：FFmpeg のダウンロード先のバージョンとパスの問題を発見。
* **東爺**：パスに中国語の文字があると動かないバグを発見。
* **あはあは**（[YouTube](https://www.youtube.com/@ahaaha0725)・[X](https://x.com/ahaaha0725)）：リプレイの音量調整機能、ピアノロール左側の鍵盤表示、プレビューでのピッチ検出と練習モード。リプレイ時の全体音量バーを提案。伴奏／ガイドボーカル切り替え時の遅延（同時読み込みとバックグラウンド変換で解消）、AI 字幕や手入力の歌詞にローマ字が付かない問題を発見。MIDI ガイドを提案。台湾語の曲でテスト。キー変更を ±12 まで広げる上級モードを追加。歌詞ノートの UI のアイデアを提供。キーを変えて録音した歌唱のリプレイで音程の線がずれる表示のバグと、リプレイで伴奏を原曲や MIDI に切り替えられない問題を発見。
* **皮卡**：原曲でのバックテスト、ハウリング検出、リプレイの遅延問題。
* **羽之扉扉**（[YouTube](https://www.youtube.com/@uchififi)・[X](https://x.com/uchi_fifi)・[Twitch](https://www.twitch.tv/uchififi)）：練習モードと本番モードが紛らわしい問題を発見。
* **魷魷已損壞**（[YouTube](https://www.youtube.com/@yuyu4vtuber)・[X](https://x.com/yuyu_vtuber)・[Twitch](https://www.twitch.tv/yuyu4vtuber)）：自分で用意した伴奏を読み込むアイデアを提供。
* **莓子熊**（[YouTube](https://www.youtube.com/@mecokuma)・[X](https://x.com/mecokuma)）：セトリ、OBS 連携、曲の非表示、MV のオフなどの機能を提案。

GitHub で問題を報告してくれたユーザーの皆さんにも感謝します：tobiki1205（[#6 無法下載](https://github.com/Hikari-Tsai/karaoke-battle/issues/6)）、evelyn1030118（[#5 延遲測量沒有發出咖咖聲音](https://github.com/Hikari-Tsai/karaoke-battle/issues/5)）、dainanavt87-bit（[#4 無法更新 yt-dlp](https://github.com/Hikari-Tsai/karaoke-battle/issues/4)）。

### モデルとライブラリ

引用形式の全文（BibTeX を含む）と各上流の要件は [docs/CITATIONS.md](docs/CITATIONS.md)（中国語）をご覧ください。

* **GAME 1.0 Small / Large**（メロディ採譜モデル）by **Team OpenVPI**、
  出典 [openvpi/GAME v1.0.3](https://github.com/openvpi/GAME/releases/tag/v1.0.3)、
  ライセンス [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)。
  モデルは yqzhishen が公開し、データのアノテーションは 挚彬Club、YQ之神、小狼、幽寂 が提供しました。本アプリは公式の ONNX ファイルを改変せずに使用しています。openvpi による承認を受けたものではありません。
* **[Kim_Vocal_2](https://github.com/KimberleyJensen/kmdx-net_music-source-separation)**（ボーカル分離）by **KimberleyJensen**。独自に学習され、UVR 経由で配布されています。上流にライセンスファイルはなく、作者の
  [公開の許諾表明](https://github.com/KimberleyJensen/kmdx-net_music-source-separation/issues/3)（2026-10-02）に基づいて使用しています。
* **UVR-MDX-NET-Inst_HQ_4**（伴奏分離）by **[Ultimate Vocal Remover](https://github.com/Anjok07/ultimatevocalremovergui)** コア開発者 **Anjok07 と aufr33**（MIT、UVR のクレジット表記要件に従っています）。
* MDX-Net のアーキテクチャと学習コードは **[kuielab](https://github.com/kuielab/mdx-net)** によるものです（Choi et al., *TFC-TDF-U-Net*, ISMIR 2020；Kim et al., *KUIELab-MDX-Net*, MDX Workshop @ ISMIR 2021）。
  エンジンの分離コードは [python-audio-separator](https://github.com/nomadkaraoke/python-audio-separator)（MIT）から移植しました。
* **[SwiftF0](https://arxiv.org/abs/2508.18440)** by Lars Nieradzik（*SwiftF0: Fast and Accurate Monophonic Pitch Detection*, arXiv:2508.18440, 2025）。
* 採点指標の定義は **[mir_eval](https://github.com/craffel/mir_eval)**（Raffel et al., ISMIR 2014）とメロディ抽出の評価に関する文献（Poliner et al. 2007；Salamon et al. 2014）に基づいています。
  リアルタイムのピッチ追跡には **MPM**（McLeod & Wyvill, ICMC 2005）を、整列には Sakoe-Chiba バンド付き DTW（1978）を使用しています。
* キー変更には [Signalsmith Stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch)、音声 I/O には [miniaudio](https://github.com/mackron/miniaudio)、推論には [ONNX Runtime](https://onnxruntime.ai) を使用しています。
* 歌詞認識には **[OpenAI Whisper](https://github.com/openai/whisper)** large-v3（Radford et al., *Robust Speech Recognition via Large-Scale Weak Supervision*, ICML 2023）を使用しています。ONNX は onnx-community によるエクスポートです。
* デュエットのパート分けには [Duet Arranger](https://github.com/Hikari-Tsai/duet-arranger)（MIT）を使用しています。
* 歌詞の書体は justfont の [jf open 粉圓](https://github.com/justfont/open-huninn-font)（SIL OFL 1.1）です。
* ボーカルのリバーブには Ghost Note Audio の [Cloud Seed](https://github.com/GhostNoteAudio/CloudSeedCore) アルゴリズム（MIT）を使用しています。本プロジェクトは Ghost Note Audio とは無関係です。

## 法的事項

本アプリに組み込まれた yt-dlp による動画・音声のダウンロードは、ユーザーがローカルで個人的に利用する目的に限ります。YouTube コンテンツのダウンロードは
YouTube の利用規約に違反する可能性があり、その責任はユーザー自身が負うものとします。アプリが楽曲データをアップロードまたは配布することはありません。

人気曲タブのデータは各カラオケ事業者の公式サイト（ホリデイKTV、銭櫃、JOYSOUND、DAM）と KKBOX のランキングを[KTV ランキング](https://hikari-tsai.github.io/ktv-charts)が毎日 1 回まとめたもので、データと商標は各社に帰属します。本プロジェクトはこれらの事業者とは無関係です。アプリが事業者のサイトに直接アクセスすることはありません。試聴は各音楽サービス自身の曲ページをブラウザで開くもので、アプリが試聴音源をダウンロード・再生することはありません。

## ライセンス

コードは MIT ライセンスです。[LICENSE](LICENSE) をご覧ください。サードパーティのコンポーネントについては [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) をご覧ください。
