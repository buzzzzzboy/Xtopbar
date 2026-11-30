# 視窗預覽例外清單 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把寫死的「播放器＋預設瀏覽器」例外換成使用者自己增刪的「單一視窗也顯示預覽」清單，從 v2.17.0 升級的人預填原本那幾個。

**Architecture:** `PreviewPolicy`（純邏輯）的懸停判斷改吃 `isListed`，另加升級預填判斷；`Preferences` 存清單並在讀 `previewMode` 前預填；右鍵選單與設定頁照「顯示視窗名稱」「合併例外」的現成做法。

**Tech Stack:** Swift（`swiftc` 直編）、SwiftUI 設定頁、自繪右鍵選單 `TaskbarMenuItem`。

**Spec:** `docs/superpowers/specs/2026-11-30-preview-exceptions-design.md`

## Global Constraints

- 目標 `arm64-apple-macosx26.0`；UserDefaults 只經 `Preferences`；新 key `previewSingleWindowApps`（`[String: String]`，bundle id → 名稱）
- 介面文字照抄：右鍵項目 `單一視窗也顯示預覽`；`mergedOnly.subtitle` = `一格裡有好幾扇視窗時才彈；單一視窗的按鈕不彈，加進下面例外清單的 App 除外。`；設定頁清單標題 `單一視窗也顯示預覽（N）`，說明 `在條上右鍵 App →「單一視窗也顯示預覽」加入；只在「只在合併按鈕上」時有作用。`
- 程式裡不得再有依 bundle id 決定「彈不彈」的名單（預填清單只在升級那一刻用）
- 註解沿用檔案既有語言；commit 前綴 + `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`

## Review Focus

1. 從 v2.17.0 升級（有 `previewMode`、沒有清單 key）→ 預填；之後使用者把清單刪空，下次啟動**不得**再預填（`seedOnlyWhenListKeyAbsent`；清單刪空時 key 仍要存在，存空字典而不是刪 key）
2. 新安裝／從 v2.16 以前升級 → 清單空，單視窗按鈕一律不彈（`noSeedOnFreshInstall`）
3. 預設瀏覽器查不到、或預填的 App 沒安裝 → 不收那項、不崩
4. 清單在 `all` / `off` 模式下不起作用（`listIgnoredOutsideMergedOnly`）
5. 右鍵勾選後立刻生效、設定頁同步出現（實機驗收）

---

### Task 1: `PreviewPolicy` 改判斷 + 升級預填

**Files:**
- Modify: `Sources/PreviewPolicy.swift`
- Test: `scripts/tests/widgets/main.swift`（改既有預覽區塊）

**Interfaces:**
- Produces:
  - `PreviewPolicy.showsOnHover(mode: PreviewMode, isWindowButton: Bool, isListed: Bool) -> Bool`（取代舊四參數版）
  - `PreviewPolicy.upgradeSeedIDs(hasModeKey: Bool, hasListKey: Bool, defaultBrowserID: String?) -> [String]?`：`hasModeKey && !hasListKey` 時回 `["com.spotify.client", "com.apple.Music", "com.sertacozercan.Kaset", "com.sertacozercan.KasetPlus"]` + 預設瀏覽器（非 nil 且不重複時）；否則 nil
  - `PreviewMode.mergedOnly.subtitle` 改成 Global Constraints 的文字

- [ ] **Step 1: 改測試**：把舊的 `mergedOnlyKeepsMediaWindowButton`、`mergedOnlyKeepsDefaultBrowserWindowButton` 換掉，`hover` 輔助函式改成 `hover(_ m: PreviewMode, win: Bool, listed: Bool = false)`，新增：

```swift
check(hover(.mergedOnly, win: true, listed: true), "mergedOnlyKeepsListedWindowButton")
check(!hover(.off, win: true, listed: true) && hover(.all, win: true, listed: false), "listIgnoredOutsideMergedOnly")
let seed = PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: false, defaultBrowserID: "dev.serafim.fast")
check(seed == ["com.spotify.client", "com.apple.Music", "com.sertacozercan.Kaset", "com.sertacozercan.KasetPlus", "dev.serafim.fast"], "seedFromV217")
check(PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: false, defaultBrowserID: "com.apple.Music")?.filter { $0 == "com.apple.Music" }.count == 1, "seedNoDuplicate")
check(PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: false, defaultBrowserID: nil)?.count == 4, "seedWithoutDefaultBrowser")
check(PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: true, defaultBrowserID: "x") == nil, "seedOnlyWhenListKeyAbsent")
check(PreviewPolicy.upgradeSeedIDs(hasModeKey: false, hasListKey: false, defaultBrowserID: "x") == nil, "noSeedOnFreshInstall")
```

- [ ] **Step 2:** `./scripts/test-widgets.sh` → Expected: 編譯失敗（舊簽名的呼叫 / `upgradeSeedIDs` 不存在）
- [ ] **Step 3:** 實作上述介面；檔頭註解改寫：例外不再寫死，改由使用者清單決定（原則見 DEV_PRINCIPLES §2）
- [ ] **Step 4:** `./scripts/test-widgets.sh` → Expected: `ALL PASS`（此時主程式 `TabBarController` 尚未改，Task 2 一併修）
- [ ] **Step 5:** Commit `feat: 預覽例外改由清單決定的判斷與升級預填`

---

### Task 2: 偏好、懸停、右鍵、設定頁

**Files:**
- Modify: `Sources/Preferences.swift`、`Sources/TabBarController.swift`、`Sources/AppCatalog.swift`（約 919 行 `showsWindowTitle` 旁）、`Sources/TaskbarAppMenu.swift`（約 146 行「顯示視窗名稱」後）、`Sources/SettingsWindow.swift`（視窗預覽區 + 仿 `GroupingOverridesRow` 的新列）

**Interfaces:**
- Consumes: Task 1 全部
- Produces:
  - `Preferences.previewSingleWindowApps: [String: String]`（`@Published`，didSet 永遠 `d.set(map, …)`，空字典也存）
  - `AppCatalog.previewsSingleWindow(for appID: String) -> Bool`、`AppCatalog.setPreviewsSingleWindow(_ on: Bool, for entry: AppEntry)`（存 `entry.name`）

- [ ] **Step 1: Preferences**：key 常數；`init` 裡在讀 `previewMode` **之前**：

```swift
let hasListKey = d.object(forKey: Key.previewSingleWindowApps) != nil
if let ids = PreviewPolicy.upgradeSeedIDs(hasModeKey: d.object(forKey: Key.previewMode) != nil,
                                           hasListKey: hasListKey,
                                           defaultBrowserID: BrowserProfiles.defaultBrowserID()) {
    // 名称按 bundle id 查；没装的 App 不收
}
```
  名稱查法：`NSWorkspace.shared.urlForApplication(withBundleIdentifier:)` → `AppNames.localized(url:) ?? FileManager.default.displayName(atPath:)`。沒有預填時讀既有值（`d.dictionary(forKey:) as? [String: String]`）。
- [ ] **Step 2: TabBarController.schedulePreview**：`showsOnHover(mode:isWindowButton:isListed: prefs.previewSingleWindowApps[entry.appID] != nil)`，`isMediaApp` / `isDefaultBrowser` 的計算刪掉
- [ ] **Step 3: AppCatalog** 兩個方法；**TaskbarAppMenu**：`entry.isRunning` 時加 `TaskbarMenuItem(title: "單一視窗也顯示預覽", symbol: "rectangle.on.rectangle", checked: …) { catalog.setPreviewsSingleWindow(!listed, for: entry) }`
- [ ] **Step 4: SettingsWindow**：視窗預覽區 subtitle 下方放 `PreviewExceptionsRow(prefs:)`：清單非空才顯示，每列名稱 + `移除` 按鈕（`.controlSize(.small)`），按名稱排序，底下說明文字
- [ ] **Step 5:** `./build.sh && ./scripts/test-widgets.sh` → build 成功；`ALL PASS`；`grep -rn "isMediaApp\|isDefaultBrowser" Sources/` 無結果
- [ ] **Step 6: 實機驗收（照專案記憶 xtopbar-acceptance-testing 的做法，截圖）**：
  1. 模擬 v2.17 升級：備份偏好 → 刪 `previewSingleWindowApps`、寫 `previewMode=mergedOnly` → 開開發版 → `defaults read … previewSingleWindowApps` 含 Spotify、Apple Music、Yab（若已安裝）
  2. 懸停 Spotify（在清單）→ 彈；懸停 Grok Bot（不在）→ 不彈
  3. 右鍵 Grok Bot → 勾「單一視窗也顯示預覽」→ 再懸停 → 彈
  4. 設定頁清單出現 Grok Bot；按移除 → 懸停不彈
  5. 把清單移除到空 → 重開 → 仍為空（不會再預填）
  6. 還原偏好、正式版
- [ ] **Step 7:** Commit `feat: 預覽例外清單：右鍵加入、設定頁管理，取代寫死的名單`

---

### Task 3: 文件

- [ ] README「視窗預覽」列：例外改成「加進例外清單的 App（右鍵 App →「單一視窗也顯示預覽」，設定頁可移除）」，並註明從 v2.17.0 升級會預填播放器與預設瀏覽器
- [ ] INTERNALS §6 預覽模式那段改寫：判斷吃清單、預填條件、為什麼清單刪空也要存空字典
- [ ] Commit `docs: 預覽例外清單`
