import AppKit
import SwiftUI

/// 示范用的工作列内容：固定几个 App，涵盖前景、好几扇视窗、最小化、固定但没执行、需要注意。
/// 排版基准（`--dump-bar-frames`）和设定页的预览都用它，画面走的是真工作列那套 `TabBarView`
@MainActor
enum BarDemo {

    /// 假的 pid：不对应任何真的进程，只用来分辨谁是前台、谁需要注意
    private enum PID {
        static let finder: pid_t = 101, safari: pid_t = 102, notes: pid_t = 103, mail: pid_t = 104
    }

    static func catalog() -> AppCatalog {
        let catalog = AppCatalog()
        catalog.showDemo(slots: slots, activePID: PID.finder, attention: [PID.mail])
        return catalog
    }

    /// 设定页预览用的：内容同上，长相里的元件全部画出来
    static func previewCatalog() -> AppCatalog {
        let catalog = AppCatalog()
        catalog.preview = .init()
        catalog.showDemo(slots: slots, activePID: PID.finder, attention: [PID.mail])
        return catalog
    }

    private static var slots: [[TaskbarLayout.Slot]] {
        func entry(_ id: String, _ pid: pid_t, _ name: String, _ path: String, pinned: Bool = false) -> AppEntry {
            let icon = NSWorkspace.shared.icon(forFile: path)
            icon.size = NSSize(width: 32, height: 32)
            return AppEntry(id: id, pid: pid, name: name, icon: icon, category: pinned ? .pinned : .other,
                            bundleURL: URL(fileURLWithPath: path), isRunning: pid > 0, isPinned: pinned)
        }
        func window(_ id: CGWindowID, _ title: String, minimized: Bool = false) -> WindowSample {
            WindowSample(windowID: id, frame: .zero, title: title, minimized: minimized)
        }
        // 三扇视窗的那个标成「一律合并」：不管合并方式选什么都画得到数字圆圈
        var safari = entry("com.apple.Safari", PID.safari, "Safari", "/Applications/Safari.app")
        safari.windowCount = 3
        return [
            [.init(app: entry("com.apple.finder", PID.finder, "Finder",
                              "/System/Library/CoreServices/Finder.app", pinned: true), windows: []),
             .init(app: entry("com.apple.iCal", 0, "行事曆", "/System/Applications/Calendar.app", pinned: true), windows: [])],
            [.init(app: safari, windows: [], override: .always),
             .init(app: entry("com.apple.Notes", PID.notes, "備忘錄", "/System/Applications/Notes.app"),
                   windows: [window(1, "購物清單"),
                             window(2, "京都五天四夜行程、住宿與交通整理", minimized: true)]),
             .init(app: entry("com.apple.mail", PID.mail, "郵件", "/System/Applications/Mail.app"), windows: [])]
        ]
    }

    // MARK: - 排版基准

    /// `--dump-bar-frames <档案>`：把示范内容排一次，每个元件的位置大小写成 JSON 就结束。
    /// 不建工作列、不注册快捷键（见 `scripts/test-bar-frames.sh`）。
    /// 加上 `--from-other-look`：先用另一套很不一样的长相排好，再像拖滑杆那样换成要测的这套 ——
    /// 执行中换长相，排出来要和一开始就用这套完全相同
    static var dumpPath: String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--dump-bar-frames"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }

    private static var window: NSWindow?

    static func dump(to path: String) {
        NowPlaying.shared.loadDemo()
        let catalog = catalog()
        // 固定的上限宽度：结果不跟着这台 Mac 的屏幕大小变
        catalog.maxBarWidth = 1800
        let host = NSHostingView(rootView: TabBarView(catalog: catalog, prefs: .shared, onHoverChange: { _ in }))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 80), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window

        func settle() async {
            var last: [String: CGRect] = [:]
            var stable = 0
            // 宽度是「画出来 → 量 → 回填」，要跑几轮才定下来；连续几轮没变才算数
            for _ in 0..<100 {
                catalog.barWidth = catalog.preferredWidth
                window.setContentSize(NSSize(width: catalog.barWidth, height: TTLayout.barHeight))
                host.layoutSubtreeIfNeeded()
                try? await Task.sleep(for: .milliseconds(50))
                stable = !catalog.tabFrames.isEmpty && catalog.tabFrames == last ? stable + 1 : 0
                last = catalog.tabFrames
                if stable >= 5 { break }
            }
            guard stable >= 5 else {
                FileHandle.standardError.write(Data("排版没有定下来：\(last)\n".utf8))
                exit(1)
            }
        }

        Task { @MainActor in
            if CommandLine.arguments.contains("--from-other-look") {
                let target = Preferences.shared.look
                var other = target.applying(target.apps.showNames ? .largeIcons : .compact)
                (other.scale, other.gap, other.apps.windowNameCap) = (0.8, 24, 60)
                LiveLook.shared.edit { $0 = other }
                catalog.reexpand()
                await settle()
                LiveLook.shared.edit { $0 = target }
                catalog.reexpand()
            }
            await settle()
            write(catalog, to: path)
            exit(0)
        }
    }

    private static func write(_ catalog: AppCatalog, to path: String) {
        func round2(_ v: CGFloat) -> Double { (Double(v) * 100).rounded() / 100 }
        var frames: [String: [Double]] = [:]
        // 小工具的 id 换成「种类 + 由左到右第几颗」：之后 id 的写法改了，数字照样能比
        var count: [String: Int] = [:]
        var renamed: [(from: String, to: String)] = []
        let widgets = Preferences.shared.look.items.map(\.kind).filter(\.isWidget).compactMap { kind in
            catalog.tabFrames[kind.hitID].map { (kind.hitID, kind.folderID == nil ? kind.rawValue : "folder", $0.minX) }
        }
        for (id, name, _) in widgets.sorted(by: { $0.2 < $1.2 }) {
            count[name, default: 0] += 1
            renamed.append((id, "\(name)\(count[name]!)"))
        }
        for (id, r) in catalog.tabFrames {
            let rule = renamed.first { id.hasPrefix($0.from) }
            let key = rule.map { $0.to + id.dropFirst($0.from.count) } ?? id
            frames[key] = [round2(r.minX), round2(r.minY), round2(r.width), round2(r.height)]
        }
        let metrics = catalog.layoutMetrics(.current)
        var buttons: [String: Double] = [:]
        for entry in catalog.groups.flatMap(\.entries) {
            buttons[entry.id] = round2(entry.window == nil ? metrics.appButton(entry)
                                                           : metrics.windowButton(entry, metrics.titleCap))
        }
        let json: [String: Any] = ["barWidth": round2(catalog.barWidth), "barHeight": round2(TTLayout.barHeight),
                                   "fixed": round2(metrics.fixed), "buttons": buttons, "frames": frames]
        let data = try! JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        let file = URL(fileURLWithPath: path)
        try! data.write(to: file)
        // 搬迁出来的长相和内容，给人看的（不比对）
        let prefs = Preferences.shared
        let items = prefs.look.items.map { ($0.joinsPrevious ? "+" : "") + $0.kind.rawValue }.joined(separator: " ")
        try! "\(prefs.look.name): \(items)\n內容: \(prefs.contentLibrary.current.name)\n"
            .write(to: file.deletingPathExtension().appendingPathExtension("look.txt"), atomically: true, encoding: .utf8)
    }
}
