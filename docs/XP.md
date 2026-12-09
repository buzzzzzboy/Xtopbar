# XP 版（`xp` 分支）

Windows XP Luna 藍外觀的 Xtopbar。設計見 `docs/superpowers/specs/2026-12-09-xp-skin-design.md`。
這個分支刻意不採用「只用 Liquid Glass」與「跟隨深淺色」，原因寫在設計文件。

## 怎麼建

```bash
./build.sh                 # 產出 Xtopbar XP.app（執行檔名仍是 Xtopbar）
./scripts/test-widgets.sh  # 純邏輯測試
```

只支援 Apple Silicon、macOS 26 以上，目標架構 `arm64`。

## 怎麼和主版並存

- XP 版的 bundle id 是 `com.buzzzzzboy.xtopbar.xp`，偏好域與主版（`com.buzzzzzboy.xtopbar`）分開，
  所以 XP 版的設定不會動到主版的。
- 第一次啟動時，XP 版會把主版偏好域的設定複製過來（只複製一次，旗標 `xpSeededFromMain`；
  已有的 key 不覆蓋；更新狀態、停靠邊、純圖示、玻璃樣式、系統 Dock 還原用的原值等不複製）。
  純邏輯在 `Sources/XPDefaults.swift`。
- 兩版功能相同（都會接管系統 Dock、佔用螢幕邊緣喚出區），**不要同時執行**。
  測 XP 版前先結束主版，測完再重開。
- 因為 bundle id 不同，系統會要求重新授權「螢幕錄製」「輔助使用」。
- XP 版關掉線上更新（更新來源是主版的 Release），選單與設定裡沒有「檢查更新」。

## `git merge main` 時的接點

會改到既有檔案、合併主版時可能衝突的地方：

- 各控制器建 `FirstMouseHostingView(rootView:)` 的那一行換成 XP 畫面：`TabBarController.swift:216`、`StartMenuController.swift:165`、`PreviewController.swift:670`、`WindowSwitcher.swift:513`、`TaskbarMenu.swift:245/246/362`、`FolderWidgetPopup.swift:36/40`、`WebSearchPanel.swift:109`、`EmojiPicker.swift:283`
- `BackgroundFolder`（「背景執行」小方塊）：XP 版不建它的獨立面板，改由通知區 « 鈕提供同樣功能
- **`AppCatalog`**：
  - 分組：XP 版的「固定項」只給快速啟動用；執行中的固定 App 另外以視窗按鈕出現在按鈕區、和其他執行中 App 照開啟時間混排（`expandWindows` 之前就要分好）
  - 拖曳：按鈕區拖動寫 `runningOrder`（要允許固定 App 的 bundle 進 `runningOrder`）；快速啟動區拖動寫 `dockPins`
  - 排版：`layoutMetrics()` 換 XP 的數值，合併策略改用 XP 演算法
- **`TaskbarLayout`**：新增 XP 的「先等寬縮窄、縮到最小才合併」演算法（純邏輯）；主版演算法不動
- `DockGeometry.barFrame`：XP 時寬度 = 螢幕可用寬、貼底（inset 0）
- `Preferences`：`dockEdge` 固定 `.bottom`、`iconOnly` 固定 `false`；`init` 開頭呼叫 `seedFromMainEdition`
- `Info.plist`、`build.sh`：bundle id / 名稱 / 產物名
- `Updater`：`startAutomaticChecks` 與 `checkInteractively` 開頭直接 return；`StatusItemController`、`SettingsWindow` 藏掉「檢查更新」
- `SettingsWindow`：藏掉 XP 版用不到的項目（背景材質、停靠位置、喚出區寬度）

原本的畫面檔照樣編譯、不刪，合併主版時才不會跟著衝突。
