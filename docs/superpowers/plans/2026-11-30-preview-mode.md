# 視窗預覽模式 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 「視窗預覽」開關換成三選一（關閉／只在合併按鈕上／所有按鈕），「只在合併按鈕上」時單視窗按鈕懸停不彈，播放器與預設瀏覽器例外。

**Architecture:** 新增不碰 AppKit 的 `PreviewPolicy.swift`（模式列舉 + 懸停判斷 + 設定搬遷），放進 `scripts/test-widgets.sh` 獨立測試。`Preferences.previewEnabled` 換成 `previewMode`，所有讀開關的地方改讀模式；`TabBarController.schedulePreview` 用 `PreviewPolicy` 決定彈不彈。

**Tech Stack:** Swift（`swiftc` 直編，`build.sh`）、SwiftUI 設定頁、AppKit 選單。

**Spec:** `docs/superpowers/specs/2026-11-30-preview-mode-design.md`

## Global Constraints

- 目標 `arm64-apple-macosx26.0`，不加 `#available` 分支
- UserDefaults 只經過 `Preferences`；新 key 是 `previewMode`，值是 `PreviewMode.rawValue`
- 介面文字（繁體中文，照抄）：`關閉`、`只在合併按鈕上`、`所有按鈕`
- 註解沿用檔案既有語言（`Sources/` 多為簡體中文註解）
- 點合併按鈕彈預覽（`catalog.onMergedClick`）任何模式都不動
- commit 前綴 `feat:` / `docs:`，結尾加 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`

## Review Focus

1. 舊版開著預覽的使用者升級 → 一定要是 `all`，單視窗按鈕照舊彈（Task 1 `migrateLegacyOn`）
2. `previewMode` 已寫過時，舊 key `previewEnabled` 不得覆蓋它（Task 1 `storedModeWins`）
3. 存了不認得的 `previewMode` 字串（降版再升版）→ 當作沒寫過走搬遷，不崩（Task 1 `unknownStoredModeFallsBack`）
4. 從 `off` 切到其他模式時預熱要恢復；切到 `off` 時開著的預覽要收起（Task 2 Step 6 手動驗證）
5. 預設瀏覽器改成別的之後，新的預設瀏覽器單視窗按鈕彈、舊的不彈，不用重啟（Task 2 Step 6 手動驗證）

---

### Task 1: `PreviewPolicy` 純邏輯

**Files:**
- Create: `Sources/PreviewPolicy.swift`（只 `import Foundation`）
- Modify: `scripts/test-widgets.sh`（編譯清單加 `Sources/PreviewPolicy.swift`）
- Test: `scripts/tests/widgets/main.swift`（接在最後的 `if failures > 0` 之前）

**Interfaces:**
- Produces:
  - `enum PreviewMode: String, CaseIterable, Identifiable { case off, mergedOnly, all }`，`var id: String`、`var title: String`（`關閉` / `只在合併按鈕上` / `所有按鈕`）、`var subtitle: String`
  - `enum PreviewPolicy`
    - `static func showsOnHover(mode: PreviewMode, isWindowButton: Bool, isMediaApp: Bool, isDefaultBrowser: Bool) -> Bool`
    - `static func resolvedMode(stored: String?, legacyEnabled: Bool?) -> PreviewMode`

subtitle 照抄：
- off：`懸停不彈預覽；點合併按鈕仍會跳出視窗清單。`
- mergedOnly：`一格裡有好幾扇視窗時才彈。單一視窗的按鈕不彈，但播放器（Spotify、Apple Music、Kaset）和預設瀏覽器照彈。`
- all：`每個按鈕懸停都彈，單一視窗的按鈕也彈這一扇的縮圖。`

- [ ] **Step 1: 寫失敗的測試**

```swift
do {
    func hover(_ m: PreviewMode, win: Bool, media: Bool = false, browser: Bool = false) -> Bool {
        PreviewPolicy.showsOnHover(mode: m, isWindowButton: win, isMediaApp: media, isDefaultBrowser: browser)
    }
    check(!hover(.off, win: false) && !hover(.off, win: true, media: true, browser: true), "previewOffNeverHovers")
    check(hover(.all, win: true) && hover(.all, win: false), "previewAllHoversEverything")
    check(hover(.mergedOnly, win: false), "mergedOnlyHoversMergedButton")
    check(!hover(.mergedOnly, win: true), "mergedOnlySkipsWindowButton")
    check(hover(.mergedOnly, win: true, media: true), "mergedOnlyKeepsMediaWindowButton")
    check(hover(.mergedOnly, win: true, browser: true), "mergedOnlyKeepsDefaultBrowserWindowButton")

    check(PreviewPolicy.resolvedMode(stored: nil, legacyEnabled: true) == .all, "migrateLegacyOn")
    check(PreviewPolicy.resolvedMode(stored: nil, legacyEnabled: false) == .off, "migrateLegacyOff")
    check(PreviewPolicy.resolvedMode(stored: nil, legacyEnabled: nil) == .mergedOnly, "freshInstallMergedOnly")
    check(PreviewPolicy.resolvedMode(stored: "off", legacyEnabled: true) == .off, "storedModeWins")
    check(PreviewPolicy.resolvedMode(stored: "bogus", legacyEnabled: true) == .all, "unknownStoredModeFallsBack")
}
```

- [ ] **Step 2: 跑測試確認失敗**

Run: `./scripts/test-widgets.sh`
Expected: 編譯失敗，`cannot find 'PreviewPolicy' in scope`

- [ ] **Step 3: 實作 `Sources/PreviewPolicy.swift`，並把它加進 `scripts/test-widgets.sh` 的 swiftc 檔案清單**

`resolvedMode`：`stored` 能轉成 `PreviewMode` 就用它；否則 `legacyEnabled` 有值就 `true → .all`、`false → .off`；都沒有就 `.mergedOnly`。檔頭註解寫明「為什麼單視窗按鈕預設不彈、為什麼播放器和預設瀏覽器例外」（播放條；分頁清單可以直接跳分頁）。

- [ ] **Step 4: 跑測試確認通過**

Run: `./scripts/test-widgets.sh`
Expected: 最後一行 `ALL PASS`，上面 11 個新測試名稱都是 `PASS`

- [ ] **Step 5: Commit**

```bash
git add Sources/PreviewPolicy.swift scripts/test-widgets.sh scripts/tests/widgets/main.swift
git commit -m "feat: 視窗預覽模式的判斷邏輯與設定搬遷"
```

---

### Task 2: 偏好換成 `previewMode`，接上懸停、選單與設定頁

**Files:**
- Modify: `Sources/Preferences.swift`（`Key` 約 185 行、屬性約 240 行、`init` 約 572 行）
- Modify: `Sources/TabBarController.swift`（訂閱約 447 行、`warmup` 約 858 行、`tick` 約 1216 行、`schedulePreview` 約 1238 行）
- Modify: `Sources/BrowserProfiles.swift`（加預設瀏覽器查詢）
- Modify: `Sources/StatusItemController.swift`（約 97–100 行、173–175 行）
- Modify: `Sources/TabBarView.swift`（約 743 行）
- Modify: `Sources/SettingsWindow.swift`（約 440 行）

**Interfaces:**
- Consumes: Task 1 的 `PreviewMode`、`PreviewPolicy.showsOnHover`、`PreviewPolicy.resolvedMode`
- Produces:
  - `Preferences.previewMode: PreviewMode`（`@Published`，didSet 寫 `Key.previewMode`）；`previewEnabled` 屬性刪除，`Key.previewEnabled` 保留只供搬遷讀取
  - `BrowserProfiles.defaultBrowserID() -> String?`

- [ ] **Step 1: `Preferences`**

加 `Key.previewMode = "previewMode"`。`init` 裡把讀 `previewEnabled` 那一行換成：

```swift
let legacy = d.object(forKey: Key.previewEnabled) != nil ? d.bool(forKey: Key.previewEnabled) : nil
previewMode = PreviewPolicy.resolvedMode(stored: d.string(forKey: Key.previewMode), legacyEnabled: legacy)
```

屬性初值 `.mergedOnly`。搬遷後的值會因 didSet 寫進 `previewMode`，之後不再看舊 key（舊 key 不刪，降版還能用）。

- [ ] **Step 2: `BrowserProfiles.defaultBrowserID()`**

`NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)` → `Bundle(url:)?.bundleIdentifier`。每次呼叫現查，不快取（使用者改預設瀏覽器要立刻生效；懸停才查，頻率很低）。

- [ ] **Step 3: `TabBarController`**

- `schedulePreview` 的 guard：`prefs.previewEnabled` 換成
  `PreviewPolicy.showsOnHover(mode: prefs.previewMode, isWindowButton: entry.window != nil, isMediaApp: PreviewMedia(bundleID: entry.appID) != nil, isDefaultBrowser: entry.appID == BrowserProfiles.defaultBrowserID())`，其餘條件不變
- `warmup` 與 `tick` 裡的 `prefs.previewEnabled` 換成 `prefs.previewMode != .off`
- 約 447 行的訂閱改訂 `prefs.$previewMode`，**任何變動**都 `hidePreview()`（開著的預覽可能已不該彈）；變成非 `.off` 時順手 `warmup()`

- [ ] **Step 4: 三個入口的介面**

- `SettingsWindow` 視窗預覽區：`Toggle("視窗預覽")` 換成 `Picker("視窗預覽", selection: $prefs.previewMode)`，`.pickerStyle(.radioGroup)`，下面一行 `Text(prefs.previewMode.subtitle)`（字型、顏色同「工作列按鈕」那段）；「只顯示已開啟的視窗」加 `.disabled(prefs.previewMode == .off)`
- `TabBarView` 右鍵選單：`Toggle` 換成 `Picker("視窗預覽", selection: $prefs.previewMode)`，寫法同旁邊的「工作列按鈕」Picker
- `StatusItemController`：「視窗預覽」改成子選單（仿同檔的 `delayItem` / `delayMenu`），三項，目前模式打勾；選了寫 `prefs.previewMode`，選 `.off` 時 `controller?.dismissPreview()`。刪掉 `togglePreview`

- [ ] **Step 5: 建置與測試**

Run: `./build.sh && ./scripts/test-widgets.sh`
Expected: build 成功且驗簽通過；測試 `ALL PASS`；`grep -rn previewEnabled Sources/` 只剩 `Preferences.swift` 的 `Key.previewEnabled` 和 `init` 搬遷那一行

- [ ] **Step 6: 開 App 實測（`open Xtopbar.app`，工作列按鈕設「擠滿時才合併」）**

逐項確認並記下結果：
1. 「只在合併按鈕上」：懸停一般 App 的單視窗按鈕不彈；擠到合併的按鈕懸停會彈
2. 同模式：Spotify／Apple Music（任一個有開就測）單視窗按鈕懸停彈播放條；預設瀏覽器單視窗按鈕懸停彈且看得到分頁清單
3. 系統設定改預設瀏覽器 → 不重啟，新的那個彈、舊的不彈
4. 「所有按鈕」：單視窗按鈕懸停彈（同改版前）
5. 「關閉」：懸停都不彈；點合併按鈕仍跳視窗清單；設定頁「只顯示已開啟的視窗」變灰
6. 預覽開著時從選單列切到「關閉」→ 預覽立刻收起；再切回非關閉，懸停合併按鈕縮圖馬上就有（預熱恢復）
7. 選單列、右鍵選單、設定頁三處切換互相同步

- [ ] **Step 7: Commit**

```bash
git add Sources/Preferences.swift Sources/TabBarController.swift Sources/BrowserProfiles.swift \
        Sources/StatusItemController.swift Sources/TabBarView.swift Sources/SettingsWindow.swift
git commit -m "feat: 視窗預覽改成三選一，可只在合併按鈕上彈"
```

---

### Task 3: 文件

**Files:**
- Modify: `README.md`（約 126 行「視窗預覽」列；50 行「每扇視窗一個按鈕」裡的「懸停只預覽這一扇」；145、150 行入口說明）
- Modify: `docs/INTERNALS.md`（第 6 節末、「預覽只為多視窗服務」那條附近；目錄結構加 `PreviewPolicy.swift`）

- [ ] **Step 1: README**

126 行改寫成三種模式各自的行為（預設「只在合併按鈕上」、播放器與預設瀏覽器例外、從舊版升級保留原本開／關）；50 行「懸停只預覽這一扇」補「（預覽設為所有按鈕時）」；145、150 行「預覽開關」改「預覽模式」。

- [ ] **Step 2: INTERNALS**

目錄結構加一行 `PreviewPolicy.swift  視窗預覽模式：懸停彈不彈的判斷 + 舊開關搬遷（純邏輯，可離線測）`。第 6 節加一段：模式在 `schedulePreview` 擋（不進 `PreviewController.show`），`show` 自己的 ≥2 扇／最小化／播放器規則照舊；預設瀏覽器每次現查不快取的原因；舊 key `previewEnabled` 不刪是為了降版。

- [ ] **Step 3: Commit**

```bash
git add README.md docs/INTERNALS.md
git commit -m "docs: 視窗預覽模式"
```
