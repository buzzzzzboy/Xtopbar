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
- 有開「隱藏系統 Dock」的話，**切換版本前先在原本那版把它關掉**，再結束、開另一版。
  不然另一版會把「已經被藏起來」當成系統 Dock 的原值存下，之後從那版還原就還原成藏起來。
- 因為 bundle id 不同，系統會要求重新授權「螢幕錄製」「輔助使用」。
- XP 版關掉線上更新（更新來源是主版的 Release），選單與設定裡沒有「檢查更新」；
  除錯引數 `--check-update`、`--update-install` 在 XP 版也不會動作。

## 發版方式

使用者定的，原話「同 repo 不標最新」。

- XP 版是長期獨立版本線，跟著主版加新功能；同一個 repo（buzzzzzboy/Xtopbar）發版。
- tag `xp-v<主版版本>`（以哪個主版為基礎），例：`xp-v2.19.0`；合進主版 v2.20.0 後發 `xp-v2.20.0`。附件 `Xtopbar-XP-xp-v<版本>.zip`。
- 主版沒動、只修 XP 版自己的問題：tag 後面加序號 `xp-v<主版版本>-2`、`-3`…，`CFBundleVersion` 加 1，`CFBundleShortVersionString` 不動（不然會跟主版之後的版本號撞在一起）。
- 發正式版、不標預先發行，但一定加 `--latest=false`：主版自動更新只看 `/releases/latest`，XP 版若成為最新，主版使用者會收到更新提示且因 bundle id 不同而安裝失敗。
- 發完確認 `curl -s https://api.github.com/repos/buzzzzzboy/Xtopbar/releases/latest` 的 `tag_name` 仍是主版 `vX.Y.Z`。
- 主版 `scripts/make-release.sh` 寫死打包 `Xtopbar.app`，不能用於 XP 版。XP 版手動：`XTOPBAR_RELEASE=1 ./build.sh`（正式憑證）→ `ditto -c -k --sequesterRsrc --keepParent "Xtopbar XP.app" Xtopbar-XP-xp-v<版本>.zip` → 解壓驗簽 → 打 tag → 推送 → `gh release create … --latest=false`。
- XP 版目前自動更新關著。以後要開，更新器要改成從 Release 清單挑最新的 `xp-` 開頭版本，不能讀 `/releases/latest`。

## `git merge main` 時的接點

會改到既有檔案、合併主版時可能衝突的地方：

- 各控制器建 `FirstMouseHostingView(rootView:)` 的那一行換成 XP 畫面：`TabBarController.swift:216`、`StartMenuController.swift:165`、`PreviewController.swift:670`、`WindowSwitcher.swift:513`、`TaskbarMenu.swift:245/246/362`、`FolderWidgetPopup.swift:36/40`、`WebSearchPanel.swift:109`、`EmojiPicker.swift:283`
- `BackgroundFolder`（「背景執行」小方塊）：XP 版不建它的獨立面板，改由通知區 « 鈕提供同樣功能
- **`AppCatalog`**：
  - 分組：XP 版的「固定項」只給快速啟動用；執行中的固定 App 另外以視窗按鈕出現在按鈕區、和其他執行中 App 照開啟時間混排（`expandWindows` 之前就要分好）
  - 拖曳：按鈕區拖動寫 `runningOrder`（要允許固定 App 的 bundle 進 `runningOrder`）；快速啟動區拖動寫 `dockPins`
  - 排版：`layoutMetrics()` 換 XP 的數值，合併策略改用 XP 演算法
- **`TaskbarLayout`**：新增 XP 的「先等寬縮窄、縮到最小才合併」演算法（純邏輯）；主版演算法不動
- `DockGeometry.barFrame`：XP 時寬度 = 螢幕可用寬、貼螢幕底邊（`XPBarPlacement`；系統 Dock 常駐時停在 Dock 上方），多一個 `screen` 參數
- `Preferences`：`dockEdge` 固定 `.bottom`、`iconOnly` 固定 `false`；`init` 開頭呼叫 `seedFromMainEdition`
- `Info.plist`、`build.sh`：bundle id / 名稱 / 產物名
- `Updater`：`startAutomaticChecks`、`checkInteractively`、`check(silent:)`、`checkAndInstallAutomatically` 開頭直接 return；`StatusItemController`、`SettingsWindow` 藏掉「檢查更新」
- `SettingsWindow`：藏掉 XP 版用不到的項目（背景材質、停靠位置、喚出區寬度、整段「其他」——待機不透明度、進出場動畫）
- **`TaskbarMenu.swift`**（右鍵選單控制器，改動面最大）：畫面換 `XPMenuView`；`show` / `setContent` / `openSub` 改成 XP 的「左上角貼指標往右下開、放不下往上 / 往左翻」定位，拿掉滑入；新增 `close(returnKey:)`、`returnKey`、`lastCloseReturnedKey`（開始選單裡右鍵的鍵盤交接）、`debugOpenFirstSubmenu`；`update` 保住左上角；`present` 開頭收提示框
- **`StartMenuController.swift`**：畫面換 `XPStartMenuView`；高度跟著內容長（`xpCap`、`xpSize`、`resize`、`XPStartMenuSizing`；上限 = 可用高 − 條高 − 4pt）；`slideDistance` 回 nil（開關不播動畫）；XP 右鍵選單與層疊選單（`contextMenu`、`flyouts`）
- `TabBarController`：條一律不透明（`XPValues.barAlpha`）、進出場不滑不淡（`XPValues.barAnimates`）；自檢的開始選單大小改用 `StartMenuController.xpSize`
- `FloatingPanel`：`sendEvent` 按下 / 右鍵先 `XPTooltipCenter.shared.dismissAll()`；`animationBehavior = .none`（條與浮窗出現 / 消失不帶系統淡入淡出）
- `EmojiPicker`：`EmojiPickerView` 加 `chromeless` 的 init（XP 外框自己畫）
- 各 XP 浮窗的 hosting view 設 `sizingOptions = []`（條、開始選單、層疊選單、預覽、⌥Tab、提示框）：視窗大小由控制器定，不讓 hosting view 回寫視窗最小 / 最大尺寸

原本的畫面檔照樣編譯、不刪，合併主版時才不會跟著衝突。

## 已知差異（和 XP 原版、或還沒校正的地方）

- 附錄標「≈ 待截圖校正」的數值（工作列、開始鈕含按下的深綠漸層與內陰影、開始選單各尺寸…）還沒拿 XP 實機截圖逐一對過。
- 通知區小工具的寬度沿用主版的估寬；Tahoma 比主版的系統字窄，小工具裡會多出一點留白。
- 開始選單打開時沒有 XP 預設的「捲動」效果（規格定為除右鍵 / 層疊選單淡入外不加動畫）。
- Dock 設成自動隱藏時，App 要求注意讓 Dock 彈出，會被誤判成進入指揮中心、條跟著讓開，看不到閃爍（主版同樣有，等 `main` 修好再合併進來）。
- 指標在條上時，條後面的 Chromium 視窗仍會跳出自己的網頁提示框，可能蓋住 XP 黃色提示。
