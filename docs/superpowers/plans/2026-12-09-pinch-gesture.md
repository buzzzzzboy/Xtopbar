# 把 Lunchnpai 的四／五指捏合手勢移植到 Xtopbar

## Context

Lunchnpai（`~/lunchnpai`）用私有的 `MultitouchSupport.framework` 讀取觸控板的原始觸點，自己辨識四／五指捏合：捏合打開面板，張開手指就關閉。它已經處理過幾個實際踩到的坑：四指左右／上下滑動（切桌面、指揮中心）不能被誤判成捏合、手指是一根一根抬起的、有些觸控板抬手時不送最後一個空白幀、睡眠喚醒後要重新列舉裝置。使用者之後不會再開 Lunchnpai，想把這個手勢搬進 Xtopbar。

已確認的需求：
- **動作做成設定**：開始選單（預設）／開始選單搜尋頁／表情符號選擇器／Google 搜尋。捏合 = 打開，張開手指 = 關閉剛才那個動作打開的面板
- **到門檻才觸發**：沿用 Lunchnpai 的辨識與防誤觸，但不做「跟著手指淡入」，捏到門檻或快速一撥就播放原本的開場動畫
- **手指數**：預設四指以上，設定可改成「只認五指」
- 不需要和 Lunchnpai 共存（不偵測它）

## 做法

### 1. 純邏輯：`Sources/PinchRecognizer.swift`（新檔，只 import Foundation）
- 從 `~/lunchnpai/Sources/LunchnpaiCore/Triggers/PinchRecognizer.swift` 整份搬過來：`TouchPoint`、`PinchDirection`、`PinchPhase`、`PinchRecognizer`（去掉 `public`，註解改成繁中、保留「為什麼」）
- 把 `MultitouchBridge.shouldDeliver(count:previous:threshold:)` 這條幀過濾規則也搬進這個檔（例如 `enum MultitouchDelivery { static func shouldDeliver… }`），這樣能進離線測試
- 照樣保留 `track` 的完整相位（`.changed` 雖然不用來畫面跟手，但辨識邏輯依賴它）；呼叫端只看 `.ended(_, committed: true)`

### 2. 回歸測試：`scripts/tests/widgets/main.swift` + `scripts/test-widgets.sh`
- `test-widgets.sh` 的編譯清單加上 `Sources/PinchRecognizer.swift`
- 把 Lunchnpai 的 `Tests/LunchnpaiCoreTests/PinchRecognizerTests.swift`、`PinchLiftTests.swift` 改寫成本專案的 `do { … check(…, "name") }` 風格：捏合／張開達門檻、快速一撥、四指滑動不算捏合、一根根抬手只出一個 ended、提交後再捏仍可用、冷卻、幀過濾會送出最後的空白幀
- 先寫測試再搬實作（DEV_PRINCIPLES §8）

### 3. 私有框架橋接：`Sources/MultitouchSupport.h` + `Sources/MultitouchBridge.swift`
- 標頭：照搬 `~/lunchnpai/Sources/CMultitouch/include/CMultitouch.h`（`MTTouch` 的記憶體佈局 + callback 與函式指標型別）。用 C 標頭而不是 Swift struct，是為了讓佈局由 C 規則保證
- `build.sh` 的 swiftc 加 `-import-objc-header Sources/MultitouchSupport.h`（仍是一條命令建好，不引入 SPM）
- `MultitouchBridge.swift`：照搬 Lunchnpai 版（dlopen + dlsym、`start/stop/restart`、callback 在背景執行緒先用 `MultitouchDelivery.shouldDeliver` 丟掉一、二指的日常操作，只有四指以上才叫醒主執行緒）。`Log.info` 換成 `TTLog`；Lunchnpai 的 `Preferences.multitouchDebug` 每幀日誌改成跟 Xtopbar 的除錯開關走（`XTOPBAR_DEBUG` / `/tmp/xtopbar.debug`），且只記節流後的摘要
- 框架載入失敗（dlopen/dlsym 找不到）就回傳 nil、記一行日誌，功能靜默停用，不影響其他功能

### 4. 手勢接線：`Sources/PinchGesture.swift`（新檔，AppKit）
單例 `PinchGesture.shared`，責任：
- 持有 bridge + recognizer，`apply(enabled:minFingers:)` 時設定 `recognizer.minFingers`、`MultitouchDelivery.threshold`，並 start / stop 裝置（關閉時完全不收幀，符合「沒用的人不被拖累」）
- 收到 `.ended(.pinchIn, committed: true)` → 執行設定的動作的「打開」；`.ended(.pinchOut, committed: true)` → 若該面板開著就關閉。已開著時再捏合不做事（不是 toggle）
- **系統捏合手勢還開著時讓位**：讀 `com.apple.AppleMultitouchTrackpad` / `com.apple.driver.AppleBluetoothMultitouch.trackpad` 的 `TrackpadFiveFingerPinchGesture`（Lunchnpai `SystemIntegration.systemPinchGestureEnabled` 的寫法），只在提交那一刻讀，非 0 就不動作，避免系統「應用程式」視窗和開始選單同時跳出
- **看門狗**：送進一個有手指的幀後 150ms 內沒有下一幀，就補一個空白幀，讓辨識器的「一次手勢觸發一次」鎖能解開（有些觸控板抬手不送空幀）
- **切桌面保險**：監聽 `NSWorkspace.activeSpaceDidChangeNotification`，捏合打開後 1 秒內桌面切換了，代表其實是四指滑動 → 關掉剛開的面板
- 監聽 `NSWorkspace.didWakeNotification` → `bridge.restart()`
- 指揮中心開著時不動作（沿用 `fleet` 裡 `missionControl.isActive` 的判斷）

動作對應（重用既有入口，不新寫開關邏輯）：
| 設定值 | 打開 | 關閉 / 判斷是否開著 |
|---|---|---|
| 開始選單 | `TabBarFleet.toggleStartMenu()`（開在滑鼠所在螢幕） | 新增 `fleet.isStartMenuOpen` / `fleet.closeStartMenus()`（各 controller 的 `startMenu.isVisible` / `closeStartMenu()`） |
| 開始選單搜尋頁 | `fleet.toggleStartMenu(search: true)` | 同上 |
| 表情符號 | `EmojiPickerController.shared.show()` | `isVisible` / `close()` |
| Google 搜尋 | `fleet.toggleWebSearch()` | `WebSearchController` 的 `isVisible` 目前是 private，改成 `private(set)`；`close()` |

（「打開」時先確認沒開著，才呼叫 toggle 系列。）

接線位置：`Sources/AppDelegate.swift` 裡 `DoubleTapModifier` 那段旁邊，訂閱 `Preferences.shared.$pinchEnabled` / `$pinchMinFingers` 即時套用（不需重啟）。

### 5. 偏好：`Sources/Preferences.swift`
- `pinchEnabled: Bool`（預設 `true`）
- `pinchMinFingers: Int`（4 或 5，預設 4）
- `pinchAction: PinchAction`（enum：`startMenu` / `startSearch` / `emoji` / `webSearch`，預設 `startMenu`，存 rawValue；讀不到或未知值回預設）
- 門檻 0.3、冷卻 0.5 秒寫成 `PinchRecognizer` 的預設值，不開放設定

### 6. 設定頁：`Sources/SettingsWindow.swift`
在「開始選單」區塊後面新增「觸控式軌跡板」區塊：
- Toggle「捏合手勢」
- Picker「手指數」：四指以上／只認五指（segmented）
- Picker「捏合打開」：四個動作
- 說明文字：捏合打開、張開手指收起；四指滑動切桌面不會誤觸
- 系統的捏合手勢還開著時，顯示黃色警告＋「打開觸控式軌跡板設定」按鈕（`x-apple.systempreferences:com.apple.Trackpad-Settings.extension`）；在設定視窗出現與 App 重新啟用時重讀狀態
- 載入私有框架失敗時，改顯示「這台 Mac 無法使用」並停用開關

### 7. 除錯自檢
- 啟動引數 `--test-pinch`：印出框架是否載入成功、裝置數、系統捏合手勢狀態、目前偏好，寫進 `TTLog`
- 除錯模式下記錄每次手勢的相位結果與 `recognizer.diagnostics`（節流）

### 8. 文件
- `docs/superpowers/specs/2026-12-09-pinch-gesture-design.md`（短設計：目標、非目標＝不做跟手動畫／不偵測 Lunchnpai、限制＝私有框架可能隨大版本失效）；本計畫複製到 `docs/superpowers/plans/2026-12-09-pinch-gesture.md`
- README：操作說明加「四／五指捏合打開開始選單（可改），張開收起；需先關閉系統『顯示應用程式』手勢」，以及已知限制
- INTERNALS：目錄結構加三個新檔與標頭；新增「捏合手勢」小節（私有框架 + dlopen、幀過濾與最後空白幀、滑動 vs 捏合的判斷、看門狗、切桌面保險、`-import-objc-header`）

## 關鍵檔案
- 新增：`Sources/PinchRecognizer.swift`、`Sources/MultitouchBridge.swift`、`Sources/MultitouchSupport.h`、`Sources/PinchGesture.swift`
- 修改：`build.sh`、`scripts/test-widgets.sh`、`scripts/tests/widgets/main.swift`、`Sources/Preferences.swift`、`Sources/AppDelegate.swift`、`Sources/ScreenBars.swift`（fleet 的開著／全關）、`Sources/WebSearchPanel.swift`（`isVisible` 改 `private(set)`）、`Sources/SettingsWindow.swift`、`README.md`、`docs/INTERNALS.md`
- 來源參考：`~/lunchnpai/Sources/LunchnpaiCore/Triggers/{PinchRecognizer,MultitouchBridge}.swift`、`~/lunchnpai/Sources/Lunchnpai/AppDelegate.swift:136-230`、`~/lunchnpai/Sources/LunchnpaiCore/Settings/SystemIntegration.swift`

## 分支與提交
在新分支 `feat/pinch-gesture` 上做，小步提交（`test:`／`feat:`／`docs:` 前綴 + 中文說明）。不發版，發版等使用者另外要求。

## 驗證
1. `./scripts/test-widgets.sh`：新增的捏合測試全部 PASS，原有測試不壞
2. `./build.sh`：arm64、固定簽名驗證通過
3. 開 App + `--test-pinch`：日誌顯示框架載入成功、裝置數 ≥ 1
4. 實機：照記憶裡的驗收方式（日誌 + `screencapture`，CGEvent 無法模擬觸控，所以手勢本身要在觸控板上實做）——
   - 系統捏合手勢開著：捏合不動作，設定頁顯示警告
   - 關閉系統手勢後：四指／五指捏合 → 開始選單彈出（截圖）；張開 → 收起
   - 四指左右滑動切桌面、四指上滑開指揮中心：開始選單不會被打開
   - 改「只認五指」後四指捏合不觸發；改動作為表情符號／Google 搜尋各試一次
   - 關閉開關後日誌確認裝置已 stop
   - 觸控板的實際手勢需要人在觸控板上做，這部分我會給出要做的動作並看日誌與截圖確認結果，不是只丟清單
