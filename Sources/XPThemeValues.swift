import Foundation
import CoreGraphics

/// XP Luna 藍的所有色碼、漸層停點、尺寸與字型名單。
/// 純 Foundation / CoreGraphics，進 `scripts/test-widgets.sh` 獨立測試；SwiftUI 的
/// `Color` / `LinearGradient` / `Font` 由 `XPTheme.swift` 從這裡組出來。
/// 每一組數值只在這裡出現一次，畫面檔只引用名稱。
/// 數值來源：設計文件附錄「XP 視覺規格」（1 XP px = 1pt）。標 `// ≈ 待截圖校正` 的是附錄的
/// 近似值；標 `// 附錄未給` 的是附錄沒寫、畫元件又非有不可，先照 XP 印象填的值。
enum XPValues {
    /// 半透明色：色碼 + 不透明度
    typealias Tint = (hex: String, alpha: Double)
    /// 漸層停點：色碼 + 位置（0…1，上 → 下）
    typealias Stops = [(String, Double)]

    /// 解析 `#RRGGBB` 或 `#RRGGBBAA`；少了 `#`、長度不對或有非十六進位字元一律 nil
    static func rgba(_ hex: String) -> (r: Double, g: Double, b: Double, a: Double)? {
        guard hex.hasPrefix("#") else { return nil }
        let digits = hex.dropFirst()
        guard digits.count == 6 || digits.count == 8,
              digits.allSatisfy(\.isHexDigit),
              let value = UInt64(digits, radix: 16) else { return nil }
        let full = digits.count == 6 ? (value << 8) | 0xFF : value
        func byte(_ shift: UInt64) -> Double { Double((full >> shift) & 0xFF) / 255.0 }
        return (byte(24), byte(16), byte(8), byte(0))
    }

    // MARK: - 字型

    /// 繁中 XP 的介面字是新細明體；Tahoma 沒有中文字形，不指定的話 CoreText 會退回蘋方（Mac 味重）
    static let chineseFontCandidates = ["PMingLiU", "新細明體", "LiSong Pro"]
    static let chineseFontLastResort = "PingFang TC"
    /// 中文家族沒有粗體字面時，粗體中文改用這個（PostScript 名）
    static let chineseBoldFallbackFont = "PingFangTC-Semibold"

    /// 依序挑第一個裝了的中文字型家族；都沒有才用蘋方
    static func chineseFontFamily(installed: Set<String>) -> String {
        chineseFontCandidates.first(where: installed.contains) ?? chineseFontLastResort
    }

    static let latinFontFamily = "Tahoma"
    static let titleFontFamily = "Trebuchet MS"   // 標題列用它的 Bold
    static let uiFontSize: CGFloat = 11            // ≈ XP 的 Tahoma 8pt
    static let titleFontSize: CGFloat = 13

    // MARK: - 共用狀態

    /// 選單、開始選單的 hover / 選中反白（附錄「開始選單」hover 與「右鍵選單」選中同色）
    static let selectionFill = "#316AC5"
    static let selectionText = "#FFFFFF"

    // MARK: - 工作列

    static let taskbarHeight: CGFloat = 30
    static let taskbarStops: Stops = [                                     // ≈ 待截圖校正
        ("#1F2F86", 0.00), ("#3165C4", 0.03), ("#3682E5", 0.06), ("#4490E6", 0.10),
        ("#3883E5", 0.12), ("#2B71E0", 0.15), ("#2663DA", 0.18), ("#235BD6", 0.20),
        ("#2258D5", 0.23), ("#2157D6", 0.38), ("#245DDB", 0.54), ("#2562DF", 0.86),
        ("#245FDC", 0.89), ("#2158D4", 0.92), ("#1D4EC0", 0.95), ("#1941A5", 0.98),
    ]
    /// 條一律不透明：不套主版的「待機不透明度」、指標離開也不淡
    static let barAlpha: CGFloat = 1
    /// 自動隱藏的進出場不滑動、不淡入淡出：直接出現 / 消失（設定頁也藏掉「進出場動畫」）
    static let barAnimates = false

    // MARK: - 工作列按鈕

    static let taskButtonHeight: CGFloat = 22
    static let taskButtonTopInset: CGFloat = 4          // ≈ 待截圖校正（附錄 2–4）
    static let taskButtonMax: CGFloat = 160
    static let taskButtonMin: CGFloat = 60
    static let taskButtonGap: CGFloat = 3
    static let taskButtonCornerRadius: CGFloat = 3      // ≈ 待截圖校正（2–3）
    static let taskButtonIconSize: CGFloat = 16
    static let taskButtonIconLeading: CGFloat = 8       // ≈ 待截圖校正
    static let taskButtonTextLeading: CGFloat = 27      // ≈ 待截圖校正
    static let taskButtonText = "#FFFFFF"

    static let taskButtonNormal = "#3C81F3"
    static let taskButtonHover = "#53A3FF"
    /// 按下、前景、前景 + 按下 都是這個色
    static let taskButtonPressed = "#1E52B7"
    static let taskButtonActiveHover = "#3576F3"
    /// 一般（凸起）：右側 1px 暗、左上 1px 亮
    static let taskButtonRaisedDark: Tint = ("#000000", 0.3)
    static let taskButtonRaisedLight: Tint = ("#FFFFFF", 0.2)
    /// 凹下：四周 1px 暗暈（附錄 .2~.3）+ 左側 1px 深色
    static let taskButtonSunkenGlow: Tint = ("#000000", 0.25)  // ≈ 待截圖校正
    static let taskButtonSunkenLeft: Tint = ("#000000", 0.7)
    /// 需要注意（橘）：上 → 下，白字；hover 再亮一階（用 `hoverBrighten`）
    static let taskButtonAttentionStops: Stops = [("#FBB04C", 0), ("#E8851C", 1)]  // ≈ 待截圖校正
    /// 凹下的四周暗暈半徑（附錄 `0 0 1px 1px`）
    static let taskButtonSunkenRadius: CGFloat = 1.5
    /// 群組按鈕：數字與名稱的間距、最右白色 ▾ 的大小與右邊距（附錄未給）
    static let groupCountSpacing: CGFloat = 4
    static let groupArrowSize = CGSize(width: 7, height: 4)
    static let groupArrowTrailing: CGFloat = 6
    static let taskButtonTextTrailing: CGFloat = 4      // 附錄未給：文字右邊留白

    // MARK: - 開始鈕

    static let startButtonWidth: CGFloat = 99           // ≈ 待截圖校正（附錄 96–103）
    static let startButtonCornerRadius: CGFloat = 10    // ≈ 待截圖校正（右上 / 右下 8–12）
    static let startButtonStops: Stops = [              // ≈ 待截圖校正（附錄只給色序，位置自訂）
        ("#79C17A", 0.00), ("#4BA84B", 0.12), ("#3C9A3C", 0.50), ("#2F8A2F", 0.85), ("#276E27", 1.00),
    ]
    /// 按下 / 開始選單開著：整組往深綠推 + 上左內陰影（凹下），「開始」往右下挪 1pt
    static let startButtonPressedStops: Stops = [       // ≈ 待截圖校正（附錄只寫「按下：變暗、凹下」）
        ("#3B8A3B", 0.00), ("#2F7D2F", 0.12), ("#286F28", 0.50), ("#215F21", 0.85), ("#1B4F1B", 1.00),
    ]
    static let startButtonPressedInset: Tint = ("#0A2E0A", 0.8)  // ≈ 待截圖校正：上、左內陰影
    static let startButtonPressedInsetRadius: CGFloat = 2        // ≈ 待截圖校正
    static let startLabelPressedOffset: CGFloat = 1
    static let startLabelText = "#FFFFFF"
    static let startLabelSize: CGFloat = 15             // ≈ 待截圖校正（14–15）
    static let startLabelShadow: Tint = ("#000000", 0.6)  // ≈ 待截圖校正（.5~.7），1px 右下
    static let startLabelSkewDegrees: Double = 11       // 設計文件「字型」：仿射斜切 10–12°
    static let startLogoSize: CGFloat = 20              // ≈ 待截圖校正（19–20）
    static let startLogoLeading: CGFloat = 7            // ≈ 待截圖校正（6–8）
    static let startLogoSpacing: CGFloat = 4            // 附錄未給：logo 與「開始」的間距
    /// 右緣深綠陰影（附錄只寫「右緣深綠陰影」）
    static let startButtonShadow: Tint = ("#0E3B0E", 0.6)  // 附錄未給
    static let startButtonShadowRadius: CGFloat = 1.5   // 附錄未給
    static let startButtonShadowOffset: CGFloat = 1     // 附錄未給
    /// 開始鈕的懸停提示（繁中 XP 原文）
    static let startTooltip = "按一下這裡開始"
    /// hover 提亮（5–10%）；開始鈕與注意狀態 hover 共用
    static let hoverBrighten: Double = 0.08             // ≈ 待截圖校正
    /// 按下 ≈ 85% 亮度
    static let pressedBrightness: Double = 0.85

    // MARK: - 快速啟動

    static let quickLaunchCellWidth: CGFloat = 23       // 附錄 22–23
    static let quickLaunchCellHeight: CGFloat = 22
    static let quickLaunchIconSize: CGFloat = 16
    static let quickLaunchHoverCorner: CGFloat = 2      // ≈ 待截圖校正（2–3）
    static let quickLaunchHoverFill: Tint = ("#FFFFFF", 0.18)  // ≈ 待截圖校正（.15~.2）
    static let quickLaunchHoverBorder = "#6BA3F5"       // ≈ 待截圖校正
    static let quickLaunchPressedFill = "#1C4FB5"       // ≈ 待截圖校正，內陰影同工作列按鈕凹下
    /// 快速啟動列左右留白（附錄未給；開始鈕和第一格、最後一格和按鈕區之間的縫）
    static let quickLaunchPadding: CGFloat = 4

    // MARK: - 通知區

    static let trayStops: Stops = [                                         // ≈ 待截圖校正
        ("#0C59B9", 0.01), ("#139EE9", 0.06), ("#18B5F2", 0.10), ("#139BEB", 0.14),
        ("#1290E8", 0.19), ("#0D8DEA", 0.63), ("#0D9FF1", 0.81), ("#0F9EED", 0.88),
        ("#119BE9", 0.91), ("#1392E2", 0.94), ("#137ED7", 0.97), ("#095BC9", 1.00),
    ]
    static let trayEdgeOuter = "#1042AF"                // 左緣 1px
    static let trayEdgeInner = "#18BBFF"                // 內側 1px
    static let trayEdgeWidth: CGFloat = 2               // 上面兩條線合計
    static let trayIconSize: CGFloat = 16
    static let trayIconSpacing: CGFloat = 4             // ≈ 待截圖校正（2–6）
    static let traySidePadding: CGFloat = 10            // ≈ 待截圖校正（左右各 ~10）
    /// 通知區除了圖示與時鐘之外固定佔的寬：左右各 `traySidePadding` + 左緣兩條線
    static let trayBasePadding: CGFloat = traySidePadding * 2 + trayEdgeWidth
    static let trayClockText = "#FFFFFF"
    static let trayChevronSize: CGFloat = 16            // ≈ 待截圖校正（« 鈕 15–17；底色附錄未給）
    /// « 鈕：圓形淺藍底、白色 « / »；hover 提亮 `hoverBrighten`、按下 `pressedBrightness`
    static let trayChevronStops: Stops = [("#A6DCFF", 0), ("#4FB2F7", 0.5), ("#2B92E6", 1)]  // 附錄未給
    static let trayChevronBorder: Tint = ("#FFFFFF", 0.55)  // 附錄未給
    static let trayChevronText = "#FFFFFF"
    static let trayChevronTooltip = "顯示隱藏的圖示"     // 繁中 XP 原文；展開時是「隱藏」
    static let trayChevronTooltipExpanded = "隱藏"
    /// 通知區小工具：白字主色、淡一點的次要字（「本月」、CPU 標籤）、超過 80% 的警示色、迷你橫條底
    static let trayWidgetText = "#FFFFFF"
    static let trayWidgetDimText: Tint = ("#FFFFFF", 0.8)   // 附錄未給
    static let trayWidgetWarning = "#FFC34D"            // 附錄未給
    static let trayWidgetBarTrack: Tint = ("#FFFFFF", 0.25)  // 附錄未給
    static let trayWidgetBarFill: Tint = ("#FFFFFF", 0.85)   // 附錄未給
    static let traySalaryIcon = "#4BA84B"               // 附錄未給：借開始鈕的綠

    /// 工作列左右兩端另外保留的水平空白。XP 開始鈕左邊直角貼齊螢幕、通知區貼齊右緣，
    /// 兩端都沒有留白，所以是 0；留著這個名稱是讓排版公式（Task 4）照主版的寫法扣掉它
    static let barSidePadding: CGFloat = 0

    // MARK: - 開始選單

    static let startBannerHeight: CGFloat = 60          // ≈ 待截圖校正（54–64）
    static let startBannerCornerRadius: CGFloat = 7     // ≈ 待截圖校正（5–8）
    static let startBannerStops: Stops = [              // ≈ 待截圖校正
        ("#1868CE", 0.00), ("#3A87EF", 0.85), ("#4791EB", 1.00),
    ]
    /// 上緣偏下 ~3px 的半透明白亮帶
    static let startBannerShineOffset: CGFloat = 3      // ≈ 待截圖校正
    static let startBannerShineHeight: CGFloat = 1      // 附錄未給
    static let startBannerShine: Tint = ("#FFFFFF", 0.3)  // 附錄未給
    static let startBannerNameSize: CGFloat = 14        // ≈ 待截圖校正
    static let startBannerNameText = "#FFFFFF"
    static let startBannerNameShadow: Tint = ("#000000", 0.7)  // 1px 1px
    /// 橫幅下的橘色淡出線：transparent → #DA884A → transparent
    static let startOrangeLineHeight: CGFloat = 2
    static let startOrangeLine = "#DA884A"
    static let startMenuBorder = "#4282D6"              // ≈ 待截圖校正
    static let startMenuBannerSeparator = "#385DE7"

    static let startLeftWidth: CGFloat = 190            // ≈ 待截圖校正
    static let startLeftFill = "#FFFFFF"
    static let startLeftItemHeight: CGFloat = 34        // ≈ 待截圖校正
    static let startLeftIconSize: CGFloat = 32
    static let startLeftSubtitle: Tint = ("#000000", 0.4)
    static let startLeftSeparator: Tint = ("#000000", 0.1)  // 中段；兩端淡出

    static let startRightFill = "#D3E5FA"               // ≈ 待截圖校正
    static let startRightDivider = "#95BDEE"            // ≈ 待截圖校正，左側 1px
    static let startRightText = "#00136B"
    static let startRightItemHeight: CGFloat = 26       // ≈ 待截圖校正
    static let startRightIconSize: CGFloat = 24         // ≈ 待截圖校正（22–24）
    static let startRightSeparator = "#87B3E2"          // ≈ 待截圖校正，中段

    static let allProgramsBadgeSize: CGFloat = 19       // ≈ 待截圖校正（18–20）
    /// 所有程式的綠色圓角方塊（附錄只寫「綠色」，借開始鈕的綠）
    static let allProgramsBadgeStops: Stops = startButtonStops  // 附錄未給
    static let allProgramsBadgeCornerRadius: CGFloat = 3        // 附錄未給
    static let allProgramsArrow = CGSize(width: 6, height: 9)   // 附錄未給：方塊內白色 ▶
    static let allProgramsArrowColor = "#FFFFFF"
    static let allProgramsHeight: CGFloat = 30                  // 附錄未給：「所有程式」那一列
    static let allProgramsGap: CGFloat = 6                      // 附錄未給：字與綠色方塊

    /// 整個選單的藍框（設計文件 1–2px）、橫幅頭像
    static let startMenuBorderWidth: CGFloat = 2        // ≈ 待截圖校正（1–2）
    static let startAvatarSize: CGFloat = 48            // 設計文件「約 48pt」
    static let startAvatarCornerRadius: CGFloat = 3     // 附錄未給：設計文件「小圓角」
    static let startAvatarBorder: Tint = ("#FFFFFF", 0.7)  // 附錄未給：淡白邊框
    static let startAvatarBorderWidth: CGFloat = 2      // 附錄未給
    static let startAvatarShadow: Tint = ("#000000", 0.4)  // 附錄未給
    static let startAvatarLeading: CGFloat = 6          // 附錄未給：頭像離左緣
    static let startAvatarNameGap: CGFloat = 8          // 附錄未給：頭像與名稱
    /// 拿不到頭像時畫的預設圖框：淺藍漸層底 + 白色人形
    static let startAvatarDefaultStops: Stops = [("#A9D0F5", 0), ("#4F8FDB", 1)]  // 附錄未給

    /// 左右欄項目內距（附錄未給）
    static let startItemPaddingH: CGFloat = 6           // 附錄未給：圖示離欄左緣
    static let startItemIconGap: CGFloat = 6            // 附錄未給：圖示與文字
    static let startColumnPaddingV: CGFloat = 6         // 附錄未給：欄上下留白
    static let startSeparatorPaddingV: CGFloat = 4      // 附錄未給：分隔線上下留白
    static let startSeparatorInset: CGFloat = 6         // 附錄未給：分隔線左右內縮
    /// 「最近使用」最多幾個（設計文件 8 個；固定高度放不下時少列）
    static let startRecentMax = 8
    /// 搜尋結果列：XP 沒有，照 XP 平面選單的小列（16pt 圖示）
    static let startResultItemHeight: CGFloat = 22      // 附錄未給
    static let startResultIconSize: CGFloat = 16        // 附錄未給
    /// 開始選單搜尋框（XP 文字框）離左欄邊
    static let startSearchPaddingH: CGFloat = 6         // 附錄未給
    static let startSearchBoxHeight: CGFloat = 17       // 附錄未給：XP 文字框的自然高（算選單高度用，畫面也釘這個高）
    /// 已固定、最近使用都沒有時，「右鍵任意程式 →…」提示那一塊的高（兩列）
    static let startEmptyListHeight: CGFloat = 68       // 附錄未給
    /// 拖曳中浮起的那一列：半透明
    static let startDragLiftedOpacity: Double = 0.85    // 附錄未給
    static let startDragSourceOpacity: Double = 0.3     // 附錄未給：原位留下的影子
    /// 滑過「所有程式」/ 資料夾列多久開層疊選單（設計文件 ~400ms）
    static let startFlyoutHoverDelay: Double = 0.4

    static let startBottomHeight: CGFloat = 36          // ≈ 待截圖校正
    static let startBottomStops: Stops = [("#4282D6", 0), ("#0F61CB", 1)]
    static let startBottomText = "#FFFFFF"
    static let startBottomIconSize: CGFloat = 22
    static let startBottomHoverFill: Tint = ("#3C50D2", 0.5)  // ≈ 待截圖校正，rgba(60,80,210,.5)
    static let startBottomButtonCornerRadius: CGFloat = 3   // 附錄未給：hover 底塊
    static let startBottomButtonPadding: CGFloat = 3        // 附錄未給：hover 底塊內距
    static let startBottomGap: CGFloat = 4                  // 附錄未給：圖示與字、按鈕之間
    static let startBottomPaddingH: CGFloat = 6             // 附錄未給
    /// 登出（黃 / 橘底方塊配鑰匙）、電腦關機（紅底方塊配電源），左上亮右下暗
    static let startLogOffStops: Stops = [("#FBD36B", 0), ("#E8951E", 1)]   // 附錄未給
    static let startShutdownStops: Stops = [("#F2836A", 0), ("#C8371B", 1)]  // 附錄未給
    static let startBottomIconCornerRadius: CGFloat = 3     // 附錄未給
    static let startBottomIconBorder: Tint = ("#FFFFFF", 0.6)  // 附錄未給
    static let startBottomGlyphSize: CGFloat = 12           // 附錄未給：方塊裡的鑰匙 / 電源
    static let startMediaGlyphSize: CGFloat = 9             // 附錄未給：正在播放的上一首 / 播放 / 下一首
    static let startMediaButtonSize: CGFloat = 16           // 附錄未給
    static let startNowPlayingCoverSize: CGFloat = 22       // 附錄未給：同底列圖示
    static let startNowPlayingDimText: Tint = ("#FFFFFF", 0.75)  // 附錄未給：歌手
    static let startNowPlayingDisabled: Tint = ("#FFFFFF", 0.4)  // 附錄未給：沒在播時的上一首 / 下一首

    // MARK: - 平面選單（右鍵、層疊）

    static let menuFill = "#FFFFFF"
    static let menuBorder = "#ACA899"                   // ≈ 待截圖校正，1px、直角
    static let menuText = "#000000"
    static let menuDisabledText = "#ACA899"
    static let menuItemHeight: CGFloat = 19             // ≈ 待截圖校正（17–19；新細明體 19–20）
    static let menuIconItemHeight: CGFloat = 22         // ≈ 待截圖校正（層疊選單帶 16pt 圖示）
    static let menuIconSize: CGFloat = 16
    static let menuTextLeading: CGFloat = 20            // ≈ 待截圖校正（17–20，含勾選欄）
    static let menuIconTextLeading: CGFloat = 26        // 附錄未給：帶圖示時圖示欄較寬
    static let menuTrailingPadding: CGFloat = 17        // 附錄未給：右側留給 ▶ 的欄
    static let menuShortcutGap: CGFloat = 20            // 附錄未給：標題與快捷鍵最小間距
    static let menuPanelPadding: CGFloat = 2            // 附錄未給：外框內上下留白
    static let menuSeparatorPadding: CGFloat = 3        // ≈ 待截圖校正（3–4）
    static let menuSubmenuArrow = CGSize(width: 4, height: 7)  // ≈ 待截圖校正
    static let menuShadowOffset: CGFloat = 4            // ≈ 待截圖校正，右下柔和陰影
    static let menuShadow: Tint = ("#000000", 0.35)     // 附錄未給
    /// 右鍵 / 層疊選單開啟的淡入（全 XP 版唯一的動畫）
    static let menuFadeIn: Double = 0.15
    /// 右鍵選單寬的下限 / 上限：照最長的項目，視窗標題太長時截斷
    static let menuMinWidth: CGFloat = 120              // 附錄未給
    static let menuMaxWidth: CGFloat = 360              // 附錄未給
    /// 勾選欄裡的 ✓（XP 是 7×7 的粗勾）
    static let menuCheckSize = CGSize(width: 7, height: 7)  // 附錄未給
    /// 右鍵選單滑過帶 ▶ 的項目停多久開子選單、停在別項多久收（XP 預設 MenuShowDelay 400ms）
    static let menuSubmenuDelay: Double = 0.4           // 附錄未給
    /// 子選單左緣疊進父選單的寬（XP 子選單和父選單邊框重疊一點）
    static let menuSubmenuOverlap: CGFloat = 3          // 附錄未給
    /// 層疊選單（所有程式、資料夾）每欄寬的下限 / 上限：照最長的名稱，超過上限就截斷
    static let flyoutColumnMinWidth: CGFloat = 140      // 附錄未給
    static let flyoutColumnMaxWidth: CGFloat = 280      // 附錄未給
    /// 層疊選單分成多欄時，欄與欄之間的直線（色同 `menuBorder`）
    static let flyoutColumnRuleWidth: CGFloat = 1       // 附錄未給

    // MARK: - 視窗外框

    static let titleBarActiveStops: Stops = [           // ≈ 待截圖校正
        ("#0997FF", 0.00), ("#0053EE", 0.08), ("#0050EE", 0.40),
        ("#0066FF", 0.88), ("#005BFF", 0.95), ("#003DD7", 0.96),
    ]
    /// 非作用中標題列：XP 版的浮窗一律畫作用中配色，不用；留參考
    static let titleBarInactiveStops: Stops = [         // ≈ 待截圖校正
        ("#7697E7", 0.00), ("#97B4E9", 0.08), ("#7996DE", 0.25), ("#82A9E9", 0.81), ("#ABBAE3", 1.00),
    ]
    static let titleInactiveText = "#D8E4F8"            // ≈ 待截圖校正，同上不用
    static let titleBarHeight: CGFloat = 29             // 附錄未給：XP 標題列 25 + 上框
    static let titleBarCornerRadius: CGFloat = 8        // 設計文件 7–8
    static let titleText = "#FFFFFF"
    static let titleTextShadow = "#0F1089"              // ≈ 待截圖校正，1px
    static let titleIconSize: CGFloat = 16
    static let titleBarSpacing: CGFloat = 4             // 附錄未給：圖示與標題字的間距
    static let titleBarPadding: CGFloat = 5             // 附錄未給：圖示 / 關閉鈕離邊
    /// 左右下 3px 邊，外 → 內
    static let frameEdges = ["#00138C", "#001EA0", "#003BDA"]  // ≈ 待截圖校正
    /// 標題列左上內側亮邊，外 → 內
    static let frameHighlights = ["#0831D9", "#166AEE"]        // ≈ 待截圖校正
    static let frameBody = "#ECE9D8"
    /// 左右下邊的總寬（`frameEdges` 每條 1px）：浮窗算尺寸時要加上
    static var frameBorderWidth: CGFloat { CGFloat(frameEdges.count) }

    static let closeButtonSize: CGFloat = 21
    static let closeButtonCornerRadius: CGFloat = 3
    static let closeButtonBorder = "#FFFFFF"
    static let closeButtonFill = "#E0573B"              // ≈ 待截圖校正，左上亮右下暗
    static let closeButtonPressed = "#B33B1E"           // ≈ 待截圖校正
    /// 左上亮、右下暗：主色往白 / 黑混的比例（附錄未給）
    static let closeButtonLightMix: Double = 0.3
    static let closeButtonDarkMix: Double = 0.2
    /// hover「更亮偏白高光」：左上往白混的比例（附錄未給）
    static let closeButtonHoverMix: Double = 0.4
    static let closeButtonPressedShadow: Tint = ("#000000", 0.5)  // 附錄只寫「內陰影」
    static let closeButtonGlyph = "#FFFFFF"
    /// × 佔按鈕邊長的比例與筆畫（21pt 時約 9pt 寬、2pt 粗；附錄未給）
    static let closeGlyphRatio: CGFloat = 0.43
    static let closeGlyphStrokeRatio: CGFloat = 0.1

    // MARK: - 視窗預覽

    /// 縮圖卡片：白底、1px 灰邊（同 XP 檔案總管「縮圖」檢視）；選中 2px `selectionFill` 藍框，
    /// 標題列反白同選單；按下 / 點中藍色再往黑混一點
    static let previewCardFill = "#FFFFFF"              // 附錄未給：內容區白色
    static let previewCardBorder = "#ACA899"            // 附錄未給：借平面選單的灰邊
    static let previewCardSelectedWidth: CGFloat = 2    // 附錄未給
    static let previewCardPressedDarken: Double = 0.25  // 附錄未給：按下加深（往黑混的比例）
    static let previewCardText = "#000000"
    static let previewCardDimText: Tint = ("#000000", 0.55)  // 附錄未給：非目前分頁、「還有 N 個」
    /// 卡片右上角的關閉鈕：`XPCloseButton` 縮小版（附錄未給，21 的 ~3/4）
    static let previewCloseSize: CGFloat = 15
    static let previewCloseInset: CGFloat = 4           // 附錄未給：離卡片右上角
    /// 「已最小化」小標：米色底灰邊黑字
    static let previewBadgePaddingH: CGFloat = 4        // 附錄未給
    static let previewBadgePaddingV: CGFloat = 1        // 附錄未給
    static let previewBadgeInset: CGFloat = 4           // 附錄未給
    /// 卡片下方的提示（沒權限、關不掉）：深紅字（XP 對話框的警示字色印象）
    static let previewHintText = "#C0392B"              // 附錄未給
    /// 播放條的上一首 / 播放 / 下一首：XP 按鈕縮小成圖示鈕
    static let previewMediaButtonWidth: CGFloat = 28    // 附錄未給
    static let previewMediaButtonGap: CGFloat = 3       // 附錄未給
    static let previewMediaGlyphSize: CGFloat = 10      // 附錄未給

    // MARK: - 立體邊（凸起 / 凹陷）

    /// Luna 的 3D 系統色（XP「顯示內容」裡 3D 物件的亮面 / 陰影）。外 → 內排列，
    /// 左上一組、右下一組，畫法同 Win32 `DrawEdge`
    static let edgeHighlight = "#FFFFFF"                // 附錄未給：COLOR_3DHIGHLIGHT
    static let edgeLight = "#F1EFE2"                    // 附錄未給：COLOR_3DLIGHT
    static let edgeShadow = "#ACA899"                   // 附錄未給：COLOR_3DSHADOW（同平面選單灰邊）
    static let edgeDarkShadow = "#716F64"               // 附錄未給：COLOR_3DDKSHADOW
    /// 凸起（EDGE_RAISED，2px）：左上亮、右下暗
    static let raisedEdgeTopLeft = [edgeLight, edgeHighlight]
    static let raisedEdgeBottomRight = [edgeDarkShadow, edgeShadow]
    /// 淺凹（BDR_SUNKENOUTER，1px）：左上暗、右下亮
    static let sunkenEdgeTopLeft = [edgeShadow]
    static let sunkenEdgeBottomRight = [edgeHighlight]

    // MARK: - ⌥Tab

    /// 面板：米色本體（`frameBody`）、四周 2px 凸起邊、沒有標題列；內距 / 卡片間距沿用主版 `SwitcherLayout`
    static let switcherText = "#000000"
    /// 卡片 = 縮圖格（同預覽卡片的白底灰邊）+ 右下角 32pt App 圖示；縮圖格四周留白給選取框
    static let switcherCardPadding: CGFloat = 6         // 附錄未給：選取框與縮圖格之間
    static let switcherIconSize: CGFloat = 32           // 設計文件「卡片上的 App 圖示用 32pt」
    static let switcherIconInset: CGFloat = 4           // 附錄未給：圖示離縮圖格右下角
    /// 選中：方形（直角）`selectionFill` 藍框，沒有底色
    static let switcherSelectionWidth: CGFloat = 2      // 附錄未給
    /// 面板下方的凹陷標題框（淺凹邊、米色底、黑字置中），顯示選中視窗的標題
    static let switcherTitleBoxHeight: CGFloat = 22     // 附錄未給
    static let switcherTitleBoxGap: CGFloat = 10        // 附錄未給：卡片與標題框之間
    static let switcherTitlePaddingH: CGFloat = 6       // 附錄未給
    static let switcherMinimizedMarker = "（已最小化）"

    /// 標題框的字：最小化的視窗在標題後面接「（已最小化）」（中間截斷時尾巴的標記保得住）
    static func switcherTitle(_ title: String, minimized: Bool) -> String {
        minimized ? title + switcherMinimizedMarker : title
    }

    // MARK: - 浮層（資料夾彈窗、搜尋浮窗、表情符號）

    /// 內容區放進 XP 視窗外框後的整窗大小：左右各加 `frameBorderWidth`、上面加標題列、下面加底邊。
    /// 浮窗用它定 NSPanel 大小，外框才不會被切掉
    static func windowSize(content: CGSize) -> CGSize {
        CGSize(width: content.width + frameBorderWidth * 2,
               height: content.height + titleBarHeight + frameBorderWidth)
    }

    /// 白色內容區（清單、格子）；米色本體是 `frameBody`
    static let contentFill = "#FFFFFF"                  // 設計文件「清單、文字框等內容區才是白色」
    static let contentText = "#000000"
    /// 資料夾彈窗：內容區太窄時標題列放不下名稱與關閉鈕，給個下限（附錄未給）
    static let folderPopupMinWidth: CGFloat = 180
    /// 資料夾彈窗格子 hover：淡淡一層黑（同主版 10%，XP 檔案總管的圖示 hover 沒有底色可借；附錄未給）
    static let folderCellHoverFill: Tint = ("#000000", 0.10)
    /// 搜尋浮窗：內容寬同主版 560；頁籤列、面板內距、字級（附錄未給）
    static let webSearchWidth: CGFloat = 560
    static let webSearchBodyPadding: CGFloat = 8
    static let webSearchPanelPadding: CGFloat = 10
    static let webSearchRowSpacing: CGFloat = 6
    static let webSearchFieldFontSize: CGFloat = 13
    /// 面板下方一行：平常是「按 Tab 切換」提示（淡字，同預覽的淡字），打不開瀏覽器時換成警示紅字（同預覽提示）
    static let webSearchHintHeight: CGFloat = 14
    /// 搜尋浮窗整個內容區高：上下本體內距 + 頁籤（含選中高出那截）+ 面板（內距 + 文字框列 + 提示列）
    static var webSearchContentHeight: CGFloat {
        webSearchBodyPadding * 2 + tabHeight + tabSelectedRise
            + webSearchPanelPadding * 2 + buttonHeight + webSearchRowSpacing + webSearchHintHeight
    }

    // MARK: - 控件

    static let tooltipFill = "#FFFFE1"
    static let tooltipBorder = "#000000"
    static let tooltipText = "#000000"
    static let tooltipPaddingV: CGFloat = 2
    static let tooltipPaddingH: CGFloat = 4
    static let tooltipShadow: Tint = ("#000000", 0.3)   // 附錄只寫「陰影」
    static let tooltipDelay: Double = 0.5
    /// 提示框離條上緣（條上方）或指標下方（其他浮窗）的距離（附錄未給）
    static let tooltipGap: CGFloat = 2
    static let tooltipCursorOffset: CGFloat = 20

    static let textFieldFill = "#FFFFFF"
    static let textFieldBorder = "#7F9DB9"
    static let textFieldText = "#000000"
    static let textFieldPaddingH: CGFloat = 3           // 附錄未給
    static let textFieldPaddingV: CGFloat = 2           // 附錄未給

    static let buttonBorder = "#003C74"
    static let buttonCornerRadius: CGFloat = 3
    static let buttonStops: Stops = [("#FFFFFF", 0), ("#ECEBE6", 0.86), ("#D6D0C5", 1)]  // ≈ 底部那條位置自訂
    static let buttonText = "#000000"
    static let buttonHoverRing: Stops = [("#FFF0CF", 0), ("#F89B2B", 1)]    // 內側橘邊，上 → 下
    static let buttonDefaultRing: Stops = [("#CEE7FF", 0), ("#6982EE", 1)]  // 內側藍邊，上 → 下
    static let buttonRingWidth: CGFloat = 2             // 附錄未給
    static let buttonPressedFill = "#E5E4DD"
    static let buttonDisabledText = "#ACA899"
    static let buttonDisabledBorder = "#C9C7BA"
    static let buttonDisabledFill = "#F5F4EA"
    static let buttonPaddingH: CGFloat = 8              // 附錄未給
    static let buttonMinWidth: CGFloat = 75             // 附錄未給：XP 標準按鈕 75×23
    static let buttonHeight: CGFloat = 23               // 附錄未給

    /// 頁籤：選中 / hover 上緣 1px `#E68B2C` 再往下 2px `#FFC83C`
    static let tabTopLine = "#E68B2C"
    static let tabTopGlow = "#FFC83C"
    static let tabBorder = "#919B9C"                    // 附錄未給
    static let tabStops: Stops = [("#FFFFFF", 0), ("#ECEBE5", 1)]  // 附錄未給：未選中頁籤
    static let tabPanelFill = "#FCFCFE"                 // 附錄未給：選中頁籤與面板
    static let tabCornerRadius: CGFloat = 3             // 附錄未給
    static let tabHeight: CGFloat = 20                  // 附錄未給
    static let tabSelectedRise: CGFloat = 2             // 附錄未給：選中頁籤高出一截
    static let tabPaddingH: CGFloat = 6                 // 附錄未給
}
