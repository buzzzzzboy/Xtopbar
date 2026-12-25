import SwiftUI
import AppKit
import Combine

/// 预览里淡色的元件，此刻为什么不在工作列上
enum HiddenReason: String {
    case noPlayer = "播放器沒開，現在不會顯示"
    case noFolder = "目前的內容沒有這個資料夾"
    case noRoom = "這塊螢幕放不下"
}

private struct IsLookPreviewKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// 画在设定页的预览里，不是真的工作列：毛玻璃要透出窗口里的桌布图，不是窗口后面
    var isLookPreview: Bool {
        get { self[IsLookPreviewKey.self] }
        set { self[IsLookPreviewKey.self] = newValue }
    }
}

/// 预览用的那份工作列内容，跟着长相、内容、播放器和设定窗口所在的屏幕更新
@MainActor
final class LookPreviewModel: ObservableObject {
    let catalog = BarDemo.previewCatalog()
    private var available: CGFloat = 0
    private var changes: AnyCancellable?

    init() {
        catalog.onLayoutNeeded = { [weak self] in self?.updateWidth() }
        let prefs = Preferences.shared, center = NotificationCenter.default
        func signal<P: Publisher>(_ p: P) -> AnyPublisher<Void, Never> where P.Failure == Never {
            p.map { _ in }.eraseToAnyPublisher()
        }
        // 发布的当下新值还没写进去，下一轮再读
        changes = Publishers.MergeMany([
            signal(prefs.$lookLibrary), signal(LiveLook.shared.$value), signal(prefs.$contentLibrary),
            signal(prefs.$startFolders), signal(prefs.$salary), signal(NowPlaying.shared.$playerRunning),
            signal(center.publisher(for: NSWindow.didChangeScreenNotification)),
            signal(center.publisher(for: NSApplication.didChangeScreenParametersNotification)),
        ])
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.relayout() }
    }

    func fit(into width: CGFloat) {
        guard width != available else { return }
        available = width
        relayout()
    }

    /// 拖动中的暂时排列；nil = 照长相
    func show(items: [LookItem]?, lifted: LookItem.Kind?) {
        guard catalog.preview?.items != items || catalog.preview?.lifted != lifted else { return }
        catalog.preview?.items = items
        catalog.preview?.lifted = lifted
        relayout()
    }

    private func relayout() {
        guard available > 0 else { return }
        // 放不放得下照设定窗口所在的那块屏算，和那块屏上的工作列同一个上限
        if let screen = SettingsWindowController.shared.screen ?? NSScreen.main {
            catalog.maxBarWidth = screen.usableFrame.width - 24
        }
        catalog.refresh()
        catalog.fitPreview(into: available)
        updateWidth()
    }

    private func updateWidth() {
        let width = catalog.preferredWidth
        if abs(width - catalog.barWidth) > 0.5 { catalog.barWidth = width }
    }
}

/// 长相页上面的大预览：和真工作列同一套画面，底下垫一张桌布图。点元件 = 选取，拖元件 = 换位置，拖出去 = 移除。
/// 只在长相页、设定窗口开着时存在，离开就整个拆掉（CPU 取样和秒针跟着停）
struct LookPreview: View {
    @ObservedObject var prefs: Preferences
    @Binding var selection: LookItem.Kind

    @StateObject private var model = LookPreviewModel()
    @ObservedObject private var live = LiveLook.shared
    /// 各元件的位置，原点是条的左上角
    @State private var frames: [String: CGRect] = [:]
    @State private var drag: Drag?

    private struct Drag {
        let kind: LookItem.Kind
        /// 开拖那一刻的排列、其他元件的中心点、条的左缘：之后都照这份算，不会自己追自己
        let base: [LookItem]
        let otherCenters: [CGFloat]
        let originX: CGFloat
        var location: CGPoint
        var index: Int
        var outside: Bool

        /// 现在放开会变成什么排列。App 按钮区不能移除，拖出去就弹回原位
        func apply(to items: [LookItem]) -> [LookItem] {
            if outside { return LookEditing.remove(kind, from: items) }
            return LookEditing.move(kind, to: index, in: items)
        }
    }

    private static let height: CGFloat = 150
    /// 拖出预览多远放开算移除
    private static let removeDistance: CGFloat = 40

    var body: some View {
        GeometryReader { geo in
            ZStack {
                wallpaper
                PreviewBar(catalog: model.catalog, prefs: prefs)
                    .opacity(prefs.look.idleOpacity)
                    // 只看不碰：点选和拖曳由外层处理，也不会跳出悬停提示和右键菜单
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .onPreferenceChange(TabFramesKey.self) { frames = $0 }
                    .overlay(alignment: .topLeading) { elements }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .bottom) { reason }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .gesture(dragGesture(in: geo.size))
            .overlay(alignment: .topLeading) { chip(maxX: geo.size.width - 100) }
            .onChange(of: geo.size.width, initial: true) { _, width in model.fit(into: width - 40) }
        }
        .frame(height: Self.height)
        .onDisappear { model.show(items: nil, lifted: nil) }
    }

    /// 不读使用者的桌布档：桌布放在「桌面」或「文件」时会跳权限询问
    private var wallpaper: some View {
        MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.42, 0.6], [1, 0.5], [0, 1], [0.5, 1], [1, 1],
        ], colors: [
            Color(red: 0.16, green: 0.30, blue: 0.62), Color(red: 0.26, green: 0.52, blue: 0.82), Color(red: 0.52, green: 0.74, blue: 0.90),
            Color(red: 0.32, green: 0.26, blue: 0.62), Color(red: 0.72, green: 0.46, blue: 0.70), Color(red: 0.96, green: 0.70, blue: 0.56),
            Color(red: 0.13, green: 0.16, blue: 0.40), Color(red: 0.44, green: 0.28, blue: 0.58), Color(red: 0.88, green: 0.48, blue: 0.44),
        ])
    }

    // MARK: - 元件的位置

    private var kinds: [LookItem.Kind] { prefs.look.items.map(\.kind) }

    private func frame(of kind: LookItem.Kind) -> CGRect? {
        guard kind == .apps else { return frames[kind.hitID] }
        let ids = model.catalog.groups.flatMap(\.entries).map(\.id)
        let buttons = ids.compactMap { frames[$0] }.reduce(CGRect.null) { $0.union($1) }
        return buttons.isNull ? nil : buttons
    }

    /// 选取框，还有给旁白用的按钮（画面本身对旁白是藏起来的）
    private var elements: some View {
        ZStack(alignment: .topLeading) {
            ForEach(kinds) { kind in
                if let frame = frame(of: kind) {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white, lineWidth: 2)
                        .shadow(color: .black.opacity(0.5), radius: 1.5)
                        .opacity(kind == selection ? 1 : 0)
                        .frame(width: frame.width + 8, height: frame.height + 8)
                        .contentShape(Rectangle())
                        .accessibilityElement()
                        .accessibilityLabel(kind.title)
                        .accessibilityValue(model.catalog.preview?.hidden[kind]?.rawValue ?? "")
                        .accessibilityAddTraits(kind == selection ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { selection = kind }
                        .offset(x: frame.minX - 4, y: frame.minY - 4)
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// 选取的元件此刻不在工作列上：写出原因
    @ViewBuilder
    private var reason: some View {
        PreviewReason(catalog: model.catalog, kind: selection)
            .padding(.bottom, 8)
    }

    /// 拖着的时候跟在指针旁边的小标签。靠右时停住，不会被窗口边缘切掉
    @ViewBuilder
    private func chip(maxX: CGFloat) -> some View {
        if let drag {
            let removing = drag.outside && drag.kind != .apps
            Label(removing ? "放開就移除" : drag.kind.title, systemImage: removing ? "minus.circle.fill" : drag.kind.symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(removing ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
                .fixedSize()
                .offset(x: min(drag.location.x + 12, maxX), y: drag.location.y + 12)
                .allowsHitTesting(false)
        }
    }

    // MARK: - 点选与拖曳

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if drag == nil {
                    guard let started = begin(value, in: size) else { return }
                    drag = started
                }
                guard var drag else { return }
                drag.location = value.location
                drag.index = LookEditing.dropIndex(x: value.location.x - drag.originX, otherCenters: drag.otherCenters)
                let stage = CGRect(origin: .zero, size: size)
                drag.outside = !stage.insetBy(dx: -Self.removeDistance, dy: -Self.removeDistance).contains(value.location)
                self.drag = drag
                withAnimation(.snappy(duration: 0.22)) { model.show(items: drag.apply(to: drag.base), lifted: drag.kind) }
            }
            .onEnded { _ in
                guard let drag else { return }
                self.drag = nil
                // 先写回再收掉暂时的排列，中间不会闪回旧的样子。整次拖曳只写这一次
                prefs.editLook { $0.items = drag.apply(to: $0.items) }
                model.show(items: nil, lifted: nil)
            }
    }

    /// 按下 = 选取；移动超过 4 pt 才开始拖
    private func begin(_ value: DragGesture.Value, in size: CGSize) -> Drag? {
        let catalog = model.catalog
        let origin = CGPoint(x: (size.width - catalog.barWidth) / 2, y: (size.height - catalog.metrics.barHeight) / 2)
        let start = CGPoint(x: value.startLocation.x - origin.x, y: value.startLocation.y - origin.y)
        // App 按钮四周的留白也算在它身上
        func hit(_ kind: LookItem.Kind) -> Bool {
            frame(of: kind)?.insetBy(dx: kind == .apps ? -12 : 0, dy: kind == .apps ? -8 : 0).contains(start) == true
        }
        guard let kind = kinds.first(where: { $0 != .apps && hit($0) }) ?? (hit(.apps) ? .apps : nil) else { return nil }
        if selection != kind { selection = kind }
        guard hypot(value.translation.width, value.translation.height) >= 4 else { return nil }
        let items = prefs.look.items
        return Drag(kind: kind, base: items,
                    otherCenters: items.compactMap { $0.kind == kind ? nil : frame(of: $0.kind)?.midX },
                    originX: origin.x, location: value.location,
                    index: items.firstIndex { $0.kind == kind } ?? 0, outside: false)
    }
}

/// 观察 catalog：条宽、暂时排列变了要重画
private struct PreviewBar: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences

    var body: some View {
        TabBarView(catalog: catalog, prefs: prefs, onHoverChange: { _ in })
            .environment(\.isLookPreview, true)
    }
}

private struct PreviewReason: View {
    @ObservedObject var catalog: AppCatalog
    let kind: LookItem.Kind

    var body: some View {
        if let reason = catalog.preview?.hidden[kind] {
            Label(reason.rawValue, systemImage: "eye.slash")
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule())
        }
    }
}
