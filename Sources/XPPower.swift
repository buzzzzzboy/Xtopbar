import AppKit

/// 開始選單底列的「登出」「電腦關機」：送 Apple event 給 loginwindow，由系統自己跳確認框，
/// Xtopbar 不直接登出 / 關機。
///   - `aevt/logo`：登出（系統問「確定要登出嗎？」）
///   - `aevt/rsdn`：顯示關機對話框（重新開機 / 睡眠 / 關機 / 取消）
/// 第一次送可能跳「自動化」授權，屬正常（Info.plist 有 `NSAppleEventsUsageDescription`）。
/// 在背景執行緒送：授權框卡住或 loginwindow 慢回應時不能卡住介面。
enum XPPower {
    static func logOut() { send("logo") }
    static func shutDownDialog() { send("rsdn") }

    private static func send(_ id: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.loginwindow")
            let event = NSAppleEventDescriptor(eventClass: fourCC("aevt"), eventID: fourCC(id),
                                               targetDescriptor: target,
                                               returnID: AEReturnID(kAutoGenerateReturnID),
                                               transactionID: AETransactionID(kAnyTransactionID))
            do {
                _ = try event.sendEvent(options: [.noReply], timeout: 10)
                TTLog("XPPower aevt/\(id) 已送出")
            } catch {
                TTLog("XPPower aevt/\(id) 失敗：\(error)")
            }
        }
    }

    private static func fourCC(_ s: String) -> FourCharCode {
        s.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }
}
