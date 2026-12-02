# 道具資料的校驗碼（items.json 防竄改）

道具和道具點數存在玩家電腦上資料夾裡的 `items.json`。為了擋住用文字編輯器直接改數字，每次存檔時 App 都會附上一個校驗碼，下次開啟時重新驗證。

- 程式：`app/lib/services/signed_json.dart`（簽章與驗證）、`app/lib/services/items.dart`（讀檔與存檔）
- 測試：`app/test/services/items_integrity_test.dart`

> 這是**簡易**防護。密鑰在 App 裡，願意逆向分析 App 的人還是挖得出來。它只擋手動修改檔案，不擋刻意破解。

## 檔案長什麼樣子

```json
{
  "spent": 0,
  "bonus": 91191,
  "refilled_day": "2026-12-02",
  "owned": { "tuningWand": 5, "resonanceField": 2 },
  "used": { "resonanceField": 1 },
  "sig": "3db46b62…（64 個十六進位字元）"
}
```

資料夾裡相關的檔案：

| 檔案 | 用途 |
|---|---|
| `items.json` | 道具資料，最後一個欄位 `sig` 是校驗碼 |
| `items.json.bak` | 每次存檔都寫一份，內容跟 `items.json` 完全相同，作為備份 |
| `items.json.edited` | 只有在偵測到竄改、而且沒有可用備份時才會出現，保留被改過的檔案方便調查 |

## 校驗碼怎麼算

1. 拿掉 `sig`，把其餘欄位依鍵名排序，轉成不含空白的 JSON。這樣不論欄位順序、縮排怎麼變，同樣的內容都會得到同樣的結果。
2. 以 `密鑰:items` 當 HMAC 的鑰匙，算出 HMAC-SHA256。
3. 把結果填進 `sig`。

驗證時用同樣的方法重算一次，跟 `sig` 比對。沒有密鑰就算不出正確的 `sig`，所以改了內容也補不回對的校驗碼。

## 開啟 App 時會發生什麼

依序檢查，用第一個符合的結果：

| 狀況 | 處理方式 | 提示玩家 |
|---|---|---|
| `items.json` 的校驗碼正確 | 正常載入 | 無 |
| `items.json` 沒有校驗碼，而且這台電腦**還沒**開始簽章（舊版升級上來） | 信任並載入，馬上補上校驗碼 | 無 |
| `items.json` 被改過、讀不到，或在已經開始簽章後卻沒有校驗碼；但 `.bak` 正確 | 還原成 `.bak` | 「道具資料被修改過」：已還原成上次儲存的內容 |
| 找不到 `items.json`，但 `.bak` 正確（存到一半中斷） | 還原成 `.bak` | 無 |
| 找不到 `items.json`，也沒有 `.bak` | 第一次使用，從頭開始 | 無 |
| `items.json` 和 `.bak` 都不可用 | 道具和額外點數（每日、應援、兌換碼）重新開始，被改的檔案另存成 `items.json.edited` | 「道具資料被修改過」：已重新開始 |

成就點數不存在 `items.json` 裡，所以都不受影響。

載入後 App 會馬上重存一次，讓檔案和備份都回到正確狀態。

## 舊版升級

舊版的 `items.json` 沒有校驗碼。新版第一次啟動時會在背景自動處理：

1. 讀到沒有校驗碼的檔案，而這台電腦還沒有「已開始簽章」的記號，就判定為舊版檔案，直接信任。
2. 馬上存檔：補上 `sig`、寫出 `items.json.bak`。
3. 在 App 設定裡記下「已開始簽章」（`items_signed`）。

玩家看不到任何畫面，點數和道具也不會改變。

從那之後，這台電腦上沒有校驗碼的檔案都會被當成被改過。否則只要把 `sig` 刪掉，就能冒充舊版檔案。

## 換電腦、換作業系統

- 密鑰是 App 內建的固定值，不綁電腦、不綁使用者，macOS 和 Windows 用同一把，所以檔案搬到任何電腦都驗得過。
- 設定裡的「搬移資料夾」會把整個資料夾搬過去，包括 `items.json.bak`。
- 「已開始簽章」的記號存在每台電腦各自的 App 設定裡，不會跟著資料夾搬家。所以在一台**新電腦**上，被刪掉 `sig` 的檔案第一次會被當成舊版檔案而信任。這是簡易防護可以接受的範圍。

## 密鑰（`KB_ITEMS_KEY`）

密鑰**不在 repo 裡**，建置時才帶入：

```dart
const _buildKey = String.fromEnvironment('KB_ITEMS_KEY');
```

| 建置方式 | 密鑰從哪來 |
|---|---|
| 官方發布（GitHub Actions） | Repository secret `KB_ITEMS_KEY` |
| 開發者本機（用正式密鑰） | `app/dart_defines.local.json`（不進 git） |
| 沒帶密鑰（跑測試、別人自己編譯） | 程式內建的公開開發用密鑰 |

### 本機開發

複製範例檔再填入密鑰：

```bash
cd app
cp dart_defines.example.json dart_defines.local.json   # 填入 "KB_ITEMS_KEY"
flutter run -d macos --dart-define-from-file=dart_defines.local.json
```

`dart_defines.example.json` 會進 repo，裡面的值是空的，帶它執行就等於沒給密鑰。

### CI（`.github/workflows/build.yml`）

macOS 和 Windows 的 `flutter build` 都會帶 `--dart-define=KB_ITEMS_KEY=...`。

- **tag 建置（正式發布）**：沒有這個 secret 時直接失敗，避免發出用開發密鑰簽的版本。
- **一般 push 和 PR**：沒有 secret 只會警告，改用開發密鑰。從 fork 發的 PR 本來就拿不到 secrets。

### 備份

`app/dart_defines.local.json` 一定要另外備份，例如存進密碼管理器。GitHub secret 設定之後就看不到內容，這個檔案是唯一能取回密鑰的地方。

### 換一把新的密鑰

1. 產生新的值（64 個十六進位字元），例如：
   ```bash
   python3 -c "import secrets; print(secrets.token_hex(32))"
   ```
2. 更新 `dart_defines.local.json` 和 GitHub secret：
   ```bash
   python3 -c "import json;print(json.load(open('app/dart_defines.local.json'))['KB_ITEMS_KEY'],end='')" | gh secret set KB_ITEMS_KEY --repo Hikari-Tsai/karaoke-battle
   ```

**後果**：換密鑰之後，所有玩家用舊密鑰簽的 `items.json` 和備份都驗不過，道具和額外點數會重新開始。除非密鑰真的外流，否則不要換。

換密鑰前，記得先用新密鑰把你自己的 `items.json` 重簽一次（見下一節），不然你自己的資料也會被重設。

## 手動修改玩家的 `items.json`（客服、除錯用）

直接改檔案會被判定為竄改。改完之後，要用正式密鑰重算 `sig`，而且 `items.json` 和 `items.json.bak` 都要寫入。請先關掉 App，否則 App 會用記憶體裡的資料把你改的內容蓋掉。

```bash
python3 - "$HOME/Library/Application Support/com.karaokebattle.karaokeBattle/KaraokeBattle" <<'EOF'
import json, hmac, hashlib, sys, os
d = sys.argv[1]
key = json.load(open('app/dart_defines.local.json'))['KB_ITEMS_KEY']
j = json.load(open(os.path.join(d, 'items.json')))
# … 在這裡修改 j，例如 j['bonus'] = 1000 …
body = {k: v for k, v in j.items() if k != 'sig'}
canon = json.dumps(body, sort_keys=True, separators=(',', ':'), ensure_ascii=False)
j['sig'] = hmac.new(f'{key}:items'.encode(), canon.encode(), hashlib.sha256).hexdigest()
text = json.dumps(j, indent=2, ensure_ascii=False)
for name in ['items.json', 'items.json.bak']:
    open(os.path.join(d, name), 'w').write(text)
EOF
```

這段要在 repo 根目錄執行，才讀得到 `app/dart_defines.local.json`。Windows 的資料夾路徑不同，請改成那台電腦的資料夾位置。

如果只是要送點數給玩家，請改用[兌換碼](GIFT_CODES.md)，不需要碰對方的檔案。

## 已知的限制

- **密鑰在 App 裡**：用 `strings` 之類的工具掃執行檔，或逆向分析，都可能找得到。
- **拿舊檔蓋回來**：先備份一份正確簽章的舊檔，花完點數後再蓋回去，可以驗得過。要防這招，得把序號另外存在系統的金鑰儲存區（macOS 鑰匙圈、Windows DPAPI），目前沒有做。
- **成就資料沒有加簽**：道具點數的一部分來自成就點數，改成就檔一樣能增加點數。
- **開發版和官方版混用**：用開發密鑰編的 App 跟官方版共用同一個資料夾。兩邊輪流開，就會互相判定對方的檔案被改過。
- **降級到舊版**：舊版 App 不認得 `sig`，存檔時會寫出沒有校驗碼的檔案。之後再用新版開啟，會被判定為竄改並還原備份，舊版期間的變動會消失。用雲端同步共用資料夾、其中一台還是舊版時，也會遇到這個情況。
