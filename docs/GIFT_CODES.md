# 兌換碼：產生與發送

兌換碼可以送道具點數給玩家。玩家在 App 的個人資料頁**對頭貼點兩下**，貼上兌換碼就能領取。

每個碼都帶有開發者私鑰的 Ed25519 數位簽章。App 裡只有公鑰，所以能分辨碼是不是真的，但沒辦法自己產生兌換碼。兌換不需要連網，也不需要伺服器。

- 程式：`app/lib/services/grant_code.dart`（格式與驗證）、`app/tool/grant_code.dart`（發碼工具）
- 私鑰：`~/.config/karaoke-battle/grant_key.json`，**不在 repo 裡**

## 兩種兌換碼

| 種類 | 怎麼做 | 誰能兌換 |
|---|---|---|
| **專屬碼** | 加上 `--player <玩家 ID>` | 只有那位玩家，一次 |
| **活動碼** | 不加 `--player` | 每個人各一次，例如直播送給觀眾 |

兩種都可以設有效天數和一句留言。

## 發一張兌換碼

在 `app/` 資料夾執行。

### 1. 取得玩家 ID（只有專屬碼需要）

請玩家在個人資料頁對頭貼點兩下，對話框上方「我的 ID」旁邊有「複製」按鈕，請對方複製後傳給你。ID 的格式像這樣：

```
3f2b8c1e-7a4d-4e2b-9c1a-5d6e7f8a9b0c
```

### 2. 產生兌換碼

專屬碼：給一位玩家 100 點，30 天內有效，附一句留言：

```bash
dart run tool/grant_code.dart make --points 100 --player 3f2b8c1e-7a4d-4e2b-9c1a-5d6e7f8a9b0c --days 30 --note "謝謝幫忙測試！"
```

活動碼：每個人可以兌換一次 50 點，7 天內有效：

```bash
dart run tool/grant_code.dart make --points 50 --days 7 --note "直播活動獎勵"
```

| 參數 | 必填 | 說明 |
|---|---|---|
| `--points N` | 是 | 點數，1 到 4,294,967,295 |
| `--player ID` | 否 | 玩家 ID；不填就是活動碼 |
| `--days D` | 否 | 從現在起幾天內有效；不填就是永久有效。兌換碼最晚只能到 2106-02-07（到期時間存成 4 bytes 的 Unix 秒數），天數超過就設為這一天，並在 stderr 提醒 |
| `--note "…"` | 否 | 兌換時顯示的留言，最多 120 bytes（中文大約 40 個字） |

工具會印出一行 `KB1-` 開頭的兌換碼，大約 150 個字元：

```
KB1-AQGiw4aXH04TIAAAAGRrGPuuzkky32fOSqir41_k8c2S9A_muKzo…
```

### 3. 傳給玩家

把整行複製傳給玩家就可以，用 Discord、LINE 或 Email 都行。玩家貼上時，前後夾雜其他文字或被斷行都沒關係，App 會自動找出 `KB1-` 開頭的那一段。

## 在 App 裡發碼（開發模式）

不想開終端機的話，也可以在 App 裡發碼：

1. 打開**開發模式**。
2. 到個人資料頁的「我的背包」，按標題右邊的「**配發兌換碼**」。
3. 填點數；選「活動碼」或「專屬碼」。專屬碼要填玩家 ID，測試時可以按「填入我的 ID」。
4. 視需要填有效天數和留言，按「產生兌換碼」。有效天數下方會顯示到期日；天數超過上限時會提示，並自動設為最晚的 2106-02-07。留言最多 40 個字，超過的部分會自動切掉並提示（表情符號一個佔 4 bytes，所以必要時會再少幾個字，確保不超過 120 bytes）。
5. 兌換碼會顯示在下方，按「複製」就能傳給玩家。跟命令列工具一樣，每一張都會記到 `grants.csv`。

開發模式只存在於開發版（`flutter run` 的 debug 建置），正式版的 App 裡沒有這個介面。App 簽章用的是這台電腦上的 `~/.config/karaoke-battle/grant_key.json`，私鑰不會被編進 App，所以別人自己編譯、打開開發模式，也發不了官方的碼。

**找不到金鑰檔時**：對話框會顯示金鑰應該放的位置，並讓你直接放進去：

- 把 `grant_key.json` 的內容（或裡面 64 個字元的 `seed`）貼進欄位，按「儲存金鑰」；或者
- 按「選擇金鑰檔…」，選你備份的 `grant_key.json`。

App 會檢查 seed 跟公鑰是否一致，再存到正確位置，權限設為只有自己能讀。已經有金鑰檔時不會出現這個選項，也不會覆蓋既有的金鑰。

如果存進去的不是 App 用來驗證的那把（例如測試用的金鑰），對話框會用橘色提醒：用它發出的碼在這個版本不能兌換。

## 檢查一張兌換碼

想確認某張碼的內容，或確認它是不是你發的：

```bash
dart run tool/grant_code.dart show "KB1-……"
```

會列出碼的 ID、點數、對象、有效期限、留言，以及簽章是否由這把私鑰簽出。

## 發碼紀錄

每發一張碼，工具都會在 `~/.config/karaoke-battle/grants.csv` 記一筆：

```
made,id,points,player,expires,note
2026-12-02T06:52:34Z,2c3aa14de0a18efd,100,anyone,2027-01-01T06:52:34Z,"測試用"
```

玩家兌換後，碼的 `id` 會記在對方的 `items.json` 裡，可以用來對帳。

## 玩家兌換時會看到什麼

貼上後會先顯示點數、留言、專屬碼還是活動碼、有效期限。玩家按「兌換」後才入帳，並跳出「收到贈禮！」的動畫。

不能兌換時，會顯示以下原因之一：

| 訊息 | 原因 |
|---|---|
| 這不是完整的兌換碼 | 沒有複製完整，或根本不是兌換碼 |
| 兌換碼驗證失敗 | 不是用正式私鑰簽的，或內容被改過 |
| 這個兌換碼是送給其他玩家的 | 專屬碼的玩家 ID 不符 |
| 這個兌換碼已經過期了 | 超過 `--days` 設定的期限 |
| 這個兌換碼已經兌換過了 | 同一個碼在這份資料裡已經用過 |

## 金鑰

### 備份

`~/.config/karaoke-battle/grant_key.json` 一定要備份，例如存進密碼管理器。

- **弄丟**：不能再發新碼。
- **換一把新的**：已經發出去、還沒兌換的碼會全部失效，因為新版 App 只認新的公鑰。

`.config` 是隱藏資料夾。在 Finder 的家目錄按 `⌘⇧.` 就能看到。

### 在另一台電腦發碼

把 `grant_key.json` 複製到那台電腦的 `~/.config/karaoke-battle/`。在 macOS 或 Linux 上，再把權限改成只有自己能讀：

```bash
chmod 600 ~/.config/karaoke-battle/grant_key.json
```

如果想放在別的位置，用環境變數 `KB_GRANT_KEY` 指定檔案路徑：

```bash
KB_GRANT_KEY=/path/to/grant_key.json dart run tool/grant_code.dart make --points 100
```

### 建立自己的金鑰（自己編譯或 fork 的開發者）

想發自己的兌換碼，要建立自己的金鑰對，並把 App 裡的公鑰換成自己的。官方的私鑰不會公開。

1. 產生金鑰對（在 `app/` 下執行）：

   ```bash
   dart run tool/grant_code.dart keygen
   ```

   私鑰存到 `~/.config/karaoke-battle/grant_key.json`（只有自己能讀），公鑰印在畫面上，是一串 64 個字元的十六進位，例如：

   ```
   public key, for kGrantPublicKeyHex in lib/services/grant_code.dart:
   ca6a8109ac76e3e6e6cc579efc81f4be27c014c734f20a82ba44ebea4367f002
   ```

2. 把這串公鑰貼進 `app/lib/services/grant_code.dart`：

   ```dart
   const kGrantPublicKeyHex = '（你的公鑰）';
   ```

3. 重新編譯 App。公鑰寫在程式碼裡，重新 build 之後才會生效。

4. 照上面「發一張兌換碼」的步驟發碼。工具會用你的私鑰簽章。如果簽章用的私鑰跟程式碼裡的公鑰不是同一對，產生碼時會出現警告。

要注意：

- **已經有金鑰檔時**：`keygen` 會拒絕覆蓋。
  - 想另存一份，用 `KB_GRANT_KEY` 指定別的路徑：
    ```bash
    KB_GRANT_KEY=$HOME/.config/my-fork/grant_key.json dart run tool/grant_code.dart keygen
    ```
    之後 `make` 和 `show` 也要帶同樣的 `KB_GRANT_KEY`。
  - 加 `--force` 會**直接覆蓋**舊的私鑰，用舊私鑰發的碼從此失效。官方發碼用的電腦絕對不要這樣做。
- **金鑰各自獨立**：換成自己公鑰的 App，只認自己私鑰簽的碼。官方發的碼在這個版本不能用，自己發的碼在官方版本也不能用。
- **跟 `items.json` 的校驗密鑰無關**：兌換碼金鑰是一對（私鑰加公鑰），用 `keygen` 產生。`items.json` 的校驗密鑰（`KB_ITEMS_KEY`）是另一回事：它是一串不公開的值，放在 `app/dart_defines.local.json`，建置時帶入，不用 `keygen`，詳見 [BUILD.md](BUILD.md) 的「Build-time key」。兩者互不影響。

### 千萬不要

- 把 `grant_key.json` 放進 repo，或貼到任何公開的地方。
- 把私鑰放進 `dart_defines.local.json`。那裡面的值會被編進 App，等於公開給所有人。

## 常見問題

**產生碼時出現「this key is not the one in kGrantPublicKeyHex」**
用來簽章的私鑰，跟 App 裡的公鑰不是同一對，App 不會接受這張碼。檢查 `KB_GRANT_KEY` 指到的是不是正確的金鑰檔。

**玩家說已經兌換過，但他沒用過**
活動碼是「每份資料一次」。如果玩家在別台電腦用同一個資料夾兌換過，或是從備份還原了資料，就會顯示已兌換。

**玩家重設了資料夾，活動碼可以再兌換一次嗎？**
可以。重設後會產生新的玩家 ID 和全新的 `items.json`。這是已知、可接受的漏洞。真的要防的話，改發專屬碼。

**碼可以撤銷嗎？**
不行。兌換完全離線，App 不會向伺服器查詢。要限制一張碼的影響範圍，就設有效天數。
