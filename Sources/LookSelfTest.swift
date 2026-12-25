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

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
