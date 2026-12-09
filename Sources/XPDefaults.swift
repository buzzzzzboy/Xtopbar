import Foundation

/// XP 版的偏好搬遷：XP 版用自己的偏好域（com.buzzzzzboy.xtopbar.xp），
/// 第一次啟動時從主版偏好域複製使用者設定。純 Foundation，方便獨立測試。
enum XPDefaults {
    static let sourceDomain = "com.buzzzzzboy.xtopbar"
    static let seededFlag = "xpSeededFromMain"

    /// 不複製的 key：更新狀態、XP 版固定的外觀項，以及「系統 Dock 原值」這類
    /// 只對主版那份系統設定有意義的狀態（複製過來會讓還原錯亂）
    static let skippedKeys: Set<String> = [
        "ignoredVersion", "autoCheckUpdates",
        "dockEdge", "iconOnly", "glassStyle",
        "hideSystemDock",
        // 系統 Dock 原值（`Preferences.hasSavedSystemDock` 實際存成 savedSystemDockValid）
        "savedSystemDockAutohide", "savedSystemDockDelay", "savedSystemDockValid",
        "migratedFromTopTab",
    ]

    /// 從來源域挑出要複製的項目：跳過狀態類 key，也不覆蓋目標域已有的 key
    static func seed(from source: [String: Any], existing: Set<String>) -> [String: Any] {
        source.filter { !skippedKeys.contains($0.key) && !existing.contains($0.key) }
    }
}
