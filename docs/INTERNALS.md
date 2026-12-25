# Xtopbar 實作細節（開發筆記）

README 只講使用者看得見的東西，這一份放工程內幕：視窗列舉方案、AX 的坑、簽名機制、動畫參數。改程式碼前先看這裡。

## 目錄結構

```
Sources/
  App.swift                  @main + Settings 場景（無主視窗）
  AppDelegate.swift          accessory 策略、啟動、選單列、除錯引數
  Preferences.swift          全域偏好（UserDefaults 的唯一入口）
  AppCatalog.swift           固定項 + 執行中 App 採集 / 分類 / 排序 / 啟用 / 啟動 / 固定
  AppCategory.swift          分類關鍵詞表（啟發式，僅決定排序）
  XtopbarIcon.swift           狀態列 template 圖示的程式化繪製
  StatusItemController.swift 選單列圖示 + 下拉選單
  SettingsWindow.swift       設定視窗（NSWindow + SwiftUI Form）
  Look.swift                 一套長相：元件排列、整條與各元件的選項、範本（純邏輯，可離線測）
  LookLayout.swift           元件怎麼分塊、把手放哪、放不下收誰、拖曳改排列的規則（純邏輯，可離線測）
  LookMetrics.swift          長相 → 尺寸：畫面和估寬都讀這一份（純邏輯，可離線測）
  LookLibrary.swift          存起來的每一套長相 + 復原 / 重做（純邏輯，可離線測）
  LookMigration.swift        舊設定 → 長相（純邏輯，可離線測）
  LiveLook.swift             拖滑桿 / 拖把手期間的臨時長相
  ContentLibrary.swift       存起來的每一套內容（固定項、資料夾、隱藏的 App；純邏輯，可離線測）
  LookSettingsPage.swift     設定 → 長相：名稱列、元件盒、⌘Z
  LookOptionForms.swift      長相頁下半部的選項
  LookPreview.swift          長相頁的大預覽：點選、拖曳、為什麼看不見
  ContentSettingsPage.swift  設定 → 內容
  SavedSetBar.swift          長相頁和內容頁共用的那一排名稱
  TaskbarWidgetViews.swift   小工具：現況、估寬、畫面、右鍵選單
  ClockText.swift            時鐘的字、寬度樣本、下一個整分（純邏輯，可離線測）
  BarDemo.swift              示範內容：預覽和排版基準共用
  LookSelfTest.swift         --test-look-storage 的整合測試
  LaunchAtLogin.swift        SMAppService 開機自啟封裝
  GlassEffect.swift          液態玻璃 / 毛玻璃 / 純色三種背景
  ScreenCaptureEngine.swift  SC 列舉 + 抓圖 + 快取 + 預熱；AX 視窗集合配對
  WindowBridge.swift         AX 視窗聚焦（下標優先，標題/幾何回退）
  TabBarView.swift           SwiftUI 標籤條 + 開始 / 搜尋圓鈕 + 玻璃藥丸 + 命中區域上報 + 右鍵選單
  BrowserProfiles.swift      Chromium 系瀏覽器設定檔：讀 Local State 列出設定檔，--profile-directory 開新視窗
  TabBarController.swift     面板定位（DockGeometry）、自動隱藏、熱點喚出、預覽排程、預熱、開始選單開關
  ScreenBars.swift           多螢幕：TabBarFleet（每塊螢幕一條）+ 視窗歸屬螢幕的純邏輯（ScreenAssign / ScreenScope / ScreenRegion）
  AppLibrary.swift           已安裝 App 索引（掃 Applications 目錄）+ 搜尋
  StartMenuController.swift  開始選單浮層（定位 / key 視窗 / 鍵盤與點外面收起）
  StartMenuView.swift        開始選單檢視（搜尋 / 已固定 / 最近使用 / 所有應用 A–Z）
  SystemDock.swift           隱藏 / 還原系統 Dock（defaults + killall Dock）
  WindowPresence.swift       哪些執行中的 App 沒有視窗（「只顯示有視窗的 App」）
  PreviewController.swift    視窗預覽浮層（模型 + 檢視 + 面板 + 點選切視窗）
  PreviewPolicy.swift        視窗預覽模式：懸停彈不彈的判斷 + 舊開關搬遷（純邏輯，可離線測）
  MissionControlDetection.swift 指揮中心開沒開的判斷（純邏輯，可離線測）
  UsableArea.swift           條能用的區域：Dock 自動隱藏時不扣它的位子（純邏輯，可離線測）
  PlayerMenuMatch.swift      在播放器選單列裡認出播放 / 下一首 / 上一首（靠快捷鍵，純邏輯，可離線測）
  PlayerControl.swift        用 AX 按指定播放器的播放選單；沒授權 / 認不出才退回媒體鍵
  WindowSwitcher.swift       ⌥Tab 視窗切換器（取窗口 + 格狀排版 + 檢視 + 會話控制）
  WindowSwitcherTap.swift    ⌥Tab 鍵盤鉤子（CGEventTap，會話中接管整個鍵盤）
  FloatingPanel.swift        懸浮面板 + 視窗層命中測試 + 除錯日誌
  PinchRecognizer.swift      四／五指捏合辨識 + 多點觸控幀過濾（純邏輯，可離線測；移植自 Lunchnpai）
  MultitouchSupport.h        私有 MultitouchSupport 的 C 型別（MTTouch 佈局），build.sh 以 -import-objc-header 帶入
  MultitouchBridge.swift     dlopen 私有 MultitouchSupport，逐幀把觸點交到主執行緒
  PinchAction.swift          捏合打開什麼 + 舊值搬遷（純邏輯，可離線測）
  PinchGesture.swift         捏合手勢接線：偏好、動作（開始選單 / 搜尋頁 / 所有應用 / 表情）、看門狗、切桌面保險
  Updater.swift              線上更新（檢查 GitHub Releases + 下載替換自身）
Resources/Info.plist
scripts/make-signing-identity.sh   自簽名憑證
scripts/make-icons.swift           App 圖示生成（→ .icns）
scripts/make-release.sh            打包 + 發布 GitHub Release
build.sh
docs/INTERNALS.md                  ← 本檔案
docs/RELEASING.md                  發布流程 / 線上更新怎麼用
```

## 分類：這是啟發式，不是系統定義

`Sources/AppCategory.swift` 裡是一張**手寫關鍵詞表**（瀏覽器 / 終端 / 媒體 / 開發 / 通訊 / 文件 / 工具 / 其他），拿 App 名稱 + Bundle ID 做 `contains` 匹配，順序即優先順序。

macOS **沒有**提供任何"App 分類"的公開 API —— 這個分組完全是為了排序穩定而自造的，不是系統語義。

**目前條上已不按分類排序**：執行中的 App 統一一組、按開啟時間（`NSRunningApplication.launchDate`）從左到右排，新開的接在最右邊；使用者拖曳排過的（`Preferences.runningOrder`）排在前面按排好的先後，App 結束時從清單剔掉。分類仍會算出來寫進 `AppEntry.category`，但不影響順序和介面。早先按"分類邊界畫深線、組內畫淡線"來暗示分組，實測大多數 App 落到「其他」，後半條幾乎沒有線，看起來像壞了，所以後來分隔線統一成一種深線；現在只剩 Liquid Glass 外觀，標籤之間**不畫分隔線**，只留 4pt 間距。

### 拖曳排序

主面板的點擊也是兩段式（`FloatingPanel.onPress` / `onDrag` / `onRelease` → `AppCatalog.handlePress` / `handleDrag` / `handleRelease`）：按下只記住標籤，**放開才切 App**；按住移動超過 4pt 就轉成拖曳排序，放開時不再算點擊。開始按鈕仍在按下時開關。

- 開拖那一刻把**同組**標籤的位置拍快照（`TabDrag`），之後落點全按快照算。拖曳中標籤帶著 `.offset`，即時上報的 `tabFrames` 會跟著動，拿它算落點會自己追自己
- 落點 = 被拖標籤的**前沿**（往右看右邊沿、往左看左邊沿）越過了幾個鄰居的中線。不能拿中心比：位移夾在組兩端之內，寬標籤拖到頭中心也過不了窄標籤的中線，永遠到不了末位。`--test-pins` 會跑幾組樣例寫進日誌
- 被拖的標籤跟手（不加動畫），夾在組的兩端之內；同組其它標籤用 `.offset` 讓出一格（= 被拖標籤寬度 + 到鄰居的間隙）
- 放開：固定組改 `dockPins`，執行中組改 `runningOrder`，在同一個 `withAnimation` 裡撤位移 + 重排；讓位和落位共用一條彈簧（`TabDrag.settle`），布局位移和 offset 歸零同步走，被讓位的標籤才不會抖
- 拖曳期間暫停重採（`refresh`）、不彈預覽、不亮懸停底，條也不自動隱藏（指針拖出條外也一樣）
- 只在組內排，不跨組（跨組 = 固定 / 取消固定，交給右鍵選單）

## 權限為什麼這麼關鍵

**輔助使用權限是視窗列表準不準的關鍵。** 沒有它時只能靠視窗伺服器（`CGWindowList`）的啟發式猜，猜出來的就是"抖店工作臺 2 個真視窗顯示成 4 個"這類幽靈視窗；多視窗 App 點選縮圖也只會把 App 拉到前景，表現為"點哪個都回到第一個視窗"。

所以啟動後 1 秒會自動彈一次系統授權請求，簽名固定後授權一次就長期有效。

## 外觀：液態玻璃的實作

| 材質 | 實作 | 說明 |
|---|---|---|
| **液態玻璃**（預設） | `NSGlassEffectView` | 系統原生 Liquid Glass。**自動跟隨外觀（淺色/深色）和「降低透明度」「增強對比度」等輔助使用開關**，不需要自己適配 |
| 毛玻璃 | `NSVisualEffectView`（`.hudWindow`） | 經典 HUD 材質 |
| 純色 | `CALayer` + 視窗背景色 | 不透明，最省 GPU |

實測確認玻璃**確實在取樣視窗背後**：把面板壓到黑色視窗上，面板底色同步變暗並透出模糊內容（`NSGlassEffectView` 走的是 behind-window 混合）。

背景顏色三種材質各有做法（`BackdropView.applyTint`）：液態玻璃用 `tintColor`，毛玻璃上面疊一層，純色跟底色混；濃淡都由顏色的透明度決定。純色層存的是算好的 `CGColor`，不會自己跟深淺色，`viewDidChangeEffectiveAppearance` 要重算。

設定頁的預覽畫在一般視窗裡：液態玻璃本來就會透出同一扇視窗裡墊在底下的圖，毛玻璃要改成 `.withinWindow`（環境值 `isLookPreview`）。

只支援 macOS 26 以上（`LSMinimumSystemVersion` 與編譯目標都是 26.0），程式裡不再有舊系統的替代畫法。

## 圖示

| 圖示 | 形狀 | 生成方式 |
|---|---|---|
| 狀態列 | 一條膠囊（懸浮欄）+ 三個圓點（App） | 執行時用 `NSBezierPath` 畫，`isTemplate = true`，系統按選單列配色自動上色 |
| App | 藍紫漸變圓角方形 + 白色頂欄 + 三個標籤塊 | `scripts/make-icons.swift` 程式化生成 1024 PNG → `iconutil` 打成 `.icns`，`build.sh` 自動執行 |

狀態列圖示試過的形態：「橫條 + 三個方塊」→ 像床；「螢幕外框 + 頂欄」→ 像資料夾；「膠囊 + 三個豎片」→ 像梳子；「膠囊 + 雙箭頭」→ 兩個箭頭黏成菱形。圓點比方塊輕，是這幾個裡最經得起 18pt 縮放的。

## 簽名：為什麼不能再用 ad-hoc

ad-hoc 簽名（`codesign --sign -`）的指定要求裡帶的是**這次建置的 cdhash**，每次重編譯雜湊都變，macOS 就當成另一個 App —— 螢幕錄製和輔助使用授權全部失效，這就是"每次更新都要重新授權"的原因。

`scripts/make-signing-identity.sh` 生成一張自簽名程式碼簽名憑證（首次建置自動建立）放進獨立 keychain，`build.sh` 用它簽名。指定要求變成：

```
designated => identifier "com.buzzzzzboy.xtopbar" and certificate root = H"58d0e1e7…"
```

憑證不變 → 雜湊不變 → 授權一直有效。兩個容易踩的細節：

- 憑證是 `CSSMERR_TP_NOT_TRUSTED`（沒加進信任鏈），所以檢測身份**不能帶 `-v`** —— `security find-identity -v` 只列受信任的身份，會誤判成"沒有身份"而退回 ad-hoc。codesign 簽名本身不需要憑證受信，TCC 記的也只是 DR 裡的憑證雜湊
- 憑證放獨立 keychain 而不是 login keychain，配合 `security set-key-partition-list -S apple-tool:,apple:,codesign:`，codesign 呼叫不會彈鑰匙圈授權對話方塊，可以無人值守建置

從 ad-hoc 換到自簽名身份後**需要重新授權一次**（舊 TCC 記錄綁在舊 cdhash 上），之後重建都不用再授權。

## 實作要點

**1. 面板** — `FloatingPanel: NSPanel`
- `styleMask: [.borderless, .nonactivatingPanel]`：無邊框、點選不搶焦點
- `level = .statusBar`：浮在所有普通視窗之上
- `collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]`：所有空間可見，含全螢幕 App
- App 以 `LSUIElement = true` + `.accessory` 執行：不進 Dock、不進 Cmd+Tab

**2. 點選命中** — 不走 SwiftUI 手勢
SwiftUI 的 tap 手勢在非啟用懸浮窗裡命中不穩定。所以：
- `AppTab` 用 `GeometryReader` + `PreferenceKey` 把每個標籤的 frame 上報給 `AppCatalog.tabFrames`
- `FloatingPanel.sendEvent(_:)` 攔截 `leftMouseDown`，把 AppKit 視窗座標（原點左下）翻轉成檢視座標（原點左上），命中標籤則直接觸發切換，並吞掉配對的 `mouseUp`

**3. 切換 App** — LaunchServices 路徑
macOS 14+ 下，非啟用 App 呼叫 `NSRunningApplication.activate()` 會被系統接受但靜默忽略（返回 `true` 卻不生效）。

可靠做法是走和"點選 Dock 圖示"同一條 LaunchServices 通道：

```swift
let config = NSWorkspace.OpenConfiguration()
config.activates = true
config.promptsUserIfNeeded = false
NSWorkspace.shared.openApplication(at: app.bundleURL!, configuration: config) { _, error in
    if error != nil { forceActivate(app) }   // 兜底：AX frontmost + activate()
}
```

對已在執行的 App，這個呼叫只會把它帶到前景，不會重啟。

**4. 重新整理** — `NSWorkspace` 的 launch / terminate / activate / hide 通知 + 1.2s 兜底輪詢；列表簽名不變則不觸發重繪。

**5. 自動隱藏** — 10Hz 輪詢 `NSEvent.mouseLocation`（不需要任何權限，讀滑鼠位置極廉價）：

```swift
let inHot = hotZone.contains(NSEvent.mouseLocation)   // 頂部中央喚醒區
if inHot || inPanel || inPreview { lastInteraction = now; if !isRevealed { reveal() } }
else if isRevealed, hideDelay > 0, now.timeIntervalSince(lastInteraction) > hideDelay { hide() }
```

隱藏用 `orderOut` 而不是僅把 alpha 設成 0，這樣視窗徹底離開合成器，不佔任何資源也不參與滑鼠命中。

**離場時 `orderOut` 必須在復位 `alphaValue` 之前**：反過來的話，視窗還在螢幕上的那一幀會帶著 `alpha = 1` 被畫出來 —— 主面板和預覽面板各閃一下，就是"消失時閃兩次"的來源。

喚醒區的上邊界要**故意越過螢幕頂部 2pt**：滑鼠貼到最上面時 `mouseLocation.y` 正好等於 `screen.frame.maxY`，而 `NSRect.contains` 是半開區間，不越過就會漏判（這個 bug 實測會出現"頂到最上面反而不出來"）。

**5b. 多螢幕：熱區錨在哪塊螢幕（`ScreenPick`）**

熱區與"預設停靠位"用哪塊螢幕，由 `Preferences.hotZoneScreen` 決定：`.menuBar`（預設，帶選單列的系統主螢幕）/ `.notch`（內建螢幕，有劉海那塊）/ `.followMouse`。選擇邏輯抽在 `ScreenPick` 裡（純下標運算，可離線測）：

- `.menuBar` → `screens[0]`。頂部喚出本來就貼在選單列上，而 `screens[0]` 原點恆為 `(0,0)`，就是系統意義上的主顯示器
- `.notch` → `notched.firstIndex(of: true) ?? 0`。劉海螢幕用 `NSScreen.auxiliaryTopLeftArea != nil`（macOS 12+）判定，這是唯一可靠的官方訊號；合蓋 / 純外接時沒有劉海螢幕，自動退化成 `screens[0]`
- `.followMouse` → 滑鼠所在螢幕，找不到就兜底 `screens[0]`

**這兩個概念在多螢幕下不是一回事**：接了外接螢幕並把外接螢幕設為主螢幕時，系統的"主顯示器"是外接螢幕（無劉海），而劉海在內建螢幕上。本機實測就是這樣：

```
[0] RV100 Q                (0,0,1920,1080)      無劉海  ← 系統主螢幕（帶選單列）
[1] Built-in Retina Display (-1470,124,1470,956) 有劉海  ← 頂部中點 x = -735
```

所以預設取 `.menuBar`（使用者說"主顯示器"時指的就是它），劉海螢幕要顯式選 —— 別替使用者猜。

> **不能用 `panel.screen`**：它是"面板當前停在哪個螢幕"，面板一旦停到別的螢幕，熱區就跟著搬過去 —— 表現為"只有那塊螢幕頂部能喚出，主螢幕徹底沒反應"。
>
> 同理不能用 `NSScreen.main`：它跟著"當前接收鍵盤事件的視窗"漂移，副螢幕上的 App 一啟用它就變成副螢幕。
>
> 所以熱區與預設停靠位都看 `anchorScreen`，收起後 `parkOnAnchorScreen()` 把面板 frame 挪回錨定螢幕，不留舊位置。
>
> （v2.6.0 以前還有「⌘Tab 叫出」：接管系統 ⌘Tab、在滑鼠位置彈出條。之後移除，系統 ⌘Tab 不再被攔截。）

**5b'. 多螢幕：每塊螢幕一條（`TabBarFleet`）**

「在所有螢幕上顯示」（`Preferences.allScreens`，預設開）開著且接了不止一塊螢幕時，`TabBarFleet` 給每塊螢幕建一條。**一條 = 一個完整的 `TabBarController` + 它自己的 `AppCatalog`**（自己的面板、預覽、開始選單、自動隱藏 / 不擋視窗 / 全螢幕讓位的計時器），各條只靠 `fixedDisplay`（顯示器編號 `CGDirectDisplayID`，插拔後下標會變、編號不變）認自己的螢幕，`anchorScreen` 直接回那塊螢幕，不走上面的 `ScreenPick`。關掉開關或只剩一塊螢幕時退回單條，行為和以前一模一樣。

全域只能有一份的東西收在 fleet 裡：

- **主條** `primary` 永遠在（單條模式下就是那一條；多螢幕時停在 `screens[0]`）。缺輔助使用權限時只由它提示一次（`isPrimary`），不會每條各彈一次
- **調度中心觀察者**只開一個，進出時通知每一條
- 狀態列選單：開始選單開在滑鼠所在螢幕的那條上，其它條上開著的先收掉；其餘動作發給所有條
- 螢幕插拔 / 改開關時 `layoutBars()` 增刪副條：被拆的那條 `shutdown()` 停計時器、移除觀察者、不播動畫地收掉面板 / 預覽 / 開始選單（淡出回呼裡 `self` 已經沒了，面板會留在螢幕上）

**App 分到哪條**：`WindowPresence` 本來就每 1.2s 用 AX 查一輪「誰有視窗」，順手把每扇真視窗的 frame 帶回來，按重疊面積最大的螢幕歸屬（`ScreenAssign`，跨兩塊螢幕的只算重疊多的那塊），得出 `screensByPID: [pid: Set<顯示器編號>]`。各條的 `AppCatalog.collect()` 用 `ScreenScope.admits` 過濾運行中的 App：

- 視窗落在這塊螢幕 → 上這條；兩塊螢幕都有視窗 → 兩條都有
- 不知道在哪（還沒查到 / 沒有視窗 / 所在螢幕剛拔掉）→ 只放主螢幕那條，免得哪條都找不到
- 固定項走同一套判定：視窗在哪塊螢幕就上哪條；沒在執行（`pid = 0`）/ 沒有視窗的落到「不知道在哪」，只放主螢幕那條，點得到、能啟動。拖動排序只在這條上那幾個固定項原本的位置裡換，不在這條上的原地不動
- 沒有輔助使用權限 → 量不出視窗在哪，每條都放全部

**同一個 App 出現在好幾條上**（例如 Chrome 兩塊螢幕都有視窗）：每條上的名稱後面帶上「這塊螢幕上它最前面那扇視窗」的標題（Chrome / Safari 的視窗標題就是目前分頁），寫成 `名稱 (標題)`，標題超過 20 字截斷加「…」。標題也是同一輪 AX 查詢帶回來的（`WindowSample`，AX 視窗陣列按前後次序排，取每塊螢幕第一扇開著的；只剩最小化的就取最小化裡最前的），存在 `WindowPresence.frontTitles`；只出現在一條上的 App 保持原名（`ScreenScope.windowTitle`）。切分頁後約 1.2s 內跟上。

**視窗數圓圈**：同一輪查詢也按螢幕數視窗（`WindowPresence.windowCounts`，含最小化的），`ScreenScope.windowCount` 取這塊螢幕的數字，單條模式（沒有 scope）加總全部。≥ 2 扇時 `AppTab` 在圖示的 overlay 上畫數字圓圈並往外挪半個圓 —— 掛在 overlay 上不佔佈局，標籤寬度和上報的命中區域都不變。因為圓圈一直要用，`scanWindows` 不再看「只顯示有視窗的 App」開關，每輪都查（沒有輔助使用權限時 `scan` 自己跳過）。

`WindowPresence` 的變化從單一回呼改成 `changed`（`PassthroughSubject`，主執行緒同步發），每條的 catalog 各自訂閱。

**點副條上的 App**：catalog 的 `screenRegion`（本螢幕 + 所有螢幕的 CG 座標，值型別，能帶進背景的 AX 呼叫）傳給 `WindowBridge`：

- 背景 App：**不走** LaunchServices 啟用，直接 `raiseWindow(pid:in:)` 把它在這塊螢幕上最前面的視窗提上來、設成焦點（這塊螢幕上只剩最小化的就放回一個）；這塊螢幕上一扇它的視窗都沒有才退回 `activatePID`。順序同 `_focusWindow`：main / focused 先寫 → App 置前 → 等 0.3s 讓啟用引發的重排落地 → raise
- **App 置前只帶上目標那一扇**（`bringToFront`）：LaunchServices 啟用和 `AXFrontmost` 都同點 Dock 圖示，會把 App 所有視窗一起拉到最前 —— Chrome 各設定檔是同一個進程，主螢幕點設定檔 A，副螢幕設定檔 B 的視窗也跟著跳上來。改用 SkyLight 私有 API `_SLPSSetFrontProcessWithOptions(psn, 視窗編號, kCPSUserGenerated)` 只置前那一扇，再用 `SLPSPostEventRecordTo` 發一對 key-window 事件（AltTab / yabai / Hammerspoon 同款）；符號執行時 `dlsym` 找，找不到退回 `AXFrontmost`。視窗按鈕、預覽卡片、視窗切換器走的 `_focusWindow` 同樣用它
- 前台 App、焦點視窗在**別的**螢幕（`focusedWindow(pid:isIn:)`）→ 這一下是「切到這塊螢幕上的視窗」，不是收起
- 前台 App、焦點視窗就在這塊螢幕 → 「點選前景 App 最小化」只收這塊螢幕上的視窗（`minimizeOpenWindows(pid:in:)`）
- 懸停預覽也只列這塊螢幕上的視窗；一扇都對不上（視窗剛挪過螢幕、快照還沒跟上）就全列

純邏輯（視窗歸屬、這條收不收某個 App）`--test-pins` 會打一組樣例，期望值寫在日誌裡。

**6. 視窗預覽** — 懸停 0.12s 防抖後彈出第二個 `NSPanel`。

視窗列舉用 **AX 定集合、ScreenCaptureKit 出像素**，這是"預覽只有前景視窗""最小化視窗沒縮圖"兩個問題的根因所在：

| 方案 | 最小化 / 其它桌面的視窗 | 噪聲 |
|---|---|---|
| `CGWindowListCopyWindowInfo(.optionOnScreenOnly)` | 根本列不出來 | 少 |
| `CGWindowListCopyWindowInfo(.optionAll)` | 列得出來，但 `CGWindowListCreateImage` 抓圖一律返回 **nil** | 極多（Chrome 2 個真視窗 → 7 條記錄，微信 1 個 → 4 條） |
| **AX `kAXWindowsAttribute` 定集合 + SC 出像素** | 列出且能抓到 | 無 |

實測同一時刻對比：

```
                   AX 視窗數   CG(.optionAll) 條數
Google Chrome          2              7
微信                    1              4
抖店工作臺              2              5
```

- 配對方式：幾何完全一致（容差 2pt）優先，其次標題一致；命中即從候選池移除，避免同名同尺寸的多個視窗全指向同一條
- AX 查詢要**併發 + 失敗重試**：Chromium / Electron 系（微信、抖店工作臺、Chrome）第一次被 AX 問的時候要現場建置無障礙樹，常常超時返回 `kAXErrorCannotComplete`。舊程式碼把這種失敗和"這個 App 沒有視窗"一視同仁，於是掉進啟發式分支 —— 幽靈視窗就是這麼來的。現在失敗會等 200ms 重試一次
- **回空也要重試**：Electron 系被問到回「success + 空陣列」時錯誤碼是 0，和"真的沒有視窗"在返回值上分不開。重試後仍是空就照實記錄 —— 那是真沒視窗
- **併發必須按程序序列化（`WindowBridge.axGate`）**：Electron 系被併發問 `kAXWindowsAttribute` 會回「success + 空陣列」，實測 QQ 循序 5/5 正常、6 路併發 48/48 全空。不同 App 之間照常並行，互不影響
- **AX 回了空陣列就信**（`resolve`）：說明這個 App 真的沒有視窗。早先「空」和「拿不到」一樣走啟發式，微信因此一直多出一張點不動也關不掉的卡片
- **座位池（`SeatPool`）**：QQ 偶發把同一個視窗在無障礙樹裡報成兩條（同標題同幾何，日誌抓到過 `raw=2 titles=["QQ","QQ"]`），第二條在 SC/CG 裡都沒有對應表面 —— 就是使用者看到的「多餘的空白視窗」（合成卡片、圖示兜底、縮圖空白）。修法：AX 報的每個真視窗都必須在 `CGWindowListCopyWindowInfo(.optionAll)` 的該 pid layer-0 大表面裡**領到一個座位**，領不到就丟棄；SC 匹配到的也記一筆賬，同一表面只發一張票。**不能按"標題+幾何去重"** —— Chrome 真實存在同標題同幾何的多個視窗，只能靠視窗伺服器數座位
- AX 過濾：`kAXWindowsAttribute` 並不保證只給視窗（Finder 會多報一條 `role=AXScrollArea` 的桌面捲動區）。按 role / subrole / 尺寸三重判定
- AX 拿不到時的兜底門檻（兩者之一）：① 此刻真在螢幕上；② 不在螢幕、且**同一幀幾何沒有被 3 個以上程序同時列出**（`500×500 @0,456` 這種是系統共享緩衝，會掛到幾乎每個程序名下）、有標題、尺寸 ≥ 800×500。寧可少列，也不能把幽靈塞進預覽
- 抓圖用 `SCScreenshotManager.captureImage`，直接按目標尺寸渲染，省掉"全解析度抓取 + 自己縮放"
- 點選縮圖優先用列舉階段記下的 AX 下標定位；下標失效（期間開了/關了視窗）就用標題 + 幾何重新配對
- 提窗順序：`minimize=false` → `AXMain=true` → `AXFocused=true` → `AXRaise` → **最後**才把 App 設為 frontmost。反過來的話 Chromium / Electron 系會把 App 拉到前景但保留它自己認定的 main window
- 游標從標籤滑向預覽面板的途中會經過 8pt 空隙，所以離開標籤後留 **0.4s 寬限**再收起預覽，否則會閃斷。收起純按指標位置判斷（既不在預覽上、也不在面板裡的標籤上，就開始計時），不依賴 `onTabHoverEnd` —— 以前進過預覽再移走不會重新計時，預覽會一直掛著、只能點視窗才關得掉
- 空態（該 App 沒有視窗）刻意做成**和單視窗預覽等寬**：早先為放下提示文字把它撐到兩張卡寬，懸停時尺寸來回跳很突兀

**6b. 卡片互動（懸停 / 按下 / 關閉視窗）**

- 點選做成**兩段式**（`FloatingPanel.onPress` / `onRelease`）：按下只給反饋，抬起才執行。原來的 `onTap` 在 mouseDown 就動手，按下到切視窗之間一個像素都不動，使用者看不出自己有沒有點中
- 抬起時**必須驗證落點還是同一個部位**（`spot == pressed`），拖出去再鬆手算取消 —— 否則誤點會直接切視窗
- 命中優先順序：**關閉按鈕 > 卡片**。關閉按鈕疊在縮圖左上角，兩塊區域天然重疊
- 懸停反白複用主面板那條 10Hz 滑鼠輪詢（`preview.updatePointer`），不用 SwiftUI `.onHover`：預覽是非啟用浮窗，onHover 的到達時機不可靠，而按下判定本來就在視窗層，共用一套座標不容易錯位
- 關窗三級按下：`kAXCloseButtonAttribute` + `AXPress` → 子樹裡 `subrole == AXCloseButton` 的元素 + `AXPress` → 視窗自身的 `AXClose` 動作。**不發 Cmd+W** —— 快捷鍵是發給當前前景 App 的，預覽裡那個 App 未必在前景，會關錯視窗
- **關閉結果不看 AX 的返回值，看視窗還在不在**。Chromium / Electron 系（QQ、微信、抖店工作臺）經常"返回成功其實沒關"，反之也有"返回失敗其實關了"。所以按下前後各數一次「這個幾何下、屬於該 pid 的視窗有幾個」（`CGWindowListCopyWindowInfo`，按 owner pid + bounds 匹配），數量減少才算成功
- **數數量而不是查存在**：Chrome 兩個視窗都是 `0,33 1470×841` 是常態（實測同名同尺寸一次 4 個），"還在不在"必然誤判
- **驗證用視窗伺服器而不是 AX**：AX 是同步阻塞的，對端卡住時要等超時；輪詢驗證需要 120ms 一次地反覆問，只能用 `CGWindowList`
- **必須按目標程序序列化 AX 查詢（`WindowBridge.axGate`）**。這是"App 沒有響應關閉請求"的真正根因：Electron 系被**併發**詢問 `kAXWindowsAttribute` 會返回「success + 空陣列」—— 實測 QQ 循序 5/5 正常，6 路併發 **48/48 全空**，錯誤碼還是 0，跟"真的沒視窗"分不開。而 Xtopbar 恰好會同一瞬間對同一程序發兩路（預覽列舉 + 關窗前重新配對）。按 pid 上閘之後不同 App 仍並行，同一 App 排隊
- **AX 問不出來還有最後一條路：真實點選紅點**。`closeByRedDotClick` 點視窗左上角 `(minX+13, minY+13)`，點之前必須確認①紅點位置最上層就是目標視窗（`topmostWindowOwner`）②這個點不被自己的預覽/主面板壓住（`avoid`），否則寧可不點 —— 點歪了就是切視窗。實測對**背景** App 的視窗點紅點能關掉，而且不會把那個 App 拉到前景
- Electron 冷啟動樹沒建好時寫 `AXManualAccessibility`（Electron）/ `AXEnhancedUserInterface`（Chromium）喚醒，代價是對端要維護整棵樹，只在「明明有視窗卻問不出來」時才用
- 關掉之後要 `refresh(minInterval: 0)` 再重新列舉，且**等 200ms** 讓視窗真的消失。重列舉後用視窗伺服器確認視窗**還在**才提示失敗 —— 幽靈卡片（微信掛在螢幕外的主介面）點不動是正常的，不該報錯嚇人
- **預覽只為「多視窗」服務**：單視窗的 App 點標籤本身就切過去了，再彈預覽純屬打擾。視窗數 < 2 一律不彈（`show` 裡 `hide()` + return，面板若還在螢幕上順手收掉）。視窗剛被關到只剩 1 個時，預覽也會隨之自動收起
- **預覽模式（`Preferences.previewMode`）在 `schedulePreview` 擋，不進 `show`**：`PreviewPolicy.showsOnHover` 只回答「這個按鈕懸停要不要排預覽」——「只在合併按鈕上」擋掉單視窗按鈕（`entry.window != nil`），使用者例外清單（`Preferences.previewSingleWindowApps`，右鍵「單一視窗也顯示預覽」／設定頁移除）裡的 App 放行。v2.17.0 曾把「播放器＋預設瀏覽器」寫死在這裡，違反「偏好做成設定」（DEV_PRINCIPLES §2），已改成清單；播放條怎麼畫（`PreviewMedia`）是能力，照舊留在程式裡；放行之後 `show` 自己的 ≥ 2 扇／有最小化／播放器規則照舊。點合併按鈕走 `onMergedClick` 直接 `showPreview`，不經過這道判斷，任何模式都彈（那是唯一挑視窗的入口）
- 例外清單的升級預填（`PreviewPolicy.upgradeSeedIDs`）：`previewMode` 寫過（＝跑過 v2.17.0）而清單 key 從沒寫過，才在讀 `previewMode` **之前**填入 v2.17.0 寫死的那幾個 + 當下的預設瀏覽器（`BrowserProfiles.defaultBrowserID`，問 LaunchServices 誰開 https），沒安裝的不收。清單刪到空也存空字典、不刪 key —— key 在不在就是「預填過沒有」的記號，刪 key 會讓下次啟動又填回來。而且**每次啟動都要把清單寫回去**（`loadSingleWindowApps` 永遠回非 nil）：`previewMode` 每次啟動都會寫，第一版只在預填時寫清單，新安裝第二次啟動就變成「mode 有、清單沒有」，被誤當成 v2.17.0 預填（審查抓到，`twoLaunch*` 測試）
- 依 App 合併的 App 按鈕只剩一扇視窗時，`show` 的 `singleWindow` 參數（`PreviewPolicy.showsSingleWindow`：所有按鈕 → 彈、只在合併按鈕上 → 看清單）決定彈不彈；以前是「是不是播放器」寫死。播放器只剩「一扇都沒有時值不值得彈」這個能力判斷
- 舊開關 `previewEnabled` 的 key 不刪，只在 `previewMode` 沒寫過（或寫了認不得的值）時搬一次：`true → 所有按鈕`、`false → 關閉`、都沒有 → 只在合併按鈕上。留著舊 key 是為了降版還能讀到原本的開關
- 卡片標題的字重**不能跟著懸停變**：`.semibold` 比 `.medium` 寬 1~2pt，截斷位置跟著跳，滑鼠橫掃幾張卡時看得見抖

**7. 預覽速度** — 從舊方案的 ~600–900ms 降到 **~180ms**（實測 176–222ms）：

- **面板一出現就預熱**：背景做一次 SC 列舉 + AX 配對，再把視窗縮圖按 6 路併發抓進 `NSCache`。使用者真正懸停時圖已在快取裡
- **預熱要節流，而且是全域的**（`WarmupGate`，掛在 `ScreenCaptureEngine.shared`）：不管幾塊螢幕幾條、喚出還是常駐定期，10 秒最多一輪；每輪只補沒圖或超過 30 秒的。每次抓圖 / 列舉，系統的 `replayd` 都要去問 tccd 一次權限 —— 以前每條每 3 秒一輪、把 3 秒前的圖全重抓，兩塊螢幕 1 分鐘替 Xtopbar 問了 600 多次，系統層 tccd 撐到 `Too many open files`、驗不了簽名就判「沒授權」，於是一直彈「Xtopbar 想要錄製螢幕」，設定裡明明勾著。查這類問題看 `/usr/bin/log show --predicate 'process == "tccd"'`（zsh 裡直接打 `log` 會撞到內建指令、什麼都查不到），找 `Failed to match existing code requirement` 和 `Too many open files`
- **先鋪卡片再補圖**：`show()` 同步用快取鋪滿，缺圖的卡片並行補抓，誰先回來誰更新
- **防抖 0.28s → 0.12s**：夠濾掉掃過標籤時的抖動，體感接近即時
- **快取 stale-while-revalidate**：卡片一律先用快取裡的圖頂上（不管多舊），超過 4s 的再補抓換掉。預熱只保證 30 秒內，所以這裡不能只認 4s 內的圖，否則懸停時一片佔位
- AX 是同步阻塞 API，全部丟進 `Task.detached`；列舉有最短間隔節流，連續懸停不同標籤不會反覆列舉

**8. 動效** — 面板進出場控制在 0.18s 以內，卡片互動 0.13s 以內，不拖效率：

| 位置 | 動效 |
|---|---|
| 喚出 / 收起 | 面板整體"落下 / 升回" 10pt + 淡入淡出（0.18s / 0.13s），比單純變透明度自然 |
| 標籤懸停 | 圖示彈簧放大到 1.12（0.22s）；底色漸變 0.11s |
| 前景 App 反白 | 彈簧（0.26s, damping 0.74），切換 App 時反白塊"落"下來；指標離開條面時縮回 |
| 預覽彈出 | 面板下滑 + 淡入；整塊只託一下（0.99 → 1，0.12s easeOut） |
| 縮圖卡片 | 錯峰入場，每張只延遲 18ms，0.13s easeOut；圖片後到時淡入 0.14s |
| 卡片懸停 | 陰影浮起（radius 6 / y 2）+ 強調色描邊 + 關閉按鈕淡入，0.12s easeOut |
| 卡片按下 | 縮到 0.975、邊框加粗到 1.8pt，0.1s easeOut |
| 卡片點中 | 只閃一下邊框，**動作立刻執行** |

**點選動效刻意做"小"**：卡片互動是高頻動作，用 spring 會拖出尾巴、看著"黏"；按下幅度 0.955→0.975、曲線從 spring 換成 easeOut，動作本身在 mouseUp 那一刻就發生。早先為了讓"有沒有點到"看得見，點中後先彈 0.1s 再切視窗 —— 每次切換白等 100ms，正是"不夠乾脆"的來源，已去掉。

兩個刻意的約束：**縮放只作用在圖示或整塊預覽上，絕不做在標籤上** —— 標籤的命中區域是 `GeometryReader` 上報的，縮放會讓點選判定和視覺錯位；懸停 / 選中一律用顏色過渡而不是位移。佈局上：位置錨定螢幕（預設系統主顯示器，見 5b）可見區域頂部居中，距選單列 6pt；寬度隨 App 數量自適應，上限為螢幕寬 −24pt（超出可橫向捲動，兩端漸隱）；標籤之間不畫分隔線，只留 4pt；左右留白各 12pt，標籤自身 9pt 內邊距 —— 內邊距太小（8pt）時最右那個標籤看起來像"貼邊"。前景 App 反白**只在指標夠得著的時候亮**：指標在喚出熱點區或標籤條上時亮起，離開即撤下。反白表達的是"這個可以點"，不是"它是前景" —— 讓它常駐的話，切走 App 之後反白還掛在舊標籤上，看起來像選中了它，很容易誤讀。

**9. ⌥Tab 視窗切換器** — `WindowSwitcherController`，和悬浮條完全獨立（`AppDelegate` 直接建，條關了照樣能用），DockDoor / Windows Alt+Tab 的形態：螢幕中央一塊格狀面板，一張卡片 = 一個視窗。

- **取數不走預覽那套 AX 定集合**：要的只是「目前桌面看得到的視窗」，正好就是 `CGWindowListCopyWindowInfo(.optionOnScreenOnly)` 的集合，而且它按**前→後層級**排 —— 層級就是最近使用順序，不用自己記 MRU。第 0 個是目前最前面的視窗，所以預選第 1 個（快按快放 = 切回上一個視窗）
- **最小化視窗**在屏列表裡沒有，只能問 AX（`AXMinimized`，普通 App、沒被 ⌘H 隱藏的都問）。AX 同步阻塞、要逐個 App 問，不能卡在按下 ⌥Tab 那一刻：面板先拿上一次問到的結果（`minimizedCache`，啟動 2 秒後先問一輪）頂上，排在在屏視窗後面；已經回到屏上的（同編號或同 pid 同幾何）先濾掉。這次會話的 AX 回來再校正並刷新快取。CG 編號用私有的 `_AXUIElementGetWindow`（AltTab / yabai 同款）拿，拿不到就在該 pid 不在屏的 layer-0 表面裡按幾何配，再不行用合成編號（沒縮圖，`focusWindow` 見到合成編號就改按標題 / 幾何定位）。最小化窗只收 `isRealWindow` 判定的真視窗
- 同步粗篩（不到 1ms，按下就能出面板）：layer 0、alpha > 0、≥150×110、擁有者是 `.regular` App、不是自己。異步精篩（`SwitcherWindows.refine`）：同一個 App 的**未最小化** AX 視窗裡按幾何領座位（容差 8pt，同幾何按個數領 —— Chrome 多視窗常完全重疊），領不到的是輔助表面，從面板上摘掉；順手換上 AX 的完整標題（CG 視窗名會被截斷，沒錄屏權限時是空的）。AX 問不出來或回空就不篩，寧多勿漏。AX 查詢照樣走 `axGate`
- **縮圖**：`ScreenCaptureEngine.adoptWindows(includeOffscreen:)` 把目前桌面在屏視窗（有最小化視窗時連不在屏的一起）的 SC 句柄併進引擎（`refresh` 只為條上的 App 精確化、還有節流，句柄缺了就抓不到），再逐個 `capture`。快取裡有圖先頂上（不管多舊），新圖回來再換，共用預覽的 `NSCache`
- **排版**（`SwitcherGrid`，純運算，`--test-switcher` 會打幾組樣例）：先按原尺寸能塞幾列算行數，高過可用區（螢幕 visibleFrame 的 88%）就整塊 ×0.9 縮，最小 0.45；列數最後按行數均分（7 張 → 4 + 3，不是 6 + 1），最後一行置中。縮放乘在布局常量上（同預覽，命中區域才對得上）
- **鍵盤**：`WindowSwitcherTap` 只認「⌥ 按著、⌘ / ⌃ 沒按」的 Tab，⌘Tab 留給系統。會話中整個鍵盤歸它 —— 方向鍵、Return、Esc 轉成動作，其它鍵一律吞掉（按住 ⌥ 誤按字母會在前台 App 打出 ∑ ø）；keyUp 只吞吞過 keyDown 的那幾顆。上下移動見 `SwitcherNav.vertical`：下一行不夠長落到最後一張，最後一行再往下回到第一行同一列
- **松 ⌥ 的兜底**：除了 flagsChanged 事件，30Hz 指標輪詢裡也用 `CGEventSource.flagsState` 看一眼 ⌥ 還在不在 —— 安全輸入框或鉤子被系統臨時停用時會漏掉松鍵事件，不兜的話面板一直掛著、鍵盤一直被吞
- **快按快放不閃**：面板延後 60ms 才上屏，期間松了 ⌥ 就直接切、面板根本不出現。收場：立刻 `orderOut`，不做出場動畫
- **滑鼠**：指針真的動過（>3pt）才接管選取，免得面板彈出時剛好壓在某張卡上把鍵盤預選搶走；而且只在指針換到另一張卡時才改選取，指針停著時鍵盤照樣能走。點選走 `FloatingPanel` 的兩段式（按下選中、抬起在同一張卡上才切）
- 切過去用 `WindowBridge.focusWindow(cgID:)`（卡片的 CG 編號就是縮圖像素來源，是最不會錯位的錨點），丟到背景執行緒 —— 它裡面有等激活重排落地的幾百毫秒
- 面板 level 是 `.popUpMenu`，比條和預覽（`.statusBar`）高一層
- 預設開；開著但鉤子裝不上（還沒授權輔助使用）時每 3 秒重試，授權後不用重啟。使用者在設定裡手動打開卻裝不上，才彈窗並把開關彈回去

### 播放控制：按播放器自己的選單，不靠媒體鍵

- 只送媒體鍵時，系統會把它轉給「正在播放」的 App。瀏覽器播過影片就會搶走這個身分：條上顯示 Spotify，按下去卻控制瀏覽器。現在 `PlayerControl` 改用 AX 按**指定播放器**選單列裡的項目（開始選單、工作列小工具 → 目前顯示的播放器；預覽播放條 → 懸停的 App）。實測 Spotify 在背景時 AXPress 約 6ms 生效、不搶前景
- **靠快捷鍵認選單，不靠標題**（`PlayerMenuMatch`）：同時有 ⌘→（vk 124）和 ⌘←（vk 123）、修飾鍵只有 ⌘（mods 0）的選單就是播放選單。坑：Spotify「檢視」選單的返回／前進是 ⌥⌘←→（mods 2），⇧⌘←→ 是快轉／倒轉；Apple Music 的播放是空白鍵（vk 49、mods 8＝不含 ⌘），「智選推薦隨機播放」是 ⌥空白鍵（mods 10）。Spotify 的「播放」沒有快捷鍵，取播放選單第一項
- **不看 enabled**：Apple Music 的項目要等選單打開才驗證，背景讀到的全是停用，不可信
- 兜底分兩種：沒授權、認不出選單 → 媒體鍵（舊行為）；認出來但按下失敗 → 只記日誌，因為退回媒體鍵多半又控制到瀏覽器。播放器沒在跑時，上一首／下一首不做事，播放鍵照舊先把它開起來
- AX 逾時設 0.5 秒（`AXUIElementSetMessagingTimeout`）：在主執行緒上，播放器卡住不能拖住整條工作列

### 捏合手勢：私有 MultitouchSupport + 自己辨識

- 移植自作者的 Lunchnpai（`~/lunchnpai`），辨識器與測試幾乎原樣搬過來；Xtopbar 只取「到門檻才觸發」，不做 Lunchnpai 那種面板跟著手指淡入
- 公開 API 拿不到全域的多指觸點（`.magnify` 只有兩指縮放），只能 `dlopen` 私有的 `MultitouchSupport.framework`、`dlsym` 取 `MTDeviceCreateList` / `MTRegisterContactFrameCallback` / `MTDeviceStart` 等。任何一個符號找不到 → `MultitouchBridge.init` 回 nil，整個功能靜默停用，設定頁顯示無法使用
- `MTTouch` 的佈局放在 C 標頭 `Sources/MultitouchSupport.h`，由 C 規則保證；`build.sh` 加 `-import-objc-header`。`test-widgets.sh` 只編純邏輯的 `PinchRecognizer.swift`，不需要它
- **幀過濾在 callback 執行緒上做**（`MultitouchDelivery.shouldDeliver`）：手指數低於門檻、上一幀也低於門檻的幀直接丟，日常一、二指操作不叫醒主執行緒。但一定要放行「全部抬起的空白幀」—— 手是一根根抬起的，少了它辨識器的「一次手勢一次觸發」鎖永遠解不開，之後每次捏合都被默默忽略
- **捏合 vs 滑動**：捏合是手指往重心收 / 散（spread 變），滑動是重心本身移動。重心位移明顯大於 spread 變化 ×1.5、且超過 0.05 → 當成滑動，直到全部抬起都不理；方向一旦認定整個手勢不翻轉。大拇指放著、四指上下滑（App Exposé / 指揮中心）也照這條排掉
- **看門狗**：有手指的幀之後 150ms 沒有新幀，補一個空白幀 —— 有些觸控板抬手時不送最後一幀
- **切桌面保險**：捏合打開後 1 秒內 `activeSpaceDidChange`，代表其實是四指滑動，收回去
- 系統自己的捏合（`TrackpadFiveFingerPinchGesture`，內建與藍牙觸控板各存一份）還開著時，捏合打開讓位不動作（只在觸發那一刻讀）；張開收起不受影響。指揮中心開著時兩個方向都不動作
- 捏合只負責打開、張開只負責收起，不是 toggle：已開著再捏合不做事
- 「開始選單所有應用」：`StartMenuController.show()` 會 `reset()` 回首頁，所以先照常打開、再 `showAllApps()` 切頁（`TabBarController.openStartMenuAllApps`）；同一幀內完成，開場動畫直接就是所有應用頁
- 開關關掉時 `MTDeviceStop` 並解除 callback，完全不收幀；睡眠喚醒後 `restart()` 重新列舉裝置。中途才接上的藍牙觸控板要等下一次喚醒或切一次開關才收得到（同 Lunchnpai）
- 除錯：`--test-pinch` 把框架是否載入、裝置數、系統手勢、偏好寫進日誌；除錯模式下每次手勢結束記一行 `pinch ended …` 與 spread / 重心位移，原始觸點每 15 幀記一次

## Dock 化：停靠邊、固定、開始選單

**1. 停靠邊（`DockEdge` / `DockGeometry`）**

`Preferences.dockEdge`（存在目前的長相裡）：`.bottom`（預設）/ `.top`。所有跟停靠邊有關的幾何都收在 `TabBarController.swift` 裡的 `DockGeometry`（純矩形運算，同 `ScreenPick` 的思路，`--test-pins` 會把兩邊都打一遍）：

| 函式 | 頂部 | 底部 |
|---|---|---|
| `barFrame` | `visible.maxY - inset - height`（選單列正下方） | `visible.minY + inset`（系統 Dock 常駐時可用區已經讓出它的位置，不會疊） |
| `hotZone` | 選單列中央、寬度可調（預設 120pt，免得誤觸狀態圖示），上邊界越出螢幕 2pt | 底邊一條 6pt 高的窄帶，向下越出 2pt（同樣是半開區間的坑），寬度 = max(條寬, 設定值) —— 底邊沒有狀態圖示可誤觸 |
| `slideSign` | +1（從上方落下） | −1（從下方升起） |

`visible` 用 `NSScreen.usableFrame`（`UsableArea`），**不要直接拿 `visibleFrame`**：指揮中心 / App Exposé 開著、Dock 露出來時如果有 App 啟動，系統會把 Dock 的高度（實測 50pt）從 `visibleFrame` 扣掉，Dock 收回去後不會馬上改回來，要等 Dock 下次變動（測試 App 結束、Dock 縮回時 4~6 秒，遇過好幾分鐘）。這段時間新開的程序讀到的也是錯值，重讀沒用，條會懸在高處壓住視窗。自動隱藏的 Dock 本來就不佔位子，所以 `com.apple.dock autohide` 開著時只扣選單列那一邊。

預覽和開始選單往哪邊彈，**看條的實際位置而不是設定**（`opensUpward`：條在螢幕下半部就向上）。彈出面板統一走 `popupFrame` 擺位 + 夾進可用區。預覽面板順手改成按"主面板所在螢幕"夾邊界，不再用會跟著鍵盤焦點漂的 `NSScreen.main`。

**2. 固定項與執行項（`AppCatalog.collect`）**

`AppEntry` 多了 `bundleURL` / `isRunning` / `isPinned`。沒在執行的固定項 `pid = 0`：

- 分組 = 「已固定」組（`AppCategory.pinned`，rank −1，按使用者排的順序，**不按名稱排**）+ 其餘執行中的 App 一組、按開啟時間排。固定項按 bundle id 合併執行實例
- 執行小圓點畫不畫看長相的「執行小圓點」（「大圖示」範本開著，同 macOS Dock；「平常」關著）
- 右鍵選單開著時（`NSMenu.didBeginTracking` → `menuTracking`）凍結 `pointerOverBar` 和 `refresh()`：選單是 SwiftUI `contextMenu` 按視圖狀態生成的，任何 @Published 變化都會重建整個選單，已展開的「固定」子選單會當場收起 —— 子選單常伸出條外，指標一移過去 `pointerOverBar` 就翻轉，於是永遠夠不著。關選單時補一次 refresh
- 固定項不受「隱藏此 App」影響；固定時順手把它從隱藏列表裡放出來
- 所有"只對執行中 App 有意義"的地方都要按 `pid > 0` 過濾：預熱、預覽、退出。`activePID` 永遠不會是 0，所以反白也不會落到沒執行的圖示上
- 點沒執行的固定項 → `launch(url:)`（`NSWorkspace.openApplication`），啟動完成後 `didLaunchApplication` 通知觸發 refresh，小圓點自己亮
- 固定的 .app 被挪走：按 bundle id 問 LaunchServices（`urlForApplication(withBundleIdentifier:)`）兜底；兩邊都找不到也留在條上，方便右鍵取消固定
- 持久化：`dockPins` / `startPins` 是 `[PinnedApp]`（bundle id + 路徑 + 名稱）編碼成 JSON 存 UserDefaults；陣列順序即顯示順序

**3. 開始按鈕 / 開始選單**

- 開始按鈕是條上的一個元件（位置照長相），命中區域用保留 id `AppCatalog.startButtonID`（`"__start__"`）上報，`handleTap` 先判它 → `host.toggleStartMenu()`。和標籤一樣走視窗層命中，不走 SwiftUI 手勢
- 開始選單是獨立的 `FloatingPanel`，比主面板高一層。它要接收鍵盤（搜尋框），所以開啟時 `makeKeyAndOrderFront` —— 面板是 nonactivating 的，能成為 key 視窗但**不啟用 Xtopbar**，前景 App 不會失焦（Spotlight / Alfred 同款）。面板是 key，所以裡面直接用 SwiftUI `Button`
- 鍵盤不走 SwiftUI `onKeyPress`：焦點在搜尋框裡時 ↑↓ 會先被文字框吃掉。控制器裝一個本地 keyDown 監聽處理 Esc / ↑↓ / Return。監聽回呼裡只用 `MainActor.assumeIsolated` 帶出 `Bool`（"吃不吃"）—— 它只允許帶出 Sendable 的值
- Google 搜尋只有一個地方：開始選單搜尋頁最後的「網頁」列（`WebSearchMode` 組網址）。條上的搜尋按鈕（`webSearchButtonID`）、⌥⇧Space（`webSearchHotKey`）都走 `toggleStartSearch()`，和 ⌥Space 同一個入口。v2.19 以前有獨立的搜尋浮窗，兩個地方做同一件事，拿掉了；偏好的 key 沿用，捏合存過的 `webSearch` 由 `PinchAction(stored:)` 搬到搜尋頁
- 收起時機：Esc、開啟 App、點外面（本地 + 全域滑鼠監聽）、面板失去 key。**點在條上不算點外面**：否則點開始按鈕想關選單時，本地監聽先把它關了，按鈕的命中測試又把它開啟
- 選單開著時 `tick` 把它當成 `menuTracking` 一樣續命：條不自動隱藏、保持滿不透明度、不彈視窗預覽
- 已安裝 App 索引（`AppLibrary`）：直接掃 `/Applications`、`/System/Applications`、`/System/Library/CoreServices/Applications`、`/System/Cryptexes/App/System/Applications`（macOS 13+ 的 Safari）、`~/Applications` 往下 4 層以內的 `.app`（符號連結先解析到真身），外加套在 App 包 `Contents/Applications`、`Contents/Developer/Applications` 裡的獨立 App（Xcode 的 Simulator、Instruments…，選單列輔助程序不收），再單獨補上 CoreServices 根下的 Finder；Finder、Safari 最後按 bundle id 向 LaunchServices 兜底查一次。純背景 App（`LSBackgroundOnly`）不收，按 bundle id 去重。
- App 顯示名（`AppNames`）：Xtopbar 自己沒有本地化，系統介面（`FileManager.displayName`、`NSRunningApplication.localizedName`）會按呼叫方程序能用的語言挑名字，結果總是英文。這裡改為拿 `Locale.preferredLanguages` 直接匹配目標 App 的 `InfoPlist.loctable`（macOS 14+ 系統 App）或 `<語言>.lproj/InfoPlist.strings`，讀 `CFBundleDisplayName` / `CFBundleName`；開始選單、條上的標籤、固定項都走它，找不到再退回原來的名字。分類仍按系統介面給的名字判定。Info.plist 另開了 `CFBundleAllowMixedLocalizations`。
- 「所有應用」排序（`Preferences.startMenuSort`）：名稱 / 最近加入 / 最近更新。掃描時記每個 App 的加入時間（`addedToDirectoryDate`，沒有就用建立時間）和更新時間（加入時間、包與 `Contents/Info.plist` 修改時間取最新）。加入時間在 App 更新換包後會重新整理，所以第一次見到某個 App 時把時間存進 `appFirstSeen`（bundle id → 秒），之後「最近加入」一直用存下的那個；功能剛上線時沒有歷史，只能以當時的加入時間為起點。分組見 `StartMenuIndex.dateSections`。
- 指揮中心讓位（`MissionControlWatcher`）：沒有公開 API，兩路一起看。主力是 0.15 秒一次的輪詢，判斷在純邏輯的 `MissionControlDetection`，兩個條件都要成立：(1) Dock 有一張 layer 20、蓋滿整塊螢幕的視窗在螢幕上（`CGWindowListCopyWindowInfo`，不到 1ms，不讀標題所以不需要螢幕錄製權限）；(2) Dock 無障礙樹最上層多出 AXIdentifier 是 `mc`（指揮中心）或 `appexpose`（App Exposé）的 AXGroup。**只看 (1) 會誤判**：macOS 27 實測，Dock 條本身就畫在那張全螢幕視窗裡，自動隱藏的 Dock 露出來（App `requestUserAttention` 彈跳）和指揮中心看到的是同一張（視窗編號相同、各欄位沒差），v2.19.0 以前條會在 App 要求注意時整條淡出。(1) 留著當前提，Dock 藏著時就不用去問 Dock；問無障礙樹走 0.1 秒逾時，免得 Dock 卡住時拖住主執行緒。問不到（沒有輔助使用權限、Dock 沒回應）退回看 WindowManager 有沒有一張 layer 19 的全螢幕視窗（指揮中心 / App Exposé 才有；顯示桌面那張是 layer 18）。只在看到的狀態變了才動。macOS 27 起下面的無障礙通知掛得上卻不再發，只能靠這一路。另一路是 Dock 程序無障礙物件的私有通知 `AXExposeShowAllWindows` / `AXExposeShowFrontWindows`（進入）、`AXExposeShowDesktop` / `AXExposeExit`（退出），yabai 同款。Dock 重啟後 pid 變了觀察者作廢，所以盯 Dock 的啟動通知重掛，另有 5 秒輪詢兜底（權限後給、漏通知）。萬一丟了退出通知：指揮中心開著時前景 App 變了（點視窗 / 切 App 必然退出它），1 秒後還沒等到退出、輪詢也看不到了，就按已退出處理。進入時條走 `hide(fade:)` 淡出、期間 tick / 喚出 / 巡檢全部暫停；退出時常駐類模式 `beginReveal(fade:)` 淡入。不用 Spotlight：索引被關掉 / 重建中時會返回空。啟動時掃一次，之後每次開啟選單超過 60 秒就背景重掃
- 「所有應用」按首字母分組：中文名先 `applyingTransform(.toLatin)` + `.stripDiacritics` 轉拼音取首字母（「微信」→ W），非字母開頭歸「#」排最後
- 「最近使用」= `Preferences.recentApps`（bundle id，最多 8 個，`noteActive` 與 `launch` 時記一筆），已固定到開始選單的不重複列

**4. 只顯示有視窗的 App（`WindowPresence`）**

`Preferences.onlyWindowedApps`（預設開）。關窗不發任何 `NSWorkspace` 通知，只能跟著 catalog 的 1.2s 兜底輪詢（外加 launch / activate 等通知）背景查一輪：

- AX `kAXWindowsAttribute` + 預覽同款 `isRealWindow` 過濾數真視窗，**最小化的也算**；按 pid 走 `axGate`，不同 App 併發，整輪在 `Task.detached` 裡
- AX 回空但視窗伺服器裡這個 pid 在螢幕上有一塊 ≥120×90、不透明的 layer-0 表面 → 算有視窗（Electron 系偶發「success + 空陣列」，不兜會把開著視窗的微信藏掉）
- 問不出來（超時 / 失敗）= 維持原判；**連續兩次**"沒視窗"才藏 —— 新啟動的 App 視窗還沒建好時不閃
- 固定項在 `collect` 裡先被收走，不受過濾；沒有輔助使用權限時不過濾（拿不到最小化視窗，寧可多顯示）

**5. 隱藏系統 Dock（`SystemDock`）**

沒有公開 API 能關掉系統 Dock，做法是 `defaults write com.apple.dock autohide -bool true` + `autohide-delay -float 1000`，再 `killall Dock`（launchd 立刻拉起，視窗不受影響）。

- 開關變化才動手（`AppDelegate` 裡 `$hideSystemDock.dropFirst()`），每次先彈確認框；使用者取消就把開關彈回去，用 `revertingDockToggle` 擋掉彈回本身觸發的第二次確認
- 原值**只在第一次開啟時存**（`hasSavedSystemDock`）：否則"開著再開一次"會把 1000 秒延遲當原值存下來，關掉後系統 Dock 永遠出不來
- 原本沒寫過的 key，還原時 `defaults delete` 而不是寫預設值 —— 還原成"沒動過"的樣子

## 長相與內容

長相 = 怎麼畫，內容 = 放了哪些 App。兩者分開存、分開切換，所有螢幕共用。

**1. 資料流：`Look` → `LookMetrics` → 畫面和估寬**

- `Look` 只有使用者選的數值。`LookMetrics(look)` 換算成尺寸，`TabBarView`、小工具、`AppCatalog.layoutMetrics`（合併判斷用的估寬）、條高、藥丸圓角**全部讀它**。數字只能寫在 `LookMetrics`：畫面和估寬各寫一份的話，差幾 pt 就會切到最右邊的按鈕，或在合併與不合併之間來回跳
- 畫面從環境值 `lookMetrics` 讀，由 `TabBarView` 根部設定，來源是 `catalog.metrics`
- 小工具的寬度一律估、不等 SwiftUI 量回來；App 按鈕區才量。量到的寬和**量的當下用的那份尺寸**一起回報（`BarContentWidthKey.Measured`），`preferredWidth` 遇到尺寸不同就照估寬的比例換算，拖滑桿時條寬才不會慢一拍
- `Look.items` 是一排元件，`joinsPrevious` = 和左邊連成一塊玻璃。分塊、把手、放不下時收誰都在 `LookLayout`；**先分塊再濾掉看不見的**，反過來做的話，一塊的第一個藏起來時後面的會黏到前一塊去
- 條高 = max(設定的高度, 圖示放得下的高度)，設定值本身不變

**2. 改長相只有兩個入口**

- `Preferences.editLook / editLooks`：一次改完就存（開關、選單、拖元件、換套）
- `LiveLook.edit` → 放開時 `commit()`：滑桿、顏色、把手。拖動中只有工作列和預覽跟著重算；`Preferences` 是一個大物件，每一格都改它會讓所有觀察它的畫面重算，還要每格寫一次 UserDefaults。沒收到「放開」的（點滑桿軌道、用鍵盤調）半秒後自己存
- 兩邊最後都走 `changeLooks`：記一步復原（設定視窗開著才記）、清掉已經不存在的資料夾小工具。復原記的是**整份清單 + 選哪一套**，所以刪除、改名、換套都能復原
- `LiveLook.commit` 依 id 寫回，拖到一半換套不會存錯套

**3. 內容**

- `dockPins`、`startPins`、`startFolders`、`startOrder`、`hiddenApps` 還是 `Preferences` 的五個欄位，任何一個改了就寫回目前那套（`noteContentChange`）。換套時五個整組換掉，期間 `isSwitchingContent` 擋住寫回，不然會把一半新一半舊存進去
- 換之前先發 `willSwitchContent`，開著的浮窗全部收起：可能正開著新內容裡沒有的資料夾
- 複製內容時資料夾沿用同一個 id：同一顆資料夾小工具在兩套內容裡各有一個版本。只有從**所有內容**裡都消失的資料夾，才把小工具從每一套長相移除（`LookLibrary.pruneFolders`）

**4. 搬遷與存檔**

- 新 key：`looks`、`currentLookID`、`contents`、`currentContentID`。沒有 `looks` 時由 `LookMigration` 從舊 key 組出「平常」，再加「精簡」「大圖示」，當場存好
- 舊 key 不刪。內容類的舊 key 繼續跟著目前的內容寫，所以降版時固定項是最新的；再升版時以舊 key 為準，舊版改過的也不會丟。外觀類的舊 key 停在升級當下
- 解碼一律寬容：缺欄位、型別不對用預設值，一套壞了只丟那一套，全部讀不出來退回「平常」並寫日誌。工作列不能因為存檔壞掉而消失

**5. 預覽**

- 就是 `TabBarView`，餵的是 `BarDemo.previewCatalog()`：`catalog.preview` 有值時，長相裡的元件**全部**畫出來，此刻看不見的變淡並附 `HiddenReason`。不這樣的話，加了看不見、也點不到、移不掉
- 太寬時整條等比縮小（`fitPreview`）。比例用估的寬算：量的寬會跟著縮放變，兩邊互相追會停不下來
- 拖曳中的排列只放在 `preview.items`，放開才寫一次長相；落點照開拖那一刻的位置算（`LookEditing.dropIndex`）
- 桌布圖是畫的漸層，不讀使用者的桌布檔：桌布放在「桌面」或「文件」時會跳權限詢問
- 視窗關掉或離開長相頁就整個拆掉，CPU 取樣和時鐘跟著停

**6. 測試**

| 指令 | 檢查什麼 |
|---|---|
| `./scripts/test-widgets.sh` | 純邏輯：範本、夾範圍、解碼、分塊、收起順序、把手、搬遷、復原、時鐘 |
| `./scripts/test-bar-frames.sh` | 排版基準：幾份舊設定畫出來，每個元件的位置要和 `scripts/tests/bar-frames/*.json` 完全相同。每份跑兩次，第二次先用別的長相畫好再換過來。要先 `./build.sh` |
| `./scripts/test-look-storage.sh` | 存檔、換套、復原、資料夾小工具、預覽接起來的整合測試。要先 `./build.sh` |

`test-bar-frames.sh` 不過時**不要直接重錄**：五份舊設定（`custom` 以外）的基準是 v2.19.1 的實際畫面，重錄等於放棄「升級後樣子不變」。只有刻意改版面時才用 `--record <名稱>`。

## 偏好與設定實作

- **開機自啟動**用 `SMAppService.mainApp`（macOS 13+），不寫 LaunchAgent plist。實測自簽名 App 也能正常註冊（`register → 已啟用`）。注意它註冊的是**當前 App 所在路徑**，把 App 挪到別處需要重新註冊；註冊被系統攔下時會在設定裡顯示原因並給出「開啟登入項設定」按鈕
- 設定改動**即時生效**，不需要重啟（`TabBarController` 訂閱 `Preferences` 的 publisher）
- 偏好集中在 `Sources/Preferences.swift`，統一管 UserDefaults 讀寫

> 修掉的一個老 bug：舊程式碼用 `v > 0 ? v : 1.5` 讀 `hideDelay`，把「不自動隱藏」的 `0` 也讀成了 1.5，導致常駐模式永遠無法生效。現在用 `object(forKey:) != nil` 判斷是否寫過。

## 建置

```bash
./build.sh          # 生成圖示 + arm64 編譯 + 自簽名 + 驗證
open Xtopbar.app
```

要求：Xcode 命令列工具；SDK 走 `xcrun --sdk macosx --show-sdk-path`（不要用 `/Library/Developer/CommandLineTools` 的 SDK，版本可能與編譯器不匹配）。

## 線上更新（`Sources/Updater.swift`）

**沒有伺服器，也沒有雲空間。** 更新源就是 GitHub Releases：

- 地址恆定：`https://api.github.com/repos/buzzzzzboy/Xtopbar/releases/latest`
- 倉庫公開 → 客戶端下載不需要任何 token
- 發布流程見 `docs/RELEASING.md`

流程：

```
checkInteractively / 啟動靜默檢查
  → GET /releases/latest（Accept: application/vnd.github+json）
  → 解析 tag_name / body / assets[]，優先挑 .zip 資源
  → 版本比較（versionTuple 補齊到 3 段後逐位比）
  → 有新版：NSAlert（立即更新 / 稍後 / 跳過這個版本）
  → URLSession.download → ditto -x -k 解到臨時目錄
  → 驗證：bundle id 一致 / 包內版本不低於發布版本 / codesign --verify --strict
  → 對比新舊包的 designated requirement（不一致就先警告要重新授權）
  → 寫 install.sh 到臨時目錄，/bin/sh 起一個脫離的 helper
  → 自己 terminate，helper 等 pid 消失 → mv 備份 → ditto 覆蓋 → 去 quarantine → open
```

幾個關鍵決定：

- **必須另起程序替換自己**。執行中的 `.app` 沒法覆蓋自己；而且新版本要拉起來，父程序得先消失。helper 用 `kill -0 "$PID"` 輪詢（最多 60s）等舊程序退出，再動手。
- **helper 裡先 `mv` 成 `.old` 再 `ditto`**，失敗就把 `.old` 挪回來。直接覆蓋一旦中斷就是半個 App。
- **裝完必須 `xattr -dr com.apple.quarantine`**。自簽名 App 沒公證，從網路下來的副本會被 Gatekeeper 打隔離屬性，不去掉使用者會看到"已損壞"。
- **簽名驗證不能省**。打包 → 上傳 → 下載 → 解壓縮這一趟容易出問題（比如用 `zip` 而不是 `ditto` 會把簽名弄壞）。`make-release.sh` 打包後會自己解壓縮回來驗一次。
- **DR 變了要警告**。TCC 授權記錄綁在憑證上，`codesign -d -r-` 輸出的 requirement 一致就說明授權能延續。不同就彈窗提醒，別讓使用者以為權限憑空沒了。
- **App Translocation 要提前攔**。使用者從 DMG 裡直接雙擊執行時，App 跑在 `/private/var/folders/.../AppTranslocation/...` 這種唯讀路徑下，替換必然失敗。識別到就引導使用者先拖進「應用程式」。
- **先探寫入權限再下載**。`FileManager.isWritableFile` 查父目錄，不可寫就直接給「開啟發布頁」的退路，避免下完才報錯。
- **不用 Sparkle**：本專案是 `swiftc` 直編 + `build.sh`，沒有 SPM / Xcode 工程。引入 Sparkle 要另外嵌 xcframework、複製 framework、再單獨簽名，成本高於自己寫這 400 行。

除錯入口：

```bash
open Xtopbar.app --args --check-update    # 檢查並正常彈窗
open Xtopbar.app --args --update-install  # 跳過彈窗，發現新版直接裝

# 指向任意更新源（本機檔案或自己的 http 服務），用來測整條鏈路
XTOPBAR_UPDATE_FEED=http://127.0.0.1:18777/feed.json \
  /path/to/Xtopbar.app/Contents/MacOS/Xtopbar --update-install
```

相關偏好：`autoCheckUpdates`（預設開）、`ignoredVersion`（點過「跳過這個版本」的版本號，
靜默檢查時不再提示，手動檢查仍然提示）。

## 除錯

環境變數 `XTOPBAR_DEBUG=1`，或存在標記檔案 `/tmp/xtopbar.debug`（後者用於 `open Xtopbar.app` 啟動的場景 —— 走 LaunchServices 時環境變數傳不進去）。日誌寫到 `/tmp/xtopbar.log`。

啟動引數：

```bash
open Xtopbar.app --args --defaults-suite xtopbar.dev  # 整份設定換到另一個域，不碰真正的設定（設定視窗的大小位置由系統記，不算）；開發、測試一律帶著它
open Xtopbar.app --args --settings      # 直接拉起設定視窗
Xtopbar.app/Contents/MacOS/Xtopbar --defaults-suite xtopbar.dev --dump-bar-frames /tmp/bar.json  # 示範內容排一次，寫出每個元件的位置就結束
open Xtopbar.app --args --test-login    # 跑一遍 SMAppService 註冊/取消註冊並記錄結果
open Xtopbar.app --args --test-pins       # 列印固定 / 執行分組、兩種停靠邊的條 / 喚出區 / 開始選單位置、一次應用搜尋
open Xtopbar.app --args --start-menu      # 啟動後直接彈開始選單
open Xtopbar.app --args --start-menu-all  # 啟動後直接把開始選單開在「所有應用」頁（捏合手勢同一個入口）
open Xtopbar.app --args --test-pinch      # 捏合手勢：框架是否載入、觸控板裝置數、系統捏合手勢、偏好
open Xtopbar.app --args --test-player-control  # 用 AX 按 Spotify 播放、1.5 秒後再按一次，看日誌 playerControl 行
```


判定"是否真的切到前景"要看視窗疊放序（`CGWindowListCopyWindowInfo` 的 layer 0 首條），別信 `NSWorkspace.frontmostApplication` —— 它返回快取值，會出現"日誌說成功、實際沒變"的假象。
