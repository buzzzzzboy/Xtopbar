import AppKit
import Combine

/// 菜单栏（状态栏）图标 + 下拉菜单。
///
/// 菜单在每次弹出前重建（`menuNeedsUpdate`），所以勾选状态永远是最新的，
/// 不需要在每次偏好变化时手动同步一堆 NSMenuItem 的 state。
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {

    private let statusItem: NSStatusItem
    private let prefs: Preferences
    /// 动作分发给所有条（开始菜单开在鼠标所在屏的那条上）
    private weak var controller: TabBarFleet?
    private var cancellables = Set<AnyCancellable>()

    init(prefs: Preferences, fleet: TabBarFleet) {
        self.prefs = prefs
        self.controller = fleet
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            let image = XtopbarIcon.statusBar()
            image.isTemplate = true
            button.image = image
            button.toolTip = "Xtopbar — Dock / App 切換條"
            TTLog("statusItem button ok image=\(image.size) visible=\(statusItem.isVisible)")
        } else {
            TTLog("statusItem button 為 nil")
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        applyVisibility()

        prefs.$showStatusItem
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyVisibility() }
            .store(in: &cancellables)
    }

    private func applyVisibility() {
        statusItem.isVisible = prefs.showStatusItem
    }

    // MARK: - 菜单

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        // 标题头（禁用项，纯展示）
        let header = NSMenuItem(title: "Xtopbar", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        add(to: menu,
            title: prefs.barEnabled ? "隱藏懸浮條" : "顯示懸浮條",
            action: #selector(toggleBar))

        if prefs.look.contains(.start) {
            add(to: menu, title: "開始選單", action: #selector(openStartMenu))
        }
        add(to: menu, title: "表情符號…", action: #selector(openEmojiPicker))
        add(to: menu, title: "設定…", action: #selector(openSettings), key: ",")

        // 有新版就把标题换成醒目的一行，点了直接弹更新框
        if case .available(let release) = Updater.shared.phase {
            add(to: menu, title: "有新版本 v\(release.version) →", action: #selector(checkUpdate))
        } else {
            add(to: menu, title: "檢查更新…", action: #selector(checkUpdate))
        }

        menu.addItem(.separator())

        // 换长相、换内容
        menu.addItem(savedSets("長相", prefs.lookLibrary.looks.map { ($0.id, $0.name) }, current: prefs.lookLibrary.currentID,
                               select: #selector(selectLook(_:)), edit: #selector(editLook)))
        menu.addItem(savedSets("內容", prefs.contentLibrary.sets.map { ($0.id, $0.name) }, current: prefs.contentLibrary.currentID,
                               select: #selector(selectContent(_:)), edit: #selector(editContent)))

        // 自动隐藏
        let delayMenu = NSMenu()
        for option in Preferences.delayOptions {
            let item = NSMenuItem(title: option.label,
                                  action: #selector(setDelay(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = option.value
            item.state = abs(prefs.hideDelay - option.value) < 0.001 ? .on : .off
            delayMenu.addItem(item)
        }
        let delayItem = NSMenuItem(title: "自動隱藏", action: nil, keyEquivalent: "")
        delayItem.submenu = delayMenu
        menu.addItem(delayItem)

        add(to: menu, title: "只顯示有視窗的 App",
            action: #selector(toggleOnlyWindowed),
            state: prefs.onlyWindowedApps)

        let previewMenu = NSMenu()
        for mode in PreviewMode.allCases {
            let item = NSMenuItem(title: mode.title,
                                  action: #selector(setPreviewMode(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = prefs.previewMode == mode ? .on : .off
            previewMenu.addItem(item)
        }
        let previewItem = NSMenuItem(title: "視窗預覽", action: nil, keyEquivalent: "")
        previewItem.submenu = previewMenu
        menu.addItem(previewItem)

        add(to: menu, title: "只顯示已開啟的視窗",
            action: #selector(toggleMinimized),
            state: prefs.hideMinimizedWindows)

        menu.addItem(.separator())

        // 权限：状态行禁用展示，下面两个按钮负责请求
        let perm = NSMenuItem(title: permissionSummary(), action: nil, keyEquivalent: "")
        perm.isEnabled = false
        menu.addItem(perm)
        add(to: menu, title: "請求螢幕錄製權限", action: #selector(requestScreen))
        add(to: menu, title: "請求輔助使用權限", action: #selector(requestAX))

        menu.addItem(.separator())
        add(to: menu, title: "重新整理列表", action: #selector(refresh))
        menu.addItem(.separator())
        add(to: menu, title: "結束 Xtopbar", action: #selector(quit), key: "q")
    }

    /// 子菜单：每一套一项，现在用的打勾，最后是「編輯…」
    private func savedSets(_ title: String, _ sets: [(id: UUID, name: String)], current: UUID,
                           select: Selector, edit: Selector) -> NSMenuItem {
        let submenu = NSMenu()
        for set in sets {
            let item = NSMenuItem(title: set.name, action: select, keyEquivalent: "")
            item.target = self
            item.representedObject = set.id
            item.state = set.id == current ? .on : .off
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        add(to: submenu, title: "編輯…", action: edit)
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    private func add(to menu: NSMenu,
                     title: String,
                     action: Selector,
                     key: String = "",
                     state: Bool? = nil) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if let state { item.state = state ? .on : .off }
        menu.addItem(item)
    }

    private func permissionSummary() -> String {
        let screen = ScreenCaptureEngine.hasPermission ? "✅" : "❌"
        let ax = WindowBridge.isTrusted ? "✅" : "❌"
        return "權限 — 螢幕錄製 \(screen) 輔助使用 \(ax)"
    }

    // MARK: - 动作

    @objc private func toggleBar() {
        prefs.barEnabled.toggle()
        controller?.applyBarEnabled()
    }

    @objc private func openStartMenu() {
        // 状态栏菜单还在收尾（模态跟踪刚结束），推到下一拍再弹，免得菜单一开就被当成"点外面"关掉
        DispatchQueue.main.async { [weak self] in self?.controller?.toggleStartMenu() }
    }

    @objc private func openEmojiPicker() {
        // 同开始菜单：等状态栏菜单收完再弹，免得被当成"点外面"关掉
        DispatchQueue.main.async { EmojiPickerController.shared.show() }
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func selectLook(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        prefs.editLooks { $0.select(id) }
    }

    @objc private func selectContent(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        prefs.selectContent(id)
    }

    @objc private func editLook() { SettingsWindowController.shared.show(page: .look) }
    @objc private func editContent() { SettingsWindowController.shared.show(page: .content) }

    @objc private func checkUpdate() {
        Updater.shared.checkInteractively()
    }

    @objc private func setDelay(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? Double else { return }
        prefs.hideDelay = value
        controller?.applyBarEnabled()   // 从「常驻」切回自动隐藏时要立刻收起
    }

    @objc private func toggleOnlyWindowed() {
        prefs.onlyWindowedApps.toggle()
    }

    @objc private func setPreviewMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = PreviewMode(rawValue: raw) else { return }
        prefs.previewMode = mode
        if mode == .off { controller?.dismissPreview() }
    }

    @objc private func toggleMinimized() {
        prefs.hideMinimizedWindows.toggle()
        controller?.dismissPreview()
    }

    @objc private func requestScreen() {
        controller?.requestScreenCapturePermission()
    }

    @objc private func requestAX() {
        controller?.requestAccessibilityPermission()
    }

    @objc private func refresh() {
        controller?.refreshCatalog()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
