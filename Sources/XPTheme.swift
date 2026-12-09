import AppKit
import SwiftUI

/// 把 `XPValues` 的色碼字串組成 SwiftUI 的 `Color` / `LinearGradient`。
/// 這裡只做轉換、不放新數值；XP 畫面一律不透明、不跟系統深淺色，所以全部用 sRGB 定值。
enum XPTheme {
    static func color(_ hex: String, alpha: Double = 1) -> Color {
        guard let c = XPValues.rgba(hex) else {
            assertionFailure("XP 色碼格式錯誤：\(hex)")
            return .clear
        }
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a * alpha)
    }

    static func color(_ tint: XPValues.Tint) -> Color { color(tint.hex, alpha: tint.alpha) }

    /// 明暗調整：`amount` > 0 往白混、< 0 往黑混（0 = 原色、±1 = 純白 / 純黑），做「左上亮、右下暗」
    static func shaded(_ hex: String, _ amount: Double) -> Color {
        guard let c = XPValues.rgba(hex) else { return color(hex) }
        let target: Double = amount > 0 ? 1 : 0
        func mix(_ x: Double) -> Double { x + (target - x) * abs(amount) }
        return Color(.sRGB, red: mix(c.r), green: mix(c.g), blue: mix(c.b), opacity: c.a)
    }

    static func gradient(_ stops: XPValues.Stops,
                         startPoint: UnitPoint = .top, endPoint: UnitPoint = .bottom) -> LinearGradient {
        LinearGradient(stops: stops.map { Gradient.Stop(color: color($0.0), location: $0.1) },
                       startPoint: startPoint, endPoint: endPoint)
    }

    // 常用的整條漸層
    static let taskbar = gradient(XPValues.taskbarStops)
    static let tray = gradient(XPValues.trayStops)
    static let startButton = gradient(XPValues.startButtonStops)
    static let startButtonPressed = gradient(XPValues.startButtonPressedStops)
    static let taskButtonAttention = gradient(XPValues.taskButtonAttentionStops)
    static let startBanner = gradient(XPValues.startBannerStops)
    static let startBottom = gradient(XPValues.startBottomStops)
    static let titleBarActive = gradient(XPValues.titleBarActiveStops)
    static let pushButton = gradient(XPValues.buttonStops)
    static let tab = gradient(XPValues.tabStops)
    /// 橫幅下的橘線：兩端透明、中間 `#DA884A`
    static let startOrangeLine = LinearGradient(
        colors: [color(XPValues.startOrangeLine, alpha: 0), color(XPValues.startOrangeLine),
                 color(XPValues.startOrangeLine, alpha: 0)],
        startPoint: .leading, endPoint: .trailing)

    static let frameBody = color(XPValues.frameBody)
    static let selection = color(XPValues.selectionFill)
}

/// 字型：拉丁 Tahoma、中文依 `XPValues.chineseFontFamily` 挑。
/// 用 NSFont 的 cascade list 組：主字型 Tahoma，缺字（中文）時往 cascade 裡的中文家族找，
/// 才不會讓 CoreText 自己退回蘋方。
enum XPFont {
    /// 這台 Mac 上挑到的中文字型家族（啟動後不會變，算一次）
    static let chineseFamily: String = {
        let installed = Set(NSFontManager.shared.availableFontFamilies)
        let family = XPValues.chineseFontFamily(installed: installed)
        TTLog("XP 中文字型：\(family)")
        return family
    }()

    static func ui(_ size: CGFloat, bold: Bool = false) -> Font {
        Font(nsFont(family: XPValues.latinFontFamily, size: size, bold: bold))
    }

    /// 視窗標題列：Trebuchet MS Bold
    static func title(_ size: CGFloat) -> Font {
        Font(nsFont(family: XPValues.titleFontFamily, size: size, bold: true))
    }

    static func nsFont(family: String, size: CGFloat, bold: Bool) -> NSFont {
        let fm = NSFontManager.shared
        let traits: NSFontTraitMask = bold ? .boldFontMask : []
        let base = fm.font(withFamily: family, traits: traits, weight: 5, size: size)
            ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
        // 要的是實際挑得到的字型，不能用 withSymbolicTraits：家族沒有粗體時（儷細宋只有一種字重）
        // 它回傳 NULL，Swift 卻當成非 optional，CoreText 建字型時直接當掉。沒有粗體就用原字重
        guard let chinese = chineseFont(size: size, bold: bold) else { return base }
        let descriptor = base.fontDescriptor.addingAttributes([.cascadeList: [chinese.fontDescriptor]])
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    /// 中文那段：要粗體但挑到的家族沒有粗體字面（儷細宋只有一種字重）時改用蘋方中粗，
    /// 「開始」、預設選單項才看得出粗
    private static func chineseFont(size: CGFloat, bold: Bool) -> NSFont? {
        let fm = NSFontManager.shared
        if bold {
            if let font = fm.font(withFamily: chineseFamily, traits: .boldFontMask, weight: 9, size: size),
               fm.traits(of: font).contains(.boldFontMask) {
                return font
            }
            if let font = NSFont(name: XPValues.chineseBoldFallbackFont, size: size) { return font }
        }
        return fm.font(withFamily: chineseFamily, traits: [], weight: 5, size: size)
    }
}
