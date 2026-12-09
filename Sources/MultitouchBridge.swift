import AppKit

/// 執行期綁定私有的 MultitouchSupport.framework（移植自 Lunchnpai）。
/// 每一幀把「正在接觸」的觸點交到主執行緒。
///
/// 型別定義在 `MultitouchSupport.h`（build.sh 用 -import-objc-header 帶進來）。
/// 框架或符號找不到（macOS 大版本改了私有 API）就 init 失敗回 nil，手勢功能靜默停用。
@MainActor
final class MultitouchBridge {
    var onFrame: (([TouchPoint], TimeInterval) -> Void)?

    private let handle: UnsafeMutableRawPointer
    private let createList: MTDeviceCreateListFn
    private let registerCallback: MTRegisterContactFrameCallbackFn
    private let unregisterCallback: MTUnregisterContactFrameCallbackFn
    private let deviceStart: MTDeviceStartFn
    private let deviceStop: MTDeviceStopFn
    private var deviceList: CFArray?
    private var devices: [MTDeviceRef] = []
    private(set) var isRunning = false
    var deviceCount: Int { devices.count }

    nonisolated(unsafe) private static weak var current: MultitouchBridge?
    nonisolated(unsafe) private static var lastCount: Int32 = 0
    /// 手指數門檻（= 設定的最少手指數）。低於它的幀在 callback 執行緒就丟掉，
    /// 日常一、二指操作不會叫醒主執行緒。規則見 `MultitouchDelivery`。
    nonisolated(unsafe) static var deliveryThreshold: Int32 = 4
    /// 除錯模式下每 15 幀記一次原始觸點；start() 時讀一次，不在每幀查檔案
    nonisolated(unsafe) private static var debugLogging = false
    nonisolated(unsafe) private static var debugFrame = 0

    init?() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW) else {
            TTLog("multitouch dlopen failed: \(String(cString: dlerror()))")
            return nil
        }
        func sym<T>(_ name: String, as type: T.Type) -> T? {
            guard let p = dlsym(h, name) else { TTLog("multitouch missing symbol \(name)"); return nil }
            return unsafeBitCast(p, to: type)
        }
        guard let cl = sym("MTDeviceCreateList", as: MTDeviceCreateListFn.self),
              let reg = sym("MTRegisterContactFrameCallback", as: MTRegisterContactFrameCallbackFn.self),
              let unreg = sym("MTUnregisterContactFrameCallback", as: MTUnregisterContactFrameCallbackFn.self),
              let start = sym("MTDeviceStart", as: MTDeviceStartFn.self),
              let stop = sym("MTDeviceStop", as: MTDeviceStopFn.self) else {
            dlclose(h)
            return nil
        }
        handle = h
        createList = cl
        registerCallback = reg
        unregisterCallback = unreg
        deviceStart = start
        deviceStop = stop
    }

    func start() {
        guard !isRunning else { return }
        Self.current = self
        Self.lastCount = 0
        Self.debugLogging = ProcessInfo.processInfo.environment["XTOPBAR_DEBUG"] != nil
            || FileManager.default.fileExists(atPath: "/tmp/xtopbar.debug")
        guard let list = createList()?.takeRetainedValue() else {
            TTLog("multitouch no devices")
            return
        }
        deviceList = list
        devices = (list as NSArray).map { Unmanaged.passUnretained($0 as AnyObject).toOpaque() }
        for dev in devices {
            registerCallback(dev, multitouchFrameCallback)
            let rc = deviceStart(dev, 0)
            if rc != 0 { TTLog("multitouch MTDeviceStart returned \(rc)") }
        }
        isRunning = true
        TTLog("multitouch started on \(devices.count) device(s)")
    }

    func stop() {
        guard isRunning else { return }
        for dev in devices {
            _ = deviceStop(dev)
            unregisterCallback(dev, multitouchFrameCallback)
        }
        devices = []
        deviceList = nil
        isRunning = false
        TTLog("multitouch stopped")
    }

    /// 重新列舉裝置（睡眠喚醒後）
    func restart() {
        stop()
        start()
    }

    nonisolated fileprivate static func handleRawFrame(_ touches: UnsafeMutablePointer<MTTouch>?, count: Int32, timestamp: Double) {
        var points: [TouchPoint] = []
        if let touches, count > 0 {
            for i in 0..<Int(count) {
                let t = touches[i]
                guard t.state == MTTouchStateTouching.rawValue || t.state == MTTouchStateMakeTouch.rawValue else { continue }
                let x = Double(t.normalized.position.x), y = Double(t.normalized.position.y)
                guard x.isFinite, y.isFinite, x >= -0.05, x <= 1.05, y >= -0.05, y <= 1.05 else { continue }
                points.append(TouchPoint(x: x, y: y))
            }
        }
        let n = Int32(points.count)
        if debugLogging, n >= deliveryThreshold {
            debugFrame += 1
            if debugFrame % 15 == 0 {
                let pts = points.map { String(format: "(%.3f,%.3f)", $0.x, $0.y) }.joined(separator: " ")
                TTLog("multitouch raw n=\(count) touching=\(n) \(pts)")
            }
        }
        guard MultitouchDelivery.shouldDeliver(count: n, previous: lastCount, threshold: deliveryThreshold) else { return }
        lastCount = n
        DispatchQueue.main.async {
            MainActor.assumeIsolated { current?.onFrame?(points, timestamp) }
        }
    }
}

private let multitouchFrameCallback: MTContactCallbackFunction = { _, touches, count, timestamp, _ in
    MultitouchBridge.handleRawFrame(touches, count: count, timestamp: timestamp)
    return 0
}
