import AppKit

/// `--test-look-storage`：长相、内容和 `Preferences` 接起来的地方跑一遍（存档、换套、复原、资料夹小工具），印出结果就结束。
/// 一定要配 `--defaults-suite`，不然会改到真正的设定。由 `scripts/test-look-storage.sh` 呼叫；
/// 单独的规则在 `scripts/test-widgets.sh`
@MainActor
enum LookSelfTest {
    private static var failures = 0

    private static func check(_ ok: Bool, _ name: String) {
        if !ok { failures += 1 }
        print("\(ok ? "PASS" : "FAIL") \(name)")
    }

    static func run(suite: String) -> Never {
        let prefs = Preferences.shared, live = LiveLook.shared
        let store = UserDefaults(suiteName: suite)!
        func savedLooks() -> [Look] {
            store.data(forKey: "looks").flatMap { try? JSONDecoder().decode([Look].self, from: $0) } ?? []
        }
        func savedContents() -> [ContentSet] {
            store.data(forKey: "contents").flatMap { try? JSONDecoder().decode([ContentSet].self, from: $0) } ?? []
        }

        // 第一次启动：搬迁完马上存好，旧 key 还在
        check(savedLooks() == prefs.lookLibrary.looks && prefs.lookLibrary.looks.count == 3
              && store.string(forKey: "currentLookID") == prefs.lookLibrary.currentID.uuidString, "migrationIsSaved")
        check(savedContents() == prefs.contentLibrary.sets && prefs.contentLibrary.current.name == "平常"
              && store.object(forKey: "startFolders") != nil, "contentIsSaved")

        // 拖动中只有临时长相在变，放开才存，而且算一步
        prefs.tracksLookHistory = true
        let original = prefs.lookLibrary
        live.edit { $0.height = 50 }
        live.edit { $0.height = 60 }
        check(prefs.look.height == 60 && prefs.lookLibrary == original, "liveEditStaysTemporary")
        live.commit()
        check(live.value == nil && prefs.look.height == 60 && savedLooks()[0].height == 60, "commitSaves")
        prefs.undoLooks()
        check(prefs.lookLibrary == original && !prefs.lookHistory.canUndo && prefs.lookHistory.canRedo, "oneDragIsOneStep")

        // 拖到一半换套：先存回原本那套
        let first = original.currentID, second = original.looks[1].id
        live.edit { $0.gap = 20 }
        prefs.editLooks { $0.select(second) }
        check(live.value == nil && prefs.look.id == second && prefs.look.gap == 5
              && prefs.lookLibrary.looks[0].gap == 20, "switchDuringDragKeepsLooksApart")
        prefs.editLooks { $0.select(first) }
        let steps = prefs.lookHistory
        prefs.editLooks { $0.select(first) }
        check(steps.canUndo && prefs.lookLibrary.currentID == first, "noopEditIsHarmless")

        // 换内容：固定项整组换掉，两套互不影响，换内容不动长相
        let folder = prefs.startFolders[0].id, home = prefs.contentLibrary.currentID
        let looks = prefs.lookLibrary
        let mail = PinnedApp(bundleID: "com.apple.mail", path: "/System/Applications/Mail.app", name: "郵件")
        prefs.dockPins = [mail]
        prefs.editContents { $0.duplicate(home) }
        prefs.startFolders = []
        prefs.dockPins = []
        prefs.hiddenApps = ["a": "A"]
        let away = prefs.contentLibrary.currentID
        prefs.selectContent(home)
        check(prefs.dockPins == [mail] && prefs.startFolders.contains { $0.id == folder } && prefs.hiddenApps.isEmpty, "selectContentSwapsAll")
        check(savedContents().first { $0.id == away }?.hiddenApps == ["a": "A"] && prefs.lookLibrary == looks
              && prefs.look.contains(.folder(folder)), "otherSetKeepsItsOwn")
        prefs.selectContent(away)
        check(prefs.dockPins.isEmpty && prefs.hiddenApps == ["a": "A"] && prefs.look.contains(.folder(folder)), "folderWidgetStaysWhileReferenced")

        // 资料夹从所有内容里消失：小工具跟着清掉，复原也叫不回来
        prefs.editLook { $0.gap = 12 }
        prefs.editContents { $0.remove(home) }
        check(!prefs.lookLibrary.looks.contains { $0.contains(.folder(folder)) }, "folderGoneEverywherePrunesWidgets")
        prefs.undoLooks()
        check(prefs.look.gap == 20 && !prefs.look.contains(.folder(folder)), "undoDoesNotReviveFolder")

        // 关掉设定窗口：复原记录清空，之后的改动不记
        prefs.tracksLookHistory = false
        prefs.editLook { $0.gap = 8 }
        check(!prefs.lookHistory.canUndo && !prefs.lookHistory.canRedo && prefs.look.gap == 8, "historyOnlyWhileTracking")

        // 预览：长相里的元件全部画出来，此刻工作列上看不见的附上原因；真工作列照旧不画
        let elsewhere = StartFolder(id: UUID(), name: "別套的", apps: [])
        prefs.startFolders = [elsewhere]
        prefs.editContents { $0.duplicate($0.currentID) }
        prefs.startFolders = []
        let kinds: [LookItem.Kind] = [.start, .apps, .nowPlaying, .folder(elsewhere.id), .clock]
        prefs.editLook { $0.items = kinds.map { LookItem(kind: $0) } }
        let preview = BarDemo.previewCatalog(), bar = BarDemo.catalog()
        (preview.maxBarWidth, bar.maxBarWidth) = (1800, 1800)
        preview.refresh()
        let playing = NowPlaying.shared.playerRunning
        check(preview.pieces().flatMap(\.kinds) == kinds, "previewDrawsEverything")
        check(bar.pieces().flatMap(\.kinds) == (playing ? [.start, .apps, .nowPlaying, .clock] : [.start, .apps, .clock]), "barDrawsOnlyVisible")
        check(preview.preview?.hidden == (playing ? [.folder(elsewhere.id): .noFolder]
                                                  : [.nowPlaying: .noPlayer, .folder(elsewhere.id): .noFolder]), "previewExplainsHidden")
        preview.maxBarWidth = 120
        preview.refresh()
        check(preview.preview?.hidden[.clock] == .noRoom && preview.preview?.hidden[.start] == nil, "previewExplainsNoRoom")

        // 太宽就整条等比缩小，长相本身不变；放得下就照原样
        preview.maxBarWidth = 1800
        preview.refresh()
        let scale = prefs.look.scale
        preview.fitPreview(into: 500)
        check(preview.preferredWidth <= 500 && preview.preferredWidth > 440 && prefs.look.scale == scale, "previewShrinksToFit")
        preview.fitPreview(into: 5000)
        check(preview.preview?.scale == 1 && preview.metrics == .current, "previewKeepsNaturalSize")

        // 拖动中的排列只在预览里，放开才写回
        preview.preview?.items = LookEditing.move(.clock, to: 0, in: prefs.look.items)
        check(preview.pieces().first?.kinds == [.clock] && bar.pieces().first?.kinds == [.start], "previewDragStaysLocal")

        // 换内容前先通知（浮窗可能正开着一个新内容里没有的资料夹）：那一刻栏位还是旧的；改名不算换
        prefs.startFolders = [elsewhere]
        var foldersAtSwitch: [[UUID]] = []
        let watch = prefs.willSwitchContent.sink { foldersAtSwitch.append(prefs.startFolders.map(\.id)) }
        prefs.editContents { $0.rename($0.currentID, "改名") }
        check(foldersAtSwitch.isEmpty, "renameIsNotSwitch")
        prefs.editContents { $0.addEmpty() }
        check(foldersAtSwitch == [[elsewhere.id]] && prefs.startFolders.isEmpty, "announcesBeforeSwitch")
        prefs.editContents { $0.remove($0.currentID) }
        check(foldersAtSwitch.count == 2, "removingCurrentIsSwitch")
        watch.cancel()

        // ⌘Z：注音这类输入法开着时，同一颗键不带修饰键读到的是「ㄈ」
        func undoKey(_ characters: String, plain: String, _ flags: NSEvent.ModifierFlags) -> Bool? {
            LookSettingsPage.undoKey(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                                                      context: nil, characters: characters, charactersIgnoringModifiers: plain,
                                                      isARepeat: false, keyCode: 6)!)
        }
        check(undoKey("z", plain: "z", .command) == false && undoKey("Z", plain: "Z", [.command, .shift]) == true
              && undoKey("z", plain: "z", []) == nil && undoKey("Ω", plain: "z", [.command, .option]) == nil, "undoKeys")
        check(undoKey("z", plain: "ㄈ", .command) == false && undoKey("z", plain: "ㄈ", [.command, .shift]) == true, "undoKeysWithZhuyin")

        // 条上有没有东西：每秒问 60 次，要和画出来的一致，而且不能每次都去量小工具的字
        let folderNow = StartFolder(id: UUID(), name: "很長很長的資料夾名稱會頂到上限", apps: [])
        prefs.startFolders = [folderNow]
        let empty = AppCatalog()
        var agrees = true
        for kinds: [LookItem.Kind] in [[.apps], [.apps, .folder(elsewhere.id)], [.start, .apps], [.apps, .clock],
                                       [.apps, .nowPlaying], [.apps, .folder(folderNow.id)], [.apps, .salary, .folder(folderNow.id)]] {
            prefs.editLook { $0.items = kinds.map { LookItem(kind: $0) } }
            for catalog in [empty, bar] where catalog.hasContent == catalog.pieces().isEmpty { agrees = false }
        }
        check(agrees, "hasContentMatchesPieces")
        let started = ProcessInfo.processInfo.systemUptime
        for _ in 0..<2000 { _ = empty.hasContent }
        let each = (ProcessInfo.processInfo.systemUptime - started) / 2000 * 1_000_000
        check(each < 10, "hasContentIsCheap（\(String(format: "%.1f", each)) µs）")

        // 纯色材质：执行中换深浅色，底色跟着换，不然会变成黑字配黑底
        let backdrop = BackdropView()
        backdrop.apply(style: .solid, radius: 8)
        func brightness(_ name: NSAppearance.Name) -> CGFloat {
            backdrop.appearance = NSAppearance(named: name)
            let color = backdrop.layer?.sublayers?.first?.backgroundColor.flatMap(NSColor.init(cgColor:))
            return color?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1
        }
        check(brightness(.darkAqua) < 0.4 && brightness(.aqua) > 0.8 && brightness(.darkAqua) < 0.4, "solidFollowsAppearance")

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
