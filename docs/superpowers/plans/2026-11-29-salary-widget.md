# 薪水累積器小工具 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 新增第四種工作列小工具「薪水累積器」，上班時段即時顯示今天已賺／本月累計，點一下切換。

**Architecture:** 金額計算寫成純邏輯檔 `Sources/SalaryMath.swift`（只用 Foundation），加進 `scripts/test-widgets.sh` 一起測。小工具模型多一個 `TaskbarWidget.Kind.salary`，沿用現有的槽位、估寬、命中測試、右鍵選單與設定清單。畫面由一個按需啟動的 `SalaryTicker` 驅動：上班時段每秒更新，其他時段只在下一個時間邊界醒一次。

**Tech Stack:** Swift、SwiftUI、AppKit、Combine；`build.sh` 用 swiftc 直接編譯，沒有 Xcode 專案或 XCTest。

**Spec:** `docs/superpowers/specs/2026-11-29-salary-widget-design.md`

## Global Constraints

- 只支援 macOS 26 以上、Apple Silicon，編譯目標 `arm64-apple-macosx26.0`；只用 Liquid Glass（`GlassBackdrop`／`GlassPill`），不寫舊系統的替代畫法
- 點擊一律走窗口層命中測試：`widget.hitID` 上報到 `catalog.tabFrames`，由 `TabBarController.pressWidget` 分派；不靠 SwiftUI `Button`
- 寬度用估算值（`TaskbarWidgetMetrics.width`），依月薪位數決定，整個月固定；數字跳動不能讓條寬改變
- 縮放一律走 `TTLayout.s()`／`TTLayout.font()`；金額用 `.monospacedDigit()`
- 程式碼註解沿用既有風格（簡體中文），使用者看得到的文字用繁體中文
- UserDefaults key：`salaryConfig`（JSON 編碼的 `SalaryConfig`）；薪資資料不離開本機
- 預設值：月薪 0、幣別 `NT$`、09:00–18:00、午休 12:00–13:00 開啟、週一到週五、小數 2 位、顯示「今天」、不隱藏金額
- 沒加這個小工具的使用者不能有任何變化：`SalaryTicker` 只在小工具顯示時跑，改薪資設定不觸發重排

## Review Focus

1. **跨午夜與跨月**：下班後一直開著到隔天 00:00，「本月」要在 12/1 00:00 歸零，「今天」也要歸零，不能顯示到 09:00 才變 → Task 1 測試 `nextBoundaryIncludesMidnight`，Task 3 的 ticker 照 `nextBoundary` 排程
2. **設定填不合理的值**：下班早於上班、上班日全取消、月薪 0，都應該顯示 `NT$0`，不能崩潰、不能出現 NaN 或負數 → Task 1 測試 `badConfigIsZero`
3. **睡眠喚醒、計時器延遲觸發**：金額一律由 `Date()` 重算，不靠累加；喚醒後第一個 tick 就要正確 → Task 1 的計算全都是時間的純函式，Task 3 驗證步驟
4. **改月薪、幣別、小數位數**：估寬要跟著變並重排一次；只是數字跳動或切換今天／本月時不重排 → Task 2 測試 `salaryWidthFollowsSalaryDigits`、`needsRelayoutSalary`
5. **隱藏金額**：條上、懸停提示都不能露出數字 → Task 3 驗證步驟

---

## 檔案結構

| 檔案 | 責任 |
|---|---|
| Create `Sources/SalaryMath.swift` | 純邏輯：`SalaryConfig`、`SalaryMath`（工作日、今天、本月、下一個邊界、格式化、估寬樣本字串） |
| Modify `scripts/test-widgets.sh` | 編譯清單加入 `Sources/SalaryMath.swift` |
| Modify `scripts/tests/widgets/main.swift` | 新測試 |
| Modify `Sources/TaskbarWidgets.swift` | `Kind.salary`、估寬分支、`Change.salary` |
| Modify `Sources/Preferences.swift` | `salary: SalaryConfig` 存取 |
| Modify `Sources/TaskbarWidgetViews.swift` | `SalaryTicker`、`SalaryWidgetView`、`isVisible`／`baseWidth`／分派／右鍵選單 |
| Modify `Sources/TabBarController.swift` | 重排訂閱多一路 `.salary`；`pressWidget` 的 `.salary` 分支 |
| Modify `Sources/SettingsWindow.swift` | 清單名稱、圖示、新增按鈕；薪資設定欄位 |
| Modify `README.md` | 「工作列小工具」那列加上薪水累積器 |

---

### Task 0: 開分支

- [ ] **Step 1:** `git switch -c feature/salary-widget`（設計文件和這份計畫已在 main 上，跟著帶過來）

---

### Task 1: 薪資計算純邏輯

**Files:**
- Create: `Sources/SalaryMath.swift`
- Modify: `scripts/test-widgets.sh`（swiftc 的檔案清單加 `Sources/SalaryMath.swift`）
- Test: `scripts/tests/widgets/main.swift`

**Interfaces:**
- Produces:
  ```swift
  struct SalaryConfig: Codable, Equatable {
      var monthlySalary: Int = 0
      var currency: String = "NT$"
      var startMinute: Int = 9 * 60      // 当天第几分钟
      var endMinute: Int = 18 * 60
      var lunchEnabled: Bool = true
      var lunchStartMinute: Int = 12 * 60
      var lunchEndMinute: Int = 13 * 60
      var workdays: Set<Int> = [2, 3, 4, 5, 6]   // Calendar 的 weekday：1 = 周日
      var fractionDigits: Int = 2                  // 0 或 2
      var showMonth: Bool = false
      var hideAmount: Bool = false
  }
  enum SalaryMath {
      static func monthWorkdays(_ c: SalaryConfig, containing date: Date, calendar: Calendar) -> Int
      static func earnedToday(_ c: SalaryConfig, at date: Date, calendar: Calendar) -> Double
      static func earnedMonth(_ c: SalaryConfig, at date: Date, calendar: Calendar) -> Double
      static func isAccruing(_ c: SalaryConfig, at date: Date, calendar: Calendar) -> Bool
      /// 不在累积时，下一次金额会变的时刻：午休结束、下一个上班日的上班时间、下一个午夜，取最早
      static func nextBoundary(_ c: SalaryConfig, after date: Date, calendar: Calendar) -> Date
      static func format(_ amount: Double, _ c: SalaryConfig) -> String
      /// 估宽用的最长字串：「本月 」+ format(月薪)
      static func widthSample(_ c: SalaryConfig) -> String
  }
  ```
  `SalaryConfig` 的解碼要容忍缺欄位（之後加欄位時舊資料不能整份作廢）：自訂 `init(from:)`，每個欄位用 `decodeIfPresent` 搭配預設值。

- [ ] **Step 1: 寫失敗的測試**（加在 `main.swift` 結尾的總結之前）

  測試共用：`var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Taipei")!`，`func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date` 用 `cal.date(from:)` 組出時間。`var c = SalaryConfig(); c.monthlySalary = 42000`。
  2026 年 11 月有 21 個週一到週五，11/1 是週日；12 月有 23 個。11 月的日薪 2000，扣掉午休每天有效 8 小時。

  ```swift
  check(SalaryMath.monthWorkdays(c, containing: at(2026,11,15,10,0), calendar: cal) == 21, "monthWorkdaysNov")
  check(SalaryMath.monthWorkdays(c, containing: at(2026,12,1,10,0), calendar: cal) == 23, "monthWorkdaysDec")
  // todayMorning / todayLunchPaused / todayAfterLunch / todayAfterWork
  check(abs(SalaryMath.earnedToday(c, at: at(2026,11,30,10,0), calendar: cal) - 250) < 0.001, "todayMorning")
  check(abs(SalaryMath.earnedToday(c, at: at(2026,11,30,12,30), calendar: cal) - 750) < 0.001, "todayLunchPaused")
  check(abs(SalaryMath.earnedToday(c, at: at(2026,11,30,13,30), calendar: cal) - 875) < 0.001, "todayAfterLunch")
  check(abs(SalaryMath.earnedToday(c, at: at(2026,11,30,19,0), calendar: cal) - 2000) < 0.001, "todayAfterWork")
  check(SalaryMath.earnedToday(c, at: at(2026,11,30,8,0), calendar: cal) == 0, "todayBeforeWork")
  check(SalaryMath.earnedToday(c, at: at(2026,11,29,14,0), calendar: cal) == 0, "todayWeekendZero")
  // 本月：11/2–11/27 共 20 个上班日 × 2000 + 今天
  check(abs(SalaryMath.earnedMonth(c, at: at(2026,11,30,10,0), calendar: cal) - 40250) < 0.001, "monthMidDay")
  check(abs(SalaryMath.earnedMonth(c, at: at(2026,11,30,19,0), calendar: cal) - 42000) < 0.001, "monthEndsAtSalary")
  check(SalaryMath.earnedMonth(c, at: at(2026,12,1,0,30), calendar: cal) == 0, "monthResetsAtMidnight")
  // 关掉午休：9 小时有效，13:30 = 4.5 小时
  do { var n = c; n.lunchEnabled = false
       check(abs(SalaryMath.earnedToday(n, at: at(2026,11,30,13,30), calendar: cal) - 1000) < 0.001, "noLunch") }
  // 午休结束早于开始 → 当作没有午休
  do { var n = c; n.lunchStartMinute = 13*60; n.lunchEndMinute = 12*60
       check(abs(SalaryMath.earnedToday(n, at: at(2026,11,30,13,30), calendar: cal) - 1000) < 0.001, "invertedLunchIgnored") }
  // badConfigIsZero：下班早于上班、没有上班日、月薪 0
  do { var a = c; a.endMinute = 8*60; var b = c; b.workdays = []; var z = c; z.monthlySalary = 0
       let t = at(2026,11,30,13,30)
       check([a, b, z].allSatisfy { SalaryMath.earnedToday($0, at: t, calendar: cal) == 0
                                    && SalaryMath.earnedMonth($0, at: t, calendar: cal) == 0 }, "badConfigIsZero") }
  check(SalaryMath.isAccruing(c, at: at(2026,11,30,10,0), calendar: cal), "accruingMorning")
  check(!SalaryMath.isAccruing(c, at: at(2026,11,30,12,30), calendar: cal), "notAccruingLunch")
  check(SalaryMath.nextBoundary(c, after: at(2026,11,30,12,30), calendar: cal) == at(2026,11,30,13,0), "nextBoundaryLunchEnd")
  check(SalaryMath.nextBoundary(c, after: at(2026,11,30,8,0), calendar: cal) == at(2026,11,30,9,0), "nextBoundaryStart")
  check(SalaryMath.nextBoundary(c, after: at(2026,11,30,19,0), calendar: cal) == at(2026,12,1,0,0), "nextBoundaryIncludesMidnight")
  check(SalaryMath.nextBoundary(c, after: at(2026,11,28,1,0), calendar: cal) == at(2026,11,29,0,0), "nextBoundaryWeekendMidnight")
  // 格式化：千分位、小数无条件舍去（不显示还没赚到的钱）、隐藏
  check(SalaryMath.format(1284.379, c) == "NT$1,284.37", "formatTwoDigits")
  do { var n = c; n.fractionDigits = 0; check(SalaryMath.format(1284.9, n) == "NT$1,284", "formatZeroDigits") }
  do { var n = c; n.hideAmount = true; check(SalaryMath.format(1284.37, n) == "NT$•••", "formatHidden") }
  check(SalaryMath.widthSample(c) == "本月 NT$42,000.00", "widthSample")
  // 旧资料缺栏位也能解
  do { let d = try? JSONDecoder().decode(SalaryConfig.self, from: Data(#"{"monthlySalary":50000}"#.utf8))
       check(d?.monthlySalary == 50000 && d?.currency == "NT$" && d?.workdays == [2,3,4,5,6], "decodeMissingFields") }
  ```

- [ ] **Step 2: 跑測試確認失敗**

  Run: `./scripts/test-widgets.sh`
  Expected: 編譯失敗，訊息是 `cannot find 'SalaryConfig' in scope`

- [ ] **Step 3: 實作 `Sources/SalaryMath.swift`**

  - 「今天的有效秒數」= [上班, 下班] 長度，減去它跟午休的交集；午休只有在 `lunchEnabled && lunchStart < lunchEnd` 時才算。有效秒數 ≤ 0 或月薪 ≤ 0，就一律回傳 0
  - 已工作秒數做法相同，只是把區間截到「現在」為止
  - 時刻用 `calendar.startOfDay(for:)` 加上分鐘數組出來，不要自己用 86400 秒去推算
  - `earnedMonth` = 日薪 × 本月 1 日到昨天之間的上班日數 + `earnedToday`
  - `format`：`NumberFormatter`，`locale = en_US_POSIX`、`numberStyle = .decimal`、`usesGroupingSeparator = true`、`groupingSeparator = ","`、`roundingMode = .down`，小數位數的最小值和最大值都設成 `fractionDigits`
  - `nextBoundary`：取「今天剩下的上班、午休開始、午休結束、下班時刻中，大於 `date` 的最早一個」和「下一個午夜」兩者中較早的那個。非上班日只看午夜

- [ ] **Step 4: 跑測試確認通過**

  Run: `./scripts/test-widgets.sh`
  Expected: 全部 `PASS`，沒有 `FAIL`

- [ ] **Step 5: Commit**

  ```bash
  git add Sources/SalaryMath.swift scripts/test-widgets.sh scripts/tests/widgets/main.swift
  git commit -m "feat: 薪水累積器的計算邏輯"
  ```

---

### Task 2: 接進小工具模型與偏好

**Files:**
- Modify: `Sources/TaskbarWidgets.swift`（`Kind`、`TaskbarWidgetMetrics.width`、`Change`、`needsRelayout`）
- Modify: `Sources/Preferences.swift`（`Key.salaryConfig`、`@Published var salary`、載入）
- Modify: `Sources/TabBarController.swift:502`（`Merge4` → `Merge5`）
- Test: `scripts/tests/widgets/main.swift`

**Interfaces:**
- Consumes: `SalaryMath.widthSample(_:)`（Task 1）
- Produces:
  - `TaskbarWidget.Kind.salary`
  - `TaskbarWidgetMetrics.width(..., salaryTextWidth: CGFloat? = nil)`：在現有參數後面多一個參數。`.salary` 的寬度：標籤樣式為 `16 + (barBaseHeight * 0.5).rounded() + 6 + ceil(salaryTextWidth ?? 120)`；只顯示圖示時為 `barBaseHeight`
  - `TaskbarWidgetList.Change.salary`；`needsRelayout(.salary)` = 清單裡有 `.salary`
  - `Preferences.shared.salary: SalaryConfig`，`didSet` 時 JSON 寫入 `salaryConfig`

- [ ] **Step 1: 寫失敗的測試**

  ```swift
  // salaryWidthFollowsSalaryDigits
  do { func sw(_ t: CGFloat) -> CGFloat { TaskbarWidgetMetrics.width(.salary, iconOnly: false, barBaseHeight: 42,
                                                                     folderName: nil, salaryTextWidth: t) }
       check(sw(120) - sw(80) == 40, "salaryWidthFollowsSalaryDigits")
       check(TaskbarWidgetMetrics.width(.salary, iconOnly: true, barBaseHeight: 42, folderName: nil) == 42, "salaryIconOnlyWidth") }
  // needsRelayoutSalary
  check(TaskbarWidgetList.needsRelayout(for: .salary, widgets: [w(.salary, .afterBar)]), "needsRelayoutSalary")
  check(!TaskbarWidgetList.needsRelayout(for: .salary, widgets: [w(.nowPlaying, .afterBar)]), "noRelayoutWithoutSalary")
  check(!TaskbarWidgetList.canAdd(.salary, to: [w(.salary, .afterBar)]), "salaryOnlyOnce")
  ```

- [ ] **Step 2: 跑測試確認失敗**

  Run: `./scripts/test-widgets.sh`
  Expected: 編譯失敗，訊息是 `type 'TaskbarWidget.Kind' has no member 'salary'`

- [ ] **Step 3: 實作**：在 `Kind` 加上 `case salary`，`width` 補上 `.salary` 分支和新參數，`Change` 加上 `.salary`，`needsRelayout` 補上分支

- [ ] **Step 4: 跑測試確認通過**

  Run: `./scripts/test-widgets.sh`
  Expected: 全部 `PASS`

- [ ] **Step 5: 偏好與重排訂閱**
  - `Preferences`：`@Published var salary = SalaryConfig()`，載入方式比照 `taskbarWidgets`，用 `d.data(forKey:)` 加 `JSONDecoder`
  - `TabBarController` 第 502 行改成 `Publishers.Merge5`，第五路是 `prefs.$salary.map(SalaryMath.widthSample).removeDuplicates().dropFirst().map { _ in TaskbarWidgetList.Change.salary }`。切換今天／本月和隱藏金額不會改變 `widthSample`，所以不會觸發重排

- [ ] **Step 6: 編譯檢查**

  Run: `./build.sh`
  Expected: 編譯成功。現有各個 `switch widget.kind` 若有沒涵蓋的 case，會報 `switch must be exhaustive`；先在那些地方補上 `.salary` 的暫時分支（`isVisible` 回 `true`、`pressWidget` 先 `break`、`TaskbarWidgetContent` 先畫 `EmptyView()`、設定頁名稱寫「薪水累積器」、圖示用 `dollarsign.circle`），Task 3 再換成正式內容

- [ ] **Step 7: Commit**

  ```bash
  git add Sources/TaskbarWidgets.swift Sources/Preferences.swift Sources/TabBarController.swift Sources/TaskbarWidgetViews.swift Sources/SettingsWindow.swift scripts/tests/widgets/main.swift
  git commit -m "feat: 薪水累積器接進小工具模型與偏好"
  ```

---

### Task 3: 條上的畫面、計時、點擊與右鍵

**Files:**
- Modify: `Sources/TaskbarWidgetViews.swift`
- Modify: `Sources/TabBarController.swift`（`pressWidget`）

**Interfaces:**
- Consumes: `SalaryMath.*`（Task 1）、`Preferences.shared.salary`、`Kind.salary`、`width(..., salaryTextWidth:)`（Task 2）
- Produces:
  - `@MainActor final class SalaryTicker: ObservableObject { static let shared; @Published private(set) var now: Date; func retain(); func release() }`。retain 計數從 0 變 1 時開始排程，降回 0 時停止。排程方式：`isAccruing` 時每秒 tick 一次，否則在 `nextBoundary` 只觸發一次 `Timer`。每次 tick 都把 `now` 設成 `Date()` 再重新排程。另外監聽 `NSWorkspace.didWakeNotification` 和 `prefs.$salary`，收到時立刻 tick
  - `struct SalaryWidgetView: View`（`catalog`、`prefs`）

- [ ] **Step 1: `TaskbarWidgets.baseWidth`** 的 `.salary` 傳入 `salaryTextWidth: labelWidth(SalaryMath.widthSample(prefs.salary))`。`labelWidth` 量的是 12pt medium 字型；如果金額改用別的字級，要同步改這裡量寬的字型

- [ ] **Step 2: `SalaryWidgetView`**
  - 標籤樣式：`💰` 圖示（`dollarsign.circle.fill`，大小和資料夾圖示一樣是 0.5 個條高）、間距 6、金額。金額用 `.system(size: TTLayout.font(12), weight: .medium).monospacedDigit()`，靠右對齊並截斷
  - 「本月」模式下金額前面加 `本月 `，用 `.secondary` 的 10pt 字
  - 只顯示圖示樣式時只畫圖示
  - 外層掛 `.widgetHover(catalog)`；`onAppear` 呼叫 `SalaryTicker.shared.retain()`，`onDisappear` 呼叫 `release()`
  - `.help`：隱藏金額時顯示「薪水累積器　按一下切換今天／本月」；沒隱藏時顯示「今天 NT$… 　本月 NT$…　按一下切換」
  - 月薪是 0 時顯示「設定月薪」，按一下照樣切換；提示文字改成「在右鍵選單的『薪資設定…』填入月薪」
  - `TaskbarWidgetContent` 的 `.salary` 分支換成 `SalaryWidgetView`

- [ ] **Step 3: 點擊**：`TabBarController.pressWidget` 的 `.salary` 分支改成 `prefs.salary.showMonth.toggle()`

- [ ] **Step 4: 右鍵**：在 `TaskbarWidgetMenu.items` 開頭，若種類是 `.salary`，就加入 `TaskbarMenuItem(title: "隱藏金額", checked: prefs.salary.hideAmount) { toggle }`、`TaskbarMenuItem(title: "薪資設定…", symbol: "dollarsign.circle") { SettingsWindowController.shared.show(page: .dock) }`，後面接 `.separator`。`TaskbarMenuItem` 若沒有同時帶 `checked` 和 action 的初始化器，就沿用「移到」子選單的寫法

- [ ] **Step 5: 編譯並手動驗證**

  Run: `./scripts/test-widgets.sh && ./build.sh && open Xtopbar.app`
  Expected 與手動檢查：
  - 在設定裡加入薪水累積器、月薪填 42000：上班時段數字每秒跳，膠囊寬度不變
  - 點一下切到「本月 NT$…」，再點一下切回來
  - 右鍵「隱藏金額」：條上顯示 `NT$•••`，懸停提示也不顯示數字
  - 把系統時間調到午休或下班後（或把上班時間改到現在之後）：數字停住，活動監視器裡 Xtopbar 的 CPU 不會每秒跳
  - 讓電腦睡眠再喚醒：第一個 tick 的數字就正確
  - 介面縮放 80% 和 130% 各點一次，命中範圍要和畫面對齊

- [ ] **Step 6: Commit**

  ```bash
  git add Sources/TaskbarWidgetViews.swift Sources/TabBarController.swift
  git commit -m "feat: 薪水累積器小工具畫面、點擊切換與右鍵選單"
  ```

---

### Task 4: 設定欄位與 README

**Files:**
- Modify: `Sources/SettingsWindow.swift`（`TaskbarWidgetsSection`）
- Modify: `README.md`（「工作列小工具」那列）

**Interfaces:**
- Consumes: `Preferences.shared.salary`、`Kind.salary`

- [ ] **Step 1: 新增按鈕**：在「新增小工具」選單的「CPU 與記憶體」後面加上 `addButton("薪水累積器", .salary)`；說明文字也補上薪水累積器

- [ ] **Step 2: 薪資欄位**：清單裡有 `.salary` 時，在清單下方加一組 `DisclosureGroup("薪資設定")`，預設展開，內容如下：
  - 月薪：`TextField`，數字格式，限制 ≥ 0
  - 幣別：`TextField`，最多 4 個字
  - 上班、下班：`DatePicker(.hourAndMinute)`，綁定到「分鐘數 ↔ 當天的 `Date`」
  - 午休：`Toggle`；開啟時多出開始、結束兩個 `DatePicker`
  - 上班日：一排七個切換鈕，順序為「一 二 三 四 五 六 日」，對應 weekday 2…7、1
  - 小數位數：`Picker`，選項為「整數」（0）和「兩位」（2）
  - 下班不晚於上班時，在欄位下方用橘色小字顯示「下班時間要晚於上班時間」（計算邏輯已經會回傳 0，這裡只負責提示）
  - 說明文字：「日薪 = 月薪 ÷ 這個月的上班天數；午休不累積。薪資只存在這台 Mac。」

- [ ] **Step 3: README**：在「工作列小工具」那列的種類清單中，接在 CPU 後面加上：「**薪水累積器**（填好月薪與上下班時間，上班時段即時顯示今天已賺，點一下切換本月累計；日薪按當月實際上班天數換算，午休不累積；右鍵可隱藏金額）」

- [ ] **Step 4: 編譯並手動驗證**

  Run: `./build.sh && open Xtopbar.app`
  Expected 與手動檢查：
  - 改月薪（例如 42000 → 150000）：條寬跟著變一次，之後不再抖動
  - 改上下班時間，數字立刻反映
  - 取消所有上班日：顯示 `NT$0`
  - 下班設得比上班早：出現橘色提示，條上顯示 `NT$0`

- [ ] **Step 5: Commit**

  ```bash
  git add Sources/SettingsWindow.swift README.md
  git commit -m "feat: 薪水累積器設定欄位；README"
  ```
