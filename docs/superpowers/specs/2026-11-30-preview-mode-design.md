# 視窗預覽模式（只在合併按鈕上彈）設計

日期：2026-11-30

## 為什麼

一個視窗一個按鈕（Vista 式）時，懸停單視窗按鈕會彈出那一扇的縮圖。但點下去本來就是切到那扇，預覽等於重複一次，只會打擾。真正需要預覽的是「一格底下有好幾扇、要挑」的時候。原本只有一顆「視窗預覽」開關，沒辦法只留下有用的那部分。

## 目標

- 「視窗預覽」開關換成三選一：**關閉／只在合併按鈕上／所有按鈕**
- 「只在合併按鈕上」時，單視窗按鈕懸停不彈；但播放器與預設瀏覽器例外，照彈
- 升級的人行為不變

## 非目標

- 不改預覽面板本身的外觀、卡片、播放條
- 不做依 App 個別設定預覽（右鍵「視窗按鈕」的例外清單管的是合不合併，不是預覽）
- 不調防抖時間

## 反目標

- 升級後原本開著預覽的人發現單視窗按鈕突然不彈了（必須搬設定）
- 合併按鈕點了不出挑視窗的面板（那是唯一的挑窗入口，任何模式都要彈）

## 做法比較

| 做法 | 取捨 | 結論 |
|---|---|---|
| A. 開關換成三選一 | 一個選單講清楚，日後加情境有地方放；要寫設定搬遷 | **採用** |
| B. 保留開關，下面加子開關「單一視窗按鈕也顯示預覽」 | 改動最小，但子開關只在總開關開著時才有意義，邏輯繞 | 不採用 |
| C. 不加設定，直接讓單視窗按鈕不彈 | 最省事，但所有人被改掉，跟「更多自訂」的方向相反 | 不採用 |

## 行為

`Preferences.previewMode`（UserDefaults key `previewMode`），`enum PreviewMode: String { off, mergedOnly, all }`：

| 值 | 設定裡的文字 | 懸停單視窗按鈕 | 懸停合併按鈕／App 按鈕 | 點合併按鈕 |
|---|---|---|---|---|
| `off` | 關閉 | 不彈 | 不彈 | 彈（不變） |
| `mergedOnly` | 只在合併按鈕上 | 不彈，**例外見下** | 照現有規則彈 | 彈 |
| `all` | 所有按鈕 | 彈（= 現在開著的行為） | 照現有規則彈 | 彈 |

- 「合併按鈕／App 按鈕」= `entry.window == nil` 的執行中按鈕：`擠滿時才合併` 擠成一格的、`依 App 合併` 的 App 按鈕。它們彈不彈仍由 `PreviewController.show` 現有規則決定（≥ 2 扇、有最小化的、播放器），這次不動
- `mergedOnly` 的例外（單視窗按鈕照彈）：
  - **播放器**：Spotify、Apple Music、Kaset（`PreviewMedia(bundleID:) != nil`）—— 彈出來是為了播放條
  - **預設瀏覽器**：`NSWorkspace.shared.urlForApplication(toOpen: https://…)` 的 bundle id 等於按鈕的 App —— 預覽卡片會列出這扇視窗的分頁，可以直接跳分頁。每次判斷現查，使用者改預設瀏覽器立刻生效
- 「只顯示已開啟的視窗」在 `off` 時停用（灰掉）

## 設定搬遷

讀取時 `previewMode` 沒寫過才搬：

- 舊 key `previewEnabled` 寫過：`true` → `all`、`false` → `off`
- 兩個都沒寫過 → `mergedOnly`（新預設）

*我的決定*：舊版從沒動過開關的人，原本預覽是關的（`previewEnabled` 預設 `false`），搬遷後會變成 `mergedOnly`，等於多了「懸停合併按鈕會彈」。這種人點合併按鈕本來就會彈同一個面板，差別只在懸停也彈，所以接受這個變化，換取新安裝的人一打開就有合理的預設。

## 實作落點

- `Preferences.swift`：加 `PreviewMode` 與 `previewMode`、搬遷；`previewEnabled` 移除（其他讀它的地方改讀 `previewMode != .off`）
- 純邏輯放不 import AppKit 的地方（例如 `PreviewPolicy.shouldShowOnHover(mode:isWindowButton:isMediaApp:isDefaultBrowser:)`），在 `scripts/tests/` 補測試
- `TabBarController.schedulePreview`：guard 改用上面的判斷；預設瀏覽器、播放器的判斷在這裡算好傳入
- `SettingsWindow.swift`「視窗預覽」區：開關換成 Picker + 一行說明
- README 更新設定說明；INTERNALS 第 6 節補「預覽模式」一段
