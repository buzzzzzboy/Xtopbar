import Foundation

/// 捏合打開什麼（設定可選，張開手指收起同一個）。rawValue 存進偏好，改名要寫搬遷
enum PinchAction: String, CaseIterable, Identifiable {
    case startMenu
    case startSearch
    case allApps
    case emoji

    var id: String { rawValue }

    var title: String {
        switch self {
        case .startMenu:   return "開始選單"
        case .startSearch: return "開始選單搜尋頁"
        case .allApps:     return "開始選單所有應用"
        case .emoji:       return "表情符號選擇器"
        }
    }

    /// 從偏好讀回來。v2.19 以前可以選「Google 搜尋」（獨立浮窗），浮窗拿掉後改開開始選單的搜尋頁
    init?(stored raw: String) {
        self.init(rawValue: raw == "webSearch" ? "startSearch" : raw)
    }
}
