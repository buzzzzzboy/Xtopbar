# 工作列長相與內容 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 工作列的每個元件都能在設定裡調整，並存成多套「長相」和多套「內容」，各自切換。

**Architecture:** 「長相」是一份純資料 `Look`，由 `LookMetrics` 換算成尺寸，工作列畫面、寬度估算、設定頁預覽都讀同一份 `LookMetrics`。「內容」是 `ContentSet`；現有的 `dockPins` 等欄位照舊是「目前這套」的工作副本，換內容時整組換掉。拉滑桿和拖把手期間改的是 `LiveLook` 的臨時長相，放開才寫回 `Preferences`。

**Tech Stack:** Swift、SwiftUI、AppKit，用 `build.sh` 裡的 `swiftc` 直接編譯；沒有 Xcode 專案、XCTest、第三方套件。

**Spec:** `docs/superpowers/specs/2026-12-25-custom-looks-design.md`（選項的範圍、預設值、範本數值都以規格的表格為準，計畫不重抄）

## Global Constraints

- Apple Silicon、macOS 26 以上、編譯目標 `arm64-apple-macosx26.0`；只用 Liquid Glass，不寫替代畫法
- 升級後什麼都沒調的人，工作列位置與外觀和 v2.19.1 一模一樣。`scripts/test-bar-frames.sh` 從 Task 1 起每個 Task 都要通過，**不准為了通過而重錄基準**
- 真正的工作列上，點擊一律走視窗層命中測試（範圍上報到 `catalog.tabFrames`）；設定頁預覽可以用 SwiftUI 手勢
- 畫面和估寬讀同一份 `LookMetrics`；工作列畫面檔裡不再出現寫死的圖示大小、字級、間距
- UserDefaults 只經過 `Preferences`；新 key 是 `looks`、`currentLookID`、`contents`、`currentContentID`；舊 key 不刪
- 純邏輯檔不 import AppKit／SwiftUI，並加進 `scripts/test-widgets.sh` 的編譯清單
- 使用者看得到的字用繁體中文；註解沿用該檔案的語言，新檔案用簡體中文註解（和鄰近檔案一致）
- 不動 `xp` 分支；測試一律用 `--defaults-suite`，不碰使用者真正的設定；要控制滑鼠前先問使用者
- **三支檢查**＝`./build.sh`、`./scripts/test-widgets.sh`、`./scripts/test-bar-frames.sh`。每個 Task 結束時都通過才提交；提交訊息用 `feat:`／`refactor:`／`test:`／`docs:` 加中文，結尾附 Co-Authored-By

## Review Focus

1. **讀到不認得或壞掉的長相資料**（降版再升版、以後的版本多了新元件）：只丟掉那一項，其他設定保留 → Task 2 `decodeKeepsGoodFields`
2. **滑桿還沒放開就換長相或關設定視窗**：改動要存進原本那一套，不能跑到新的那套 → Task 5 `liveCommitGoesToItsOwnLook`、Task 11 驗證
3. **刪掉資料夾之後按復原**：不能叫回一個指向不存在資料夾的小工具 → Task 5 `undoResultCanBePruned`
4. **小螢幕、130%、全部小工具都放上去**：寬度不能變負的，開始鈕、搜尋鈕、至少一個 App 按鈕要在 → Task 3 `fitting…`
5. **在月薪或名稱欄位打字時按 ⌘Z**：復原的是文字，不是長相 → Task 11 驗證

---

## 檔案結構

| 檔案 | 責任 |
|---|---|
| Create `Sources/Look.swift`（純） | `Look`、元件與選項、範本、解碼與夾範圍；`GlassStyle`／`DockEdge`／`TaskbarGrouping` 搬進來 |
| Create `Sources/LookLayout.swift`（純） | 分塊、把手位置、固定寬、放不下時收誰、排列的編輯規則 |
| Create `Sources/LookMetrics.swift`（純） | 長相 → 尺寸：高度、縮放、各元件估寬 |
| Create `Sources/ClockText.swift`（純） | 時鐘文字、估寬樣本、下一個整分 |
| Create `Sources/LookLibrary.swift`（純） | 多套長相的增刪改換、復原記錄 |
| Create `Sources/LookMigration.swift`（純） | 舊設定 → 長相；舊的 `TaskbarWidget`／`TaskbarWidgetSlot` 只留在這裡供解碼 |
| Create `Sources/ContentLibrary.swift`（純） | `ContentSet` 與清單；`PinnedApp`／`StartFolder` 搬進來 |
| Create `Sources/LiveLook.swift` | 臨時長相、`LookMetrics.current`、SwiftUI environment、`LookColor` → 系統顏色 |
| Create `Sources/BarDemo.swift` | 示範 App 的 `AppCatalog`、`--dump-bar-frames` |
| Create `Sources/LookSettingsPage.swift` | 「長相」頁：名稱列、復原、元件盒 |
| Create `Sources/LookOptionForms.swift` | 「整條」與各元件的選項 |
| Create `Sources/LookPreview.swift` | 大預覽：選取、拖曳、看不見的原因 |
| Create `Sources/ContentSettingsPage.swift` | 「內容」頁；`PinnedAppsRow`、`HiddenAppsRow` 搬進來 |
| Create `scripts/test-bar-frames.sh`、`scripts/tests/bar-frames/` | 排版數字基準 |
| Create `scripts/tests/widgets/LookTests.swift` | 新純邏輯的測試，`func runLookTests()` 由 `main.swift` 呼叫 |
| Delete `Sources/TaskbarWidgets.swift` | 由 `LookLayout`／`LookMetrics` 取代（Task 8） |
| Modify | `Preferences`、`AppCatalog`、`TabBarView`、`TabBarController`、`TaskbarWidgetViews`、`GlassEffect`、`BackgroundFolder`、`SettingsWindow`、`StatusItemController`、`TaskbarAppMenu`、`TaskbarMenu`、`StartMenuView`、`NowPlaying`、`AppDelegate` |

---

### Task 1: 安全網——排版數字基準

在改任何東西之前，把 v2.19.1 的排版存成數字。

**Files:**
- Create: `Sources/BarDemo.swift`、`scripts/test-bar-frames.sh`、`scripts/tests/bar-frames/{label,icons,label-widgets,icons-widgets,bare}.{plist,json}`
- Modify: `Sources/Preferences.swift:239`、`Sources/AppCatalog.swift`、`Sources/NowPlaying.swift`、`Sources/AppDelegate.swift`

**Interfaces:**
- Produces:
  - 啟動參數 `--defaults-suite <名稱>`：`Preferences` 改用 `UserDefaults(suiteName:)`；沒帶就是 `.standard`
  - 啟動參數 `--dump-bar-frames <檔案>`：不建立工作列、不註冊快捷鍵，寫出 JSON 後結束
  - `BarDemo.catalog() -> AppCatalog`：不呼叫 `start()`，填好示範 App
  - `NowPlaying.loadDemo()`：播放器在跑、曲名「示範歌曲」

- [ ] **Step 1:** 實作兩個啟動參數與 `BarDemo.catalog()`。示範 App 依序：Finder（固定、前景）、行事曆（固定、沒執行）、Safari（`windowCount` 3、合併例外 `.always`，所以一定畫圓圈）、備忘錄（兩扇視窗，一扇最小化）、郵件（需要注意）。按鈕要經過 `TaskbarLayout.expand` 和 `layoutMetrics()`，不要手填寬度
- [ ] **Step 2:** `--dump-bar-frames` 把 `TabBarView` 放進不顯示的無邊框視窗排版，等 `tabFrames` 連續兩輪沒變再寫檔。JSON 欄位：`barWidth`、`barHeight`、`fixed`（`layoutMetrics().fixed`）、`buttons`（每個示範按鈕的估寬）、`frames`（id → `[x, y, w, h]`，取到 0.01；小工具的 id 換成 `nowPlaying`／`systemStats`／`salary`／`folder` 加位置序號，讓之後改 id 格式不影響比對）。視窗不顯示時若沒有上報，改放在螢幕外 `orderFrontRegardless()`
- [ ] **Step 3:** 五份 plist：`label`（全預設）、`icons`（`iconOnly`）、`label-widgets`（六個槽位都有東西、一個資料夾、月薪 42000、`uiScale` 1.15）、`icons-widgets`（同上加 `iconOnly`、`uiScale` 1）、`bare`（開始鈕、搜尋鈕都關）
- [ ] **Step 4:** `scripts/test-bar-frames.sh`：每個案例先 `defaults delete xtopbar.frames`、`defaults import`，再執行 `Xtopbar.app/Contents/MacOS/Xtopbar`，輸出到 `build/bar-frames/` 並和 repo 裡的 JSON `diff`；`--record` 才覆寫基準；結束時刪掉 suite
- [ ] **Step 5:** 執行 `./build.sh && ./scripts/test-bar-frames.sh --record && ./scripts/test-bar-frames.sh`。Expected: 五個案例都 `ok`；連跑兩次結果相同；`defaults read com.buzzzzzboy.xtopbar` 前後沒有差異
- [ ] **Step 6:** Commit `test: 工作列排版數字基準，改版時逐格比對`

---

### Task 2: 長相的資料模型

**Files:**
- Create: `Sources/Look.swift`、`scripts/tests/widgets/LookTests.swift`
- Modify: `Sources/Preferences.swift`（搬走三個 enum，補 `Codable`）、`scripts/test-widgets.sh`、`scripts/tests/widgets/main.swift`

**Interfaces — Produces:**

```swift
struct LookItem: Codable, Equatable, Identifiable {
    enum Kind: RawRepresentable, Codable, Hashable {   // rawValue: "apps" … "clock"、"folder:<UUID>"
        case apps, start, search, nowPlaying, systemStats, salary, clock, folder(UUID)
        var isWidget: Bool          // apps、start、search 以外
    }
    var kind: Kind
    var joinsPrevious = false       // 和左邊那個連成一塊
    var id: Kind { kind }
}
struct LookColor: Codable, Equatable { var r, g, b, a: Double }
struct AppButtonOptions { iconSize, showNames, fontSize, windowNameCap, spacing, groupSpacing,
                          showBadge, showRunningDot, dimMinimized, showProfileTag, grouping }
struct WidgetOptions { compact, fontSize, titleCap, showDate, showWeekday }
enum LookTemplate: String, Codable, CaseIterable { case plain, compact, largeIcons; var title: String }

struct Look: Codable, Equatable, Identifiable {
    var id: UUID, name: String, template: LookTemplate?
    var edge, scale, height, cornerFraction, gap, glassStyle, barTint, inkColor, accentColor, idleOpacity
    var items: [LookItem]
    var apps: AppButtonOptions
    var startSymbol: String?        // nil = Logo
    var startIconSize, searchIconSize: Double
    var widgetDefaults: WidgetOptions            // 還沒單獨調過的小工具用這份
    var widgets: [String: WidgetOptions]         // key = Kind.rawValue
    static func make(_ t: LookTemplate, name: String? = nil) -> Look   // items = start, search, apps
    func options(for kind: LookItem.Kind) -> WidgetOptions
    func contains(_ kind: LookItem.Kind) -> Bool
    func applying(_ t: LookTemplate) -> Look     // 只動規格「範本管的是」那些值
    func resetToTemplate() -> Look               // 沒有 template 就原樣回傳
    func normalized() -> Look
}
```

`applying` 對小工具：`widgetDefaults` 和 `widgets` 每一份的 `compact`、`fontSize` 都改，其他欄位不動。
`normalized`：數值夾進規格範圍；`apps` 恰好一個（缺了補在最後）；重複的元件只留第一個；第一個元件 `joinsPrevious = false`。解碼時逐欄 `try?`，讀不出來用預設值，最後一律 `normalized()`。

- [ ] **Step 1: 寫失敗的測試**

```swift
let plain = Look.make(.plain), large = Look.make(.largeIcons), slim = Look.make(.compact)
check(plain.height == 42 && plain.apps.iconSize == 18 && plain.apps.windowNameCap == 160 && plain.gap == 10, "plainDefaults")
check(large.height == 58 && large.apps.iconSize == 36 && !large.apps.showNames && large.apps.showRunningDot
      && large.apps.spacing == 0 && large.apps.groupSpacing == 4 && large.widgetDefaults.compact, "largeIconsDefaults")
check(slim.height == 34 && slim.cornerFraction == 0.45 && !slim.apps.showBadge, "compactDefaults")

// 範本只動尺寸和樣式
var mine = plain
mine.items.append(LookItem(kind: .clock)); mine.edge = .top; mine.scale = 1.1; mine.glassStyle = .solid
mine.barTint = LookColor(r: 1, g: 0, b: 0, a: 0.3); mine.idleOpacity = 0.5; mine.startSymbol = "star"
mine.apps.grouping = .always; mine.widgets["clock"] = WidgetOptions(showDate: false)
let big = mine.applying(.largeIcons)
check(big.items == mine.items && big.edge == .top && big.scale == 1.1 && big.glassStyle == .solid
      && big.barTint == mine.barTint && big.idleOpacity == 0.5 && big.startSymbol == "star"
      && big.apps.grouping == .always, "applyingKeepsArrangementAndColors")
check(big.height == 58 && big.options(for: .clock).compact && !big.options(for: .clock).showDate, "applyingRestylesWidgets")

// normalized
var bad = plain; bad.height = 500; bad.scale = 0.1
bad.items = [LookItem(kind: .clock, joinsPrevious: true), LookItem(kind: .clock)]
let good = bad.normalized()
check(good.height == 66 && good.scale == 0.8, "normalizedClamps")
check(good.items.map(\.kind) == [.clock, .apps] && !good.items[0].joinsPrevious, "normalizedItems")

// decodeKeepsGoodFields：不認得的元件、壞掉的欄位只丟那一項
let json = #"{"name":"舊的","height":"壞","gap":7,"items":[{"kind":"start"},{"kind":"hologram"},{"kind":"apps"}]}"#
let read = try? JSONDecoder().decode(Look.self, from: Data(json.utf8))
check(read?.name == "舊的" && read?.gap == 7 && read?.height == 42 && read?.items.map(\.kind) == [.start, .apps], "decodeKeepsGoodFields")
check((try? JSONDecoder().decode(Look.self, from: JSONEncoder().encode(mine))) == mine, "lookRoundTrip")
```

- [ ] **Step 2:** Run `./scripts/test-widgets.sh`。Expected: 編譯失敗，找不到 `Look`
- [ ] **Step 3:** 實作 `Sources/Look.swift`；測試小工具用的 `check` 沿用 `main.swift` 那個
- [ ] **Step 4:** Run 三支檢查。Expected: 全部通過
- [ ] **Step 5:** Commit `feat: 長相的資料模型與三套範本`

---

### Task 3: 元件的分塊與排列規則

**Files:** Create `Sources/LookLayout.swift`；Test `scripts/tests/widgets/LookTests.swift`

**Interfaces — Produces:**

```swift
struct LookPiece: Equatable { var kinds: [LookItem.Kind]; var hasApps: Bool }
enum LookLayout {
    static func pieces(_ items: [LookItem], isVisible: (LookItem.Kind) -> Bool, hasTabs: Bool) -> [LookPiece]
    enum HandleSide { case left, right }
    static func handleSide(_ pieces: [LookPiece]) -> HandleSide?
    /// App 按鈕以外的總寬：各元件 + 塊與塊之間的縫
    static func fixedWidth(_ pieces: [LookPiece], gap: CGFloat, width: (LookItem.Kind) -> CGFloat) -> CGFloat
    /// 放不下時要暫時收起的小工具（從最右邊開始；不含 apps、start、search）
    static func dropped(_ items: [LookItem], isVisible: (LookItem.Kind) -> Bool, hasTabs: Bool, gap: CGFloat,
                        minTabs: CGFloat, maxWidth: CGFloat, width: (LookItem.Kind) -> CGFloat) -> Set<LookItem.Kind>
}
enum LookEditing {
    static func move(_ kind: LookItem.Kind, to index: Int, in items: [LookItem]) -> [LookItem]  // index = 移完後的位置
    static func remove(_ kind: LookItem.Kind, from items: [LookItem]) -> [LookItem]
    static func add(_ kind: LookItem.Kind, to items: [LookItem]) -> [LookItem]
    static func setJoined(_ kind: LookItem.Kind, _ on: Bool, in items: [LookItem]) -> [LookItem]
    static func dropIndex(x: CGFloat, otherCenters: [CGFloat]) -> Int
}
```

規則：**先依連接分塊，再濾掉看不見的**，否則一塊的第一個藏起來時，後面的會黏到前一塊。移進一塊的中間就加入那一塊；移走或刪掉一塊的第一個，後面那個變成新的第一個（不連）。

- [ ] **Step 1: 寫失敗的測試**（`row("start +clock")` 建清單，`+` 表示連左邊；`text` 反過來印；`show` 印分塊）

```swift
let all: (LookItem.Kind) -> Bool = { _ in true }
func pieces(_ s: String, hide: Set<LookItem.Kind> = [], tabs: Bool = true) -> [LookPiece] {
    LookLayout.pieces(row(s), isVisible: { !hide.contains($0) }, hasTabs: tabs)
}
check(show(pieces("start search apps +systemStats nowPlaying")) == "start | search | apps systemStats | nowPlaying", "piecesJoin")
check(show(pieces("start nowPlaying +clock apps", hide: [.nowPlaying])) == "start | clock | apps", "hiddenHeadDoesNotMergeNeighbours")
check(show(pieces("start +nowPlaying +clock apps", hide: [.nowPlaying])) == "start clock | apps", "hiddenMiddleKeepsPiece")
check(show(pieces("start +apps +clock nowPlaying", tabs: false)) == "start | clock | nowPlaying", "noTabsSplitsAppPiece")

check(LookLayout.handleSide(pieces("start apps")) == .left && LookLayout.handleSide(pieces("apps clock")) == .right
      && LookLayout.handleSide(pieces("apps")) == nil && LookLayout.handleSide(pieces("start apps", tabs: false)) == nil, "handleSide")

let w: (LookItem.Kind) -> CGFloat = { $0 == .start || $0 == .search ? 42 : ($0 == .apps ? 0 : 100) }
check(LookLayout.fixedWidth(pieces("start search apps +systemStats nowPlaying"), gap: 10, width: w) == 314, "fixedWidth")
func drop(_ max: CGFloat) -> Set<LookItem.Kind> {
    LookLayout.dropped(row("start search apps clock salary nowPlaying"), isVisible: all, hasTabs: true,
                       gap: 10, minTabs: 56, maxWidth: max, width: w)
}
check(drop(490).isEmpty && drop(489) == [.nowPlaying], "fittingDropsRightmostFirst")
check(drop(50) == [.clock, .salary, .nowPlaying], "fittingNeverDropsStartSearchApps")

check(text(LookEditing.move(.search, to: 0, in: row("start search apps"))) == "search start apps", "moveToFront")
check(text(LookEditing.move(.clock, to: 2, in: row("start apps +salary clock"))) == "start apps +clock +salary", "moveIntoPieceJoins")
check(text(LookEditing.move(.apps, to: 0, in: row("start apps +salary"))) == "apps start salary", "moveHeadLeavesNewHead")
check(text(LookEditing.remove(.clock, from: row("apps +clock +salary"))) == "apps +salary", "removeMiddle")
check(text(LookEditing.remove(.apps, from: row("start apps"))) == "start apps", "appsCannotBeRemoved")
check(text(LookEditing.add(.clock, to: row("apps clock"))) == "apps clock", "addRejectsDuplicate")
check(text(LookEditing.setJoined(.start, true, in: row("start apps"))) == "start apps", "firstCannotJoin")
check(LookEditing.dropIndex(x: 55, otherCenters: [20, 50, 90]) == 2, "dropIndex")
```

- [ ] **Step 2:** Run `./scripts/test-widgets.sh`。Expected: 編譯失敗，找不到 `LookLayout`
- [ ] **Step 3:** 實作
- [ ] **Step 4:** Run。Expected: 全部通過
- [ ] **Step 5:** Commit `feat: 元件分塊、把手位置與放不下時的收起順序`

---

### Task 4: 尺寸與估寬、時鐘文字

**Files:** Create `Sources/LookMetrics.swift`、`Sources/ClockText.swift`；Test `LookTests.swift`

**Interfaces — Produces:**

```swift
struct LookMetrics: Equatable {
    let look: Look
    init(_ look: Look)
    func s(_ v: CGFloat) -> CGFloat              // × 縮放，取半 pt（同現在的 TTLayout.s）
    func font(_ v: CGFloat) -> CGFloat
    var barBaseHeight: CGFloat                   // 撐高後、未縮放
    var barHeight: CGFloat, cornerRadius: CGFloat, gap: CGFloat   // 已縮放
    // 以下未縮放
    var minTabs: CGFloat                         // 圖示 + 12 + 2 + 24
    func appButton(text: CGFloat, idlePinned: Bool) -> CGFloat
    func windowButton(text: CGFloat, cap: CGFloat, profileTag: CGFloat) -> CGFloat
    func widget(_ kind: LookItem.Kind, text: CGFloat?, hasTrack: Bool) -> CGFloat   // text = 該元件字級量出來的寬
    func coverSize(hasTrack: Bool) -> CGFloat    // 正在播放的封面
    var roundIconLimit: CGFloat                  // 開始／搜尋圖示最大畫多大 = barBaseHeight × 0.7
}
enum ClockText {
    static func string(_ date: Date, showDate: Bool, showWeekday: Bool, locale: Locale, timeZone: TimeZone) -> String
    static func widthSamples(showDate: Bool, showWeekday: Bool, locale: Locale) -> [String]   // 一週七天 × 10:58、22:58
    static func nextMinute(after: Date) -> Date
}
```

公式：
- 需要的高度 = 圖示 + 12；不顯示名字且有小圓點時 = 圖示 + 14。`barBaseHeight = max(look.height, 需要的高度)`。最大字級 17 需要 34，等於高度下限，不必另外算
- App 按鈕：顯示名字 `18 + 圖示 + 6 + 文字`，沒執行的固定項 `12 + 圖示`，不顯示名字 `12 + 圖示`；視窗按鈕的文字是 `min(文字 + 1, cap)` 再加設定檔標籤
- 小工具沿用 `TaskbarWidgetMetrics.width` 的公式，兩處換成變數：播放鍵的 14 和 CPU 的 150 乘上 `字級 ÷ 12`、精簡時的封面 36／30 乘上 `barBaseHeight ÷ 58`，都四捨五入成整數。不精簡的封面照舊 18。時鐘 = 16 + 文字
- 文字上限：歌名 `titleCap`、資料夾 120

- [ ] **Step 1: 寫失敗的測試**

```swift
let p = LookMetrics(plain), l = LookMetrics(large)
check(p.barBaseHeight == 42 && l.barBaseHeight == 58, "heights")
var tall = plain; tall.apps.iconSize = 40
check(LookMetrics(tall).barBaseHeight == 52 && tall.height == 42, "heightGrowsForIcon")
tall.apps.showNames = false; tall.apps.showRunningDot = true
check(LookMetrics(tall).barBaseHeight == 54, "heightGrowsForIconAndDot")
var small = plain; small.scale = 0.9
check(LookMetrics(small).barHeight == 38 && LookMetrics(small).gap == 9, "scaleRoundsToHalfPoint")

check(p.appButton(text: 50, idlePinned: false) == 92 && p.appButton(text: 50, idlePinned: true) == 30, "appButtonLabel")
check(l.appButton(text: 50, idlePinned: false) == 48 && l.windowButton(text: 300, cap: 160, profileTag: 0) == 48, "appButtonIcon")
check(p.windowButton(text: 300, cap: 160, profileTag: 0) == 202, "windowButtonCapped")
check(p.minTabs == 56 && l.minTabs == 74, "minTabs")

// 和 v2.19.1 相同的數字
check(p.widget(.nowPlaying, text: 500, hasTrack: true) == 242 && p.widget(.nowPlaying, text: nil, hasTrack: false) == 58, "nowPlayingLabel")
check(l.widget(.nowPlaying, text: 500, hasTrack: true) == 130 && l.widget(.nowPlaying, text: nil, hasTrack: false) == 66, "nowPlayingIcon")
check(p.widget(.systemStats, text: nil, hasTrack: false) == 150 && l.widget(.systemStats, text: nil, hasTrack: false) == 46, "stats")
check(p.widget(.salary, text: 120, hasTrack: false) == 163 && l.widget(.salary, text: 120, hasTrack: false) == 58, "salary")
let f = LookItem.Kind.folder(UUID())
check(p.widget(f, text: 50, hasTrack: false) == 97 && p.widget(f, text: 999, hasTrack: false) == 167, "folder")

// 矮條放精簡小工具：封面跟著縮，條不變高
let sm = LookMetrics(slim)
check(sm.barBaseHeight == 34 && sm.coverSize(hasTrack: true) == 21 && sm.widget(.nowPlaying, text: 500, hasTrack: true) == 90, "compactWidgetFitsShortBar")

let tz = TimeZone(identifier: "Asia/Taipei")!, gb = Locale(identifier: "en_GB")
let day = ISO8601DateFormatter().date(from: "2026-12-25T06:30:20Z")!     // 台北 14:30:20、星期五
let full = ClockText.string(day, showDate: true, showWeekday: true, locale: gb, timeZone: tz)
check(full.contains("14:30") && full.contains("25") && full.contains("Fri"), "clockFull")
check(ClockText.string(day, showDate: false, showWeekday: false, locale: gb, timeZone: tz) == "14:30", "clockTimeOnly")
check(ClockText.nextMinute(after: day).timeIntervalSince(day) == 40, "clockNextMinute")
check(ClockText.widthSamples(showDate: true, showWeekday: true, locale: gb).count == 14, "clockSamples")
```

- [ ] **Step 2:** Run。Expected: 編譯失敗，找不到 `LookMetrics`
- [ ] **Step 3:** 實作。時鐘用 `DateFormatter.setLocalizedDateFormatFromTemplate`：日期星期（`MMMd`、`EEE` 依選項組合）和時間（`jmm`）分兩段格式化，用一個空格接起來。合成一個格式的話，英文會變成「Fri 25 Dec at 14:30」。`jmm` 會跟系統的 12／24 小時制
- [ ] **Step 4:** Run。Expected: 全部通過
- [ ] **Step 5:** Commit `feat: 由長相推出尺寸與估寬，加上時鐘文字`

---

### Task 5: 多套長相、復原、舊設定搬遷

**Files:** Create `Sources/LookLibrary.swift`、`Sources/LookMigration.swift`；Modify `Sources/TaskbarWidgets.swift`（`TaskbarWidget`、`TaskbarWidgetSlot` 搬到 `LookMigration.swift`）；Test `LookTests.swift`

**Interfaces — Produces:**

```swift
struct LookLibrary: Equatable {
    private(set) var looks: [Look]                // 永遠至少一套
    private(set) var currentID: UUID
    init(looks: [Look], currentID: UUID?)         // 空的 → 平常範本；找不到 currentID → 第一套
    var current: Look { get }
    mutating func update(_ body: (inout Look) -> Void)      // 改目前這套，完後 normalized
    mutating func replace(_ look: Look)                     // 依 id 換掉，不管是不是目前這套
    mutating func select(_ id: UUID)
    mutating func duplicate(_ id: UUID)                     // 名字「平常 2」；插在原本後面並選取
    mutating func add(_ t: LookTemplate)                    // = 目前這套.applying(t)，名字用範本名（重複就加序號）；放最後並選取
    mutating func remove(_ id: UUID)                        // 最後一套不動；刪掉目前的就選左邊那套，沒有左邊選右邊
    mutating func rename(_ id: UUID, _ name: String)        // 空白名字不改
    mutating func reset(_ id: UUID)
    mutating func pruneFolders(existing: Set<UUID>)
}
struct LookHistory {                                        // 最多 50 步
    mutating func record(_ before: LookLibrary)             // 清掉重做
    mutating func undo(from now: LookLibrary) -> LookLibrary?
    mutating func redo(from now: LookLibrary) -> LookLibrary?
    mutating func clear(); var canUndo: Bool; var canRedo: Bool
}
struct LegacyLook { edge, scale, glassStyle, idleOpacity, grouping, iconOnly, showStart, showSearch, widgets: [TaskbarWidget] }
enum LookMigration { static func library(from old: LegacyLook) -> LookLibrary }
```

- [ ] **Step 1: 寫失敗的測試**

```swift
var lib = LookLibrary(looks: [], currentID: nil)
check(lib.looks.count == 1 && lib.current.template == .plain, "emptyFallsBackToPlain")
let first = lib.currentID
lib.duplicate(first)
check(lib.looks.map(\.name) == ["平常", "平常 2"] && lib.currentID == lib.looks[1].id && lib.looks[0].id != lib.looks[1].id, "duplicate")
lib.update { $0.items = LookEditing.add(.clock, to: $0.items) }
lib.add(.largeIcons)
check(lib.current.name == "大圖示" && lib.current.contains(.clock) && lib.current.height == 58, "addFromTemplateKeepsItems")
check(!lib.looks[0].contains(.clock), "looksAreIndependent")
lib.remove(lib.currentID)
check(lib.current.name == "平常 2", "removeCurrentSelectsLeft")

// liveCommitGoesToItsOwnLook：拖到一半換了套，寫回的是原本那套
var live = lib.current; live.height = 60
lib.select(first); lib.replace(live)
check(lib.current.height == 42 && lib.looks[1].height == 60, "liveCommitGoesToItsOwnLook")

var h = LookHistory(); let before = lib
h.record(before); lib.update { $0.gap = 20 }
let after = lib
lib = h.undo(from: lib)!
check(lib == before && h.canRedo && h.redo(from: lib) == after, "undoRedo")

// undoResultCanBePruned：復原叫回來的資料夾小工具，資料夾已經沒了就清掉
let gone = UUID()
var withFolder = lib; withFolder.update { $0.items = LookEditing.add(.folder(gone), to: $0.items) }
withFolder.pruneFolders(existing: [])
check(!withFolder.current.contains(.folder(gone)), "undoResultCanBePruned")

// 搬遷：六個槽位攤平
let a = UUID(), b = UUID(), c = UUID()
var old = LegacyLook(edge: .top, scale: 1.1, glassStyle: .frosted, idleOpacity: 0.7, grouping: .never, iconOnly: false,
                     showStart: true, showSearch: true, widgets: [
    TaskbarWidget(kind: .folder(c), slot: .afterBar), TaskbarWidget(kind: .nowPlaying, slot: .beforeStart),
    TaskbarWidget(kind: .salary, slot: .afterStart), TaskbarWidget(kind: .systemStats, slot: .beforeBar),
    TaskbarWidget(kind: .folder(a), slot: .barLeading), TaskbarWidget(kind: .folder(b), slot: .barTrailing)])
let m = LookMigration.library(from: old)
check(text(m.current.items) == "nowPlaying start salary search systemStats folder:\(a) +apps +folder:\(b) folder:\(c)", "migrateSlots")
check(m.looks.map(\.name) == ["平常", "精簡", "大圖示"] && m.current.name == "平常" && m.current.template == .plain, "migrateNames")
check(m.looks.allSatisfy { $0.items == m.current.items && $0.edge == .top && $0.scale == 1.1 && $0.glassStyle == .frosted
      && $0.idleOpacity == 0.7 && $0.apps.grouping == .never }, "migrateSharesArrangement")
old.iconOnly = true; old.showStart = false; old.showSearch = false; old.widgets = []
let i = LookMigration.library(from: old).current
check(text(i.items) == "apps" && i.name == "平常" && i.template == .largeIcons && i.height == 58, "migrateIconOnly")
```

- [ ] **Step 2:** Run。Expected: 編譯失敗，找不到 `LookLibrary`
- [ ] **Step 3:** 實作
- [ ] **Step 4:** Run。Expected: 全部通過；`TaskbarWidget` 的舊 JSON 格式不變（現有 `codableRoundTrip` 還在）
- [ ] **Step 5:** Commit `feat: 多套長相、復原與舊設定搬遷`

---

### Task 6: 多套內容

**Files:** Create `Sources/ContentLibrary.swift`；Modify `Sources/Preferences.swift`（搬走 `PinnedApp`、`StartFolder`）；Test `LookTests.swift`

**Interfaces — Produces:**

```swift
struct ContentSet: Codable, Equatable, Identifiable {
    var id: UUID, name: String
    var dockPins: [PinnedApp], startPins: [PinnedApp], startOrder: [String], startFolders: [StartFolder], hiddenApps: [String: String]
}
struct ContentLibrary: Equatable {
    private(set) var sets: [ContentSet]; private(set) var currentID: UUID
    init(sets: [ContentSet], currentID: UUID?, working: ContentSet)   // 目前這套的內容以 working（舊 key）為準
    var current: ContentSet { get }
    var folderIDs: Set<UUID> { get }                                  // 所有內容的資料夾
    mutating func updateCurrent(_ body: (inout ContentSet) -> Void)
    mutating func select(_ id: UUID); mutating func duplicate(_ id: UUID); mutating func addEmpty()   // 「新內容」
    mutating func remove(_ id: UUID); mutating func rename(_ id: UUID, _ name: String)
}
```

`ContentSet` 除了 `name` 都有預設值（新 `id`、空清單）。`working` 只取五個內容欄位，名稱和 `id` 以存檔那套為準；`sets` 是空的才整份採用。命名、選取、最後一套不能刪的規則同 `LookLibrary`。複製時資料夾的 `id` 不變。

- [ ] **Step 1: 寫失敗的測試**

```swift
let dir = StartFolder(name: "工具")
let mail = PinnedApp(bundleID: "com.apple.mail", path: "/System/Applications/Mail.app", name: "郵件")
let now = ContentSet(name: "平常", dockPins: [mail], startFolders: [dir])
var cl = ContentLibrary(sets: [], currentID: nil, working: now)
check(cl.sets.count == 1 && cl.current.dockPins == [mail], "contentFirstLaunch")
let home = cl.currentID
cl.duplicate(home)
check(cl.current.name == "平常 2" && cl.current.startFolders[0].id == dir.id, "duplicateKeepsFolderID")
cl.updateCurrent { $0.dockPins = []; $0.startFolders = [] }
cl.select(home)
check(cl.current.dockPins == [mail] && cl.current.startFolders == [dir], "editsAfterSwitchStayInTheirSet")
check(cl.folderIDs == [dir.id], "folderStillReferenced")
cl.remove(home)
check(cl.folderIDs.isEmpty && cl.sets.count == 1, "removingSetDropsItsFolders")

// 降版期間用舊版改過固定項：再升版時以舊 key 為準，其他套不動
var edited = now; edited.dockPins = []
let back = ContentLibrary(sets: [now, ContentSet(name: "下班", dockPins: [mail])], currentID: now.id, working: edited)
check(back.current.dockPins.isEmpty && back.current.name == "平常" && back.sets[1].dockPins == [mail], "workingCopyWins")
```

- [ ] **Step 2:** Run。Expected: 編譯失敗，找不到 `ContentSet`
- [ ] **Step 3:** 實作，欄位解碼同 `Look`（逐欄 `try?`）
- [ ] **Step 4:** Run。Expected: 全部通過
- [ ] **Step 5:** Commit `feat: 多套內容的資料模型`

---

### Task 7: 接上 Preferences

這一步只存、不畫：工作列還讀舊欄位，行為完全不變。

**Files:** Create `Sources/LiveLook.swift`；Modify `Sources/Preferences.swift`、`Sources/AppCatalog.swift:1168-1176`

**Interfaces — Produces:**

```swift
extension Preferences {   // 實際寫在類別本體
    @Published private(set) var lookLibrary: LookLibrary
    @Published private(set) var contentLibrary: ContentLibrary
    var look: Look { LiveLook.shared.value ?? lookLibrary.current }
    func editLooks(_ body: (inout LookLibrary) -> Void)     // 先 LiveLook.commit()；有變才存、記復原、清不存在的資料夾
    func editLook(_ body: (inout Look) -> Void)             // 改目前這套
    var tracksLookHistory: Bool                             // 設定視窗開著才 true；設 false 時清空
    func undoLooks(); func redoLooks(); var lookHistory: LookHistory { get }
    func selectContent(_ id: UUID)
    func editContents(_ body: (inout ContentLibrary) -> Void)
}
@MainActor final class LiveLook: ObservableObject {
    static let shared: LiveLook
    @Published private(set) var value: Look?
    func edit(_ body: (inout Look) -> Void)   // 0.5 秒沒有下一次就自動 commit
    func commit()                             // 用 LookLibrary.replace 依 id 寫回（記一步復原），再清成 nil；沒有臨時值就什麼都不做
}
```

- [ ] **Step 1:** 載入順序：沒有 `looks` 這個 key → `LookMigration.library`（資料夾小工具先用 `startFolders` 清過一次）；有 key 但解不出來 → `LookLibrary(looks: [], currentID: nil)` 並 `TTLog`。`contentLibrary` 用舊 key 載入的五個欄位當 `working`
- [ ] **Step 2:** `dockPins`、`startPins`、`startOrder`、`startFolders`、`hiddenApps` 的 `didSet` 照舊寫舊 key，再 `updateCurrent`。`selectContent` 換五個欄位的期間不回寫，全部換完才更新 `contentLibrary` 一次
- [ ] **Step 3:** 任何讓 `contentLibrary.folderIDs` 變少的操作之後，對 `lookLibrary` 做 `pruneFolders`，**不記復原**；`undoLooks`／`redoLooks` 套用前也做一次。`Preferences.swift:638` 和 `deleteStartFolder` 裡的 `pruned` 移除，但舊欄位 `taskbarWidgets` 還在畫，刪資料夾時照舊清它，到 Task 8 一起拿掉
- [ ] **Step 4:** `--dump-bar-frames` 的 JSON 之外，另寫 `build/bar-frames/<案例>.look.txt`：目前長相的元件排列（同測試的 `text` 格式）與內容名稱
- [ ] **Step 5:** Run 三支檢查。Expected: 全部通過；`label-widgets.look.txt` 依序列出六個槽位的元件，且 `apps` 前後是連接的
- [ ] **Step 6:** Commit `feat: 長相與內容存進偏好設定，第一次啟動自動搬遷`

---

### Task 8: 工作列改讀長相

最大的一步。做完後舊的外觀欄位消失，排版數字要和 Task 1 的基準完全相同。

**Files:** Modify `Preferences`、`AppCatalog`、`TabBarView`、`TabBarController`、`TaskbarWidgetViews`、`BackgroundFolder`、`TaskbarMenu`、`TaskbarAppMenu`、`StatusItemController`、`StartMenuView`、`SettingsWindow`、`BarDemo`；Delete `Sources/TaskbarWidgets.swift` 與它的測試

**Interfaces:**
- Consumes: Task 3 `LookLayout`、Task 4 `LookMetrics`、Task 7 `Preferences.look`／`LiveLook`
- Produces:
  - `LookMetrics.current`（MainActor，讀 `Preferences.shared.look`）；`EnvironmentValues.lookMetrics`，由 `TabBarView` 根部設定，條上所有視圖從這裡讀
  - `AppCatalog.pieces() -> [LookPiece]`（已套用可見性、有沒有標籤、放不下的收起）、`AppCatalog.reexpand()`（用上次採集的結果重新展開按鈕，不重新查執行中的 App）
  - `TaskbarWidgets.width(_ kind: LookItem.Kind, _ m: LookMetrics) -> CGFloat`（MainActor，接上歌名、資料夾名、薪水、時鐘的文字量測；字型大小用該元件的字級）
  - `LookItem.Kind.hitID`：`start`／`search` 用原本的保留 id，其他是 `__widget__<rawValue>`，正在播放兩端加 `__prev`／`__next`
  - `Preferences` 的 `dockEdge`、`uiScale`、`glassStyle`、`idleOpacity`、`taskbarGrouping` 改成讀寫 `look` 的計算屬性；`iconOnly`、`showStartButton`、`showWebSearchButton`、`taskbarWidgets`、`tabGap`、`groupGap`、`LiveScale` 移除

- [ ] **Step 1:** `TTLayout` 只留 `scale`、`s`、`font`、`barHeight`、`barBaseHeight`、`barCornerRadius`，全部轉給 `LookMetrics.current`；預覽、⌥Tab、右鍵選單、搜尋浮窗繼續用它。`TaskbarMenu` 的圓角改用 `barHeight / 2`，不跟長相的圓角走
- [ ] **Step 2:** `TabBarView` 改成一塊一塊畫：塊與塊之間放縫或把手（`handleSide`）；含 App 按鈕的塊沿用現在的 `bar`（捲動區寬度照舊夾在 0 以上），其他塊共用一片玻璃。`AppTab`、`StartButton`、搜尋鈕、小工具的尺寸全部從 `lookMetrics` 讀；`iconOnly` 的判斷改成 `!look.apps.showNames`（App 按鈕、把手的線）或該元件的 `compact`（小工具）
- [ ] **Step 3:** `AppCatalog.layoutMetrics()` 的寬度全部換成 `LookMetrics`；`fixed = 24 + fixedWidth`；`minTitleCap = min(60, windowNameCap)`。`preferredWidth` 的首次估算改用同一組公式，不再出現 108
- [ ] **Step 4:** 實測寬換算：`reportContentWidth` 同時記下當時的 `LookMetrics`；`preferredWidth` 用 `實測 × 估(現在的按鈕, 現在的尺寸) ÷ 估(現在的按鈕, 量的時候的尺寸)`。尺寸沒變時比值是 1，和現在一樣
- [ ] **Step 5:** 把手改成 `LiveLook.edit { $0.scale = … }`，放開時 `commit()`；換算照舊用 `barBaseHeight`。`BackgroundFolderChip` 改觀察 `LiveLook`，高度、圓角跟長相，和工作列的間距照舊 6
- [ ] **Step 6:** `TabBarController` 的外觀訂閱收成兩條：`$lookLibrary` 的目前長相變了 → 收起所有浮窗、`currentWidth = 0`、`invalidateLayout()`、`syncContent()`、更新待機不透明度；`LiveLook.$value` 變了 → `reexpand()`、`relayout()`、更新待機不透明度。「和小工具有沒有關」的判斷（換歌、薪水、資料夾改名）改看 `look.contains`
- [ ] **Step 7:** `hasBarItems`、「開啟開始選單」等三處選單條件改看 `look.contains(.start)`。小工具右鍵的「移到 ▸ 槽位」改成「往左移」「往右移」（`LookEditing.move`，到頭時變灰），其他項目不變。開始選單資料夾的「放到工作列」改用 `LookEditing.add`
- [ ] **Step 8:** 設定視窗先只拿掉「只顯示圖示」「工作列小工具」「顯示開始按鈕」「在工作列顯示搜尋按鈕」，薪資設定暫時留在原頁，其他照舊能用
- [ ] **Step 9:** Run `git grep -nE "iconOnly|LiveScale|TaskbarWidgetSlot|WidgetArrangement" -- Sources`。Expected: 只剩 `LookMigration.swift`、`Preferences.swift` 讀舊 key 的地方，以及 SwiftUI 自己的 `.labelStyle(.iconOnly)`
- [ ] **Step 10:** Run 三支檢查。Expected: 五個案例的排版數字和 Task 1 的基準**逐格相同**
- [ ] **Step 11:** Commit `refactor: 工作列、估寬與控制器改讀同一份長相`

---

### Task 9: 新的外觀選項

**Files:** Modify `TabBarView`、`GlassEffect`、`BackgroundFolder`、`TaskbarWidgetViews`、`LiveLook`

**Interfaces — Produces:** `GlassBackdrop(style:cornerRadius:tint: NSColor? = nil)`；`BarInk(custom: Color?)`；`LookColor.nsColor`、`LookColor.color`；`enum StartSymbols { static let all: [String] }`

- [ ] **Step 1:** 圓角：`cornerRadius = barHeight / 2 × cornerFraction`，塊、開始鈕、小工具、選取藥丸、悬停底都跟著；100% 時沿用現在各自的形狀（`Circle`、`Capsule(.continuous)`、`RoundedRectangle(.continuous)`）
- [ ] **Step 2:** App 按鈕開關：視窗數圓圈、最小化變淡（0.55）、設定檔標籤（關掉時估寬也不算它）。執行小圓點在顯示名字時畫在圖示下緣的 overlay 裡，不佔位；不顯示名字時照現在的直排，關掉就不留位置
- [ ] **Step 3:** 顏色：背景顏色對液態玻璃用 `NSGlassEffectView.tintColor`，毛玻璃疊一層同色，純色直接換底色；只給工作列和「背景執行」小方塊，其他浮窗不傳。文字與圖示顏色走 `BarInk`；重點色套在視窗數圓圈和兩種需要注意的圓點。三者都是「自動」時，畫法和現在完全相同
- [ ] **Step 4:** 開始鈕圖示：Logo 或 `StartSymbols.all`（`square.grid.2x2.fill`、`circle.grid.3x3.fill`、`apple.logo`、`star.fill`、`house.fill`、`command`）；開始鈕、搜尋鈕畫的大小不超過 `roundIconLimit`
- [ ] **Step 5:** `test-bar-frames.sh` 加第六個案例 `custom`：直接寫入 `looks`，圖示 28、高 50、間距 16、按鈕間距 8、顯示小圓點、CPU 接在 App 按鈕後面。先人工核對數字符合 Task 4 的公式，再錄這一個案例
- [ ] **Step 6:** Run 三支檢查。Expected: 原本五個案例不變，`custom` 通過
- [ ] **Step 7:** Commit `feat: 工作列圓角、顏色、開關類選項與開始鈕圖示`

---

### Task 10: 時鐘

**Files:** Modify `Sources/TaskbarWidgetViews.swift`、`Sources/TabBarController.swift`（`pressWidget`）

- [ ] **Step 1:** `ClockWidgetView` 與 `ClockTicker`：引用計數做法同 `SalaryTicker`，每次排到 `ClockText.nextMinute`；沒有時鐘在顯示就沒有計時器；喚醒、`NSCurrentLocaleDidChange`、`NSSystemTimeZoneDidChange` 時立刻重算
- [ ] **Step 2:** 寬度取 `widthSamples` 裡最寬的一個，等寬數字，所以每分鐘跳動時條寬不變；語言或時制變了才重排
- [ ] **Step 3:** 按一下打開「行事曆」（`com.apple.iCal`），做法同 CPU 小工具打開「活動監視器」；懸停提示「按一下開啟「行事曆」」
- [ ] **Step 4:** `custom` 案例加上時鐘並重錄這一個案例（時鐘的 frame 只有寬度固定的部分，不受執行時間影響）。Run 兩次，隔至少一分鐘。Expected: 結果相同
- [ ] **Step 5:** Commit `feat: 時鐘小工具`

---

### Task 11: 「長相」設定頁

**Files:** Create `Sources/LookSettingsPage.swift`、`Sources/LookOptionForms.swift`；Modify `Sources/SettingsWindow.swift`

**Interfaces:**
- Consumes: `Preferences.editLooks/editLook/undoLooks`、`LiveLook.edit/commit`
- Produces:
  - `SettingsPage.look`（取代 `.appearance`，標題「長相」）
  - `SettingsWindowController.show(page: SettingsPage, selecting: LookItem.Kind? = nil)`
  - `LookSettingsPage(prefs:)`，內有 `@State selection: LookItem.Kind = .apps`；`LookOptionForms(kind:prefs:)`、`WholeBarForm(prefs:)`

- [ ] **Step 1:** 名稱列：每套一顆，目前的打勾；「＋」選單＝複製目前的／平常／精簡／大圖示；右鍵＝重新命名、複製、刪除、還原成範本的樣子。不適用的項目變灰。新增後直接進入改名
- [ ] **Step 2:** 元件盒：列出還沒放上去的元件，資料夾是子選單（目前內容裡的）；點了加到最右邊並選取
- [ ] **Step 3:** 選項：依規格兩張表的範圍與順序。滑桿和顏色走 `LiveLook.edit`，滑桿放開時 `commit()`；開關和選單直接 `editLook`。「依 App 合併」時「視窗按鈕的名字最寬」變灰。薪水選項下面接現有的 `SalarySettings`，標「所有長相共用」。App 按鈕沒有「移除」；第一個元件沒有「和左邊連成一塊」
- [ ] **Step 4:** 復原／重做按鈕與 ⌘Z／⇧⌘Z：用設定視窗的本地按鍵監聽，`firstResponder` 是 `NSText` 時放行給文字欄位。視窗出現時 `tracksLookHistory = true`，關閉時先 `LiveLook.commit()` 再設 `false`；離開這一頁也 `commit()`
- [ ] **Step 5:** 舊「外觀」頁其餘項目（隱藏系統 Dock、不擋視窗、自動隱藏、喚醒熱區寬度、進出場動畫、顯示視窗名稱的 App）搬到「Dock 與開始選單」頁，文字不改。小工具右鍵的「在設定中調整…」「薪資設定…」改開長相頁並選取該元件
- [ ] **Step 6:** 用 `--defaults-suite xtopbar.dev --settings` 開起來驗證（先問使用者能不能控制滑鼠）：拉「高度」時工作列跟著變；拉到一半用選單列換長相，回來看原本那套有存到；改名欄打字時 ⌘Z 只復原文字；拉一次滑桿按一次 ⌘Z 就回到原值
- [ ] **Step 7:** Run 三支檢查，Commit `feat: 設定新增「長相」頁`

---

### Task 12: 大預覽

**Files:** Create `Sources/LookPreview.swift`；Modify `LookSettingsPage`、`TabBarView`、`GlassEffect`、`TaskbarWidgetViews`、`BarDemo`

**Interfaces — Produces:** `EnvironmentValues.isLookPreview: Bool`；`LookPreview(prefs:selection: Binding<LookItem.Kind>)`；`enum HiddenReason: String { case noPlayer = "播放器沒開，現在不會顯示", noFolder = "目前的內容沒有這個資料夾", noRoom = "這塊螢幕放不下" }`

- [ ] **Step 1:** 用 `BarDemo.catalog()` 加上 `TabBarView`，不另寫一套畫面；底下墊 SwiftUI `MeshGradient`，不讀使用者的桌布檔（桌布放在「桌面」或「文件」時會跳權限詢問）。太寬就整條等比縮小
- [ ] **Step 2:** `isLookPreview` 為真時：所有元件都畫，此刻看不見的變淡，並在選項區上方寫出 `HiddenReason`；正在播放用示範曲目；毛玻璃改 `.withinWindow`；不畫右鍵選單、不上報懸停。放不放得下用設定視窗所在螢幕的可用寬度計算。先確認液態玻璃在視窗裡會透出漸層，不會的話預覽改用 SwiftUI `.glassEffect`
- [ ] **Step 3:** 預覽上蓋一層透明的手勢層，用示範 catalog 的 `tabFrames` 判斷點到哪個元件（App 按鈕區 = 所有按鈕的聯集），選取的加外框。拖曳用 `LookEditing.dropIndex`／`move`，其他元件讓開；拖出預覽外超過 40 pt 放開就是移除，App 按鈕區拖出去則彈回。整次拖曳只寫一次長相
- [ ] **Step 4:** 預覽只在長相頁存在，離開就拆掉
- [ ] **Step 5:** 驗證（同 Task 11 的方式）：沒開播放器時加「正在播放」，看得到淡色的它、選得到、移得掉；把時鐘拖到開始鈕左邊，工作列同步；拖進「App 按鈕＋CPU」中間會連成一塊；深色、淺色與三種材質各截一張圖，和真工作列並排比對
- [ ] **Step 6:** Run 三支檢查，Commit `feat: 長相頁的大預覽，可點選與拖曳`

---

### Task 13: 「內容」設定頁與選單切換

**Files:** Create `Sources/ContentSettingsPage.swift`；Modify `SettingsWindow`、`StatusItemController`、`TabBarView`、`TabBarController`

- [ ] **Step 1:** `SettingsPage.content`（標題「內容」，排在長相後面）：名稱列規則同長相，「＋」＝複製目前的／空白的，沒有還原；刪除前確認，文字「刪除「下班」？裡面有 3 個固定項、1 個資料夾，無法復原。」。下面是固定到工作列、固定到開始選單、從工作列隱藏的 App，從「Dock 與開始選單」頁搬來；「合併例外」留在原頁
- [ ] **Step 2:** 選單列圖示的選單、工作列空白處的右鍵選單各加「長相 ▸」「內容 ▸」：列出每一套、目前的打勾、分隔線、「編輯…」。右鍵選單的「只顯示圖示」移除
- [ ] **Step 3:** `selectContent` 之前先收起開始選單、資料夾卡片與預覽（它們可能正開著一個新內容裡沒有的資料夾）
- [ ] **Step 4:** 驗證（`--defaults-suite`）：複製內容 →「平常 2」裡取消固定一個 App、改資料夾名 → 換回「平常」原樣還在 → 重開 App 後兩套都對；刪除含唯一一份資料夾的內容後，工作列上那顆小工具在所有長相裡都消失；兩邊的選單都能換
- [ ] **Step 5:** Run 三支檢查，Commit `feat: 設定新增「內容」頁，選單可切換長相與內容`

---

### Task 14: 文件與整體驗收

**Files:** Modify `README.md`、`docs/INTERNALS.md`

- [ ] **Step 1:** README 加「長相」「內容」的用法，拿掉「只顯示圖示」開關與槽位的說明；INTERNALS 補 `Look` → `LookMetrics` → 畫面／估寬的資料流、搬遷規則、`LiveLook`、`--defaults-suite` 與排版基準的用法
- [ ] **Step 2:** 問過使用者後做實機驗收。用 `defaults export com.buzzzzzboy.xtopbar - | defaults import xtopbar.accept -` 複製一份真實設定，開發版一律帶 `--defaults-suite xtopbar.accept`；做完刪掉 suite、重開正式版，並確認正式設定沒變
- [ ] **Step 3:** 依規格「驗收」逐項：
  - v2.19.1 與開發版在標籤、圖示、有小工具三種設定下各截一張，同位置比對
  - 每個選項調到最小與最大，各做一次點擊、拖曳排序、右鍵、懸停預覽，都落在看到的位置
  - 80% 與 130% 各拖一次把手，條寬不來回抖
  - 沒放時鐘、設定關著時，取樣確認沒有多出計時器，CPU 用量和舊版相同
  - 兩塊螢幕一起換長相；手邊只有一塊時明說沒驗到
- [ ] **Step 4:** Run 三支檢查；`git status --short` 沒有遺漏的檔案
- [ ] **Step 5:** Commit `docs: 長相與內容的使用說明與實作筆記`

發版不在這份計畫裡，合併後照專案既有的發版流程另外做。
