# 視窗預覽例外清單（單一視窗也顯示預覽）設計

日期：2026-11-30

## 為什麼

v2.17.0 的「只在合併按鈕上」把例外寫死了：播放器（Spotify、Apple Music、Kaset）和預設瀏覽器的單視窗按鈕照彈。這份名單是提出需求的人自己的偏好，換一個人就不一樣。依開發原則「偏好做成設定，不做成特例」（本次同時寫進 `docs/DEV_PRINCIPLES.md` §2），改成使用者自己增刪的清單。

## 目標

- 「只在合併按鈕上」模式下，**清單裡的 App** 單一視窗的按鈕也彈預覽；不在清單裡的不彈
- 在條上右鍵 App 就能加入／移出；設定頁看得到整張清單、能移除
- 從 v2.17.0 升級的人行為不變

## 非目標

- 不做「永不彈」：使用者確認只需要「這個 App 單一視窗也彈」一種例外
- 不做會自己變的項目（例如「預設瀏覽器」）：那本身又是一個特例；要的話把那個瀏覽器加進清單
- 不改「所有按鈕」「關閉」兩種模式，也不改合併按鈕／App 按鈕的規則

## 反目標

- 程式裡還留著任何依 bundle id 決定「彈不彈」的名單
- 從 v2.17.0 升級後，原本會彈的 Spotify 單視窗按鈕不彈了

## 做法比較

| 做法 | 取捨 | 結論 |
|---|---|---|
| A. 一張「單一視窗也顯示預覽」清單 + 右鍵勾選 + 設定頁可移除 | 正好是需要的一種例外；照「合併例外」「顯示視窗名稱」現成做法，介面一致 | **採用** |
| B. 每個 App 三選一（跟隨全域／一律彈／永不彈），同「視窗按鈕」 | 更通用，但「永不彈」沒人要，多一層子選單 | 不採用（YAGNI） |
| C. 保留寫死的名單，只加開關 | 偏好仍寫死，違反新原則 | 不採用 |

## 行為

- `Preferences.previewSingleWindowApps: [String: String]`（bundle id → App 名稱；存名稱是為了 App 沒在執行時設定頁也認得出），UserDefaults key `previewSingleWindowApps`
- `PreviewPolicy.showsOnHover(mode:isWindowButton:isListed:)`：`mergedOnly` 時 `!isWindowButton || isListed`；`off` / `all` 不變。原本的 `isMediaApp` / `isDefaultBrowser` 參數拿掉，`BrowserProfiles.defaultBrowserID()` 只剩升級預填用
- 播放條怎麼畫（`PreviewMedia`）是能力，不動；預覽一旦彈出，播放器照樣有播放條
- **右鍵選單**：在「顯示視窗名稱」下面加一項可勾選的「單一視窗也顯示預覽」，勾了就加入、再點就移出。只對執行中的 App 顯示（沒在執行的固定項沒有視窗）
- **設定頁**「視窗預覽」區，說明文字下面列出清單（App 名稱 + 移除按鈕），清單空的時候整塊不顯示；下面一行說明「在條上右鍵 App →「單一視窗也顯示預覽」加入；只在「只在合併按鈕上」時有作用」
- 說明文字（`PreviewMode.mergedOnly.subtitle`）改成：`一格裡有好幾扇視窗時才彈；單一視窗的按鈕不彈，加進下面例外清單的 App 除外。`

## 升級預填

`Preferences.init` 讀 `previewMode` **之前**判斷：`previewMode` 已經寫過（= 跑過 v2.17.0）且 `previewSingleWindowApps` 沒寫過 → 預填：

- `com.spotify.client`、`com.apple.Music`、`com.sertacozercan.Kaset`、`com.sertacozercan.KasetPlus`
- 當下的預設瀏覽器 bundle id（`BrowserProfiles.defaultBrowserID()`，查不到就略過）

名稱用 `AppNames` 依 bundle id 查，查不到（沒安裝）就不收那一項。其他情況（新安裝、從 v2.16 以前直接升上來）清單為空。判斷寫成純函式放 `PreviewPolicy`，可測。

## 實作落點

- `PreviewPolicy.swift`：改 `showsOnHover`、加 `upgradeSeedIDs(hasModeKey:hasListKey:defaultBrowserID:) -> [String]?`
- `Preferences.swift`：新屬性 + 預填
- `TabBarController.schedulePreview`：改傳 `isListed`
- `AppCatalog.swift`：`previewsSingleWindow(for:)` / `setPreviewsSingleWindow(_:for:)`（同 `showsWindowTitle` 那組）
- `TaskbarAppMenu.swift`：右鍵項目
- `SettingsWindow.swift`：清單列（同 `GroupingOverridesRow` 的樣子）
- README、INTERNALS、DEV_PRINCIPLES 更新
