import Foundation

// 四／五指捏合辨識（純邏輯，不碰 AppKit，可放進 scripts/test-widgets.sh 離線測）。
// 移植自 Lunchnpai（~/lunchnpai），註解保留原本的英文說明。

struct TouchPoint: Equatable, Sendable {
    var x: Double
    var y: Double
    init(x: Double, y: Double) { self.x = x; self.y = y }
}

enum PinchDirection: Equatable, Sendable {
    case pinchIn
    case pinchOut
}

/// What the recognizer reports for each frame.
enum PinchPhase: Equatable, Sendable {
    case none
    /// Fingers are moving; progress is 0...1 relative to the threshold.
    case changed(direction: PinchDirection, progress: Double)
    /// Gesture finished (threshold reached, or fingers lifted). `committed` says whether it counts.
    case ended(direction: PinchDirection, committed: Bool)
}

/// Interactive multi-finger pinch tracker. Reports continuous progress so the UI
/// can follow the fingers, commits when the threshold is crossed or when the
/// fingers lift with enough speed, and re-arms only after every finger lifts.
///
/// Four-finger swipes (switching Spaces, Mission Control) use the same fingers,
/// and the spacing between them wobbles as the hand slides, which used to read
/// as a pinch. A pinch moves the fingers toward/away from their centroid; a swipe
/// moves the centroid itself. So progress is only reported once the spread change
/// clearly dominates the centroid's travel, a gesture whose centroid travels far
/// is rejected as a swipe until every finger lifts, and a gesture never changes
/// direction once it has been claimed.
struct PinchRecognizer: Sendable {
    var threshold: Double
    var minFingers: Int
    var cooldown: TimeInterval
    /// Progress/second above which a lift commits even before the threshold.
    var flickVelocity: Double = 3.0
    var flickMinProgress: Double = 0.35
    /// Progress a gesture must reach before it is reported at all, so tiny
    /// jitter at the start of a swipe never makes the panel flicker in.
    var claimMinProgress: Double = 0.1
    /// Centroid travel (normalized trackpad units) beyond which a translation-
    /// dominated gesture is rejected as a swipe.
    var swipeMinTravel: Double = 0.05
    /// Travel counts as dominating when it exceeds the spread change times this.
    var swipeDominance: Double = 1.5

    private var startSpread: Double?
    private var startCentroid = TouchPoint(x: 0, y: 0)
    private var startCount = 0
    private var latched = false
    private var lastFire: TimeInterval = -.infinity
    private var lastProgress = 0.0
    private var lastDirection: PinchDirection?
    private var velocity = 0.0
    private var lastTime: TimeInterval?
    private var measured: (spread: Double, start: Double, travel: Double)?

    /// What the last frame measured, for the debug log.
    var diagnostics: String {
        guard let m = measured else { return "" }
        let swipeLike = m.travel > abs(m.spread - m.start) * swipeDominance
        return String(format: "spread=%.3f/%.3f travel=%.3f", m.spread, m.start, m.travel) + (swipeLike ? " swipe-like" : "")
    }

    init(threshold: Double = 0.3, minFingers: Int = 4, cooldown: TimeInterval = 0.5) {
        self.threshold = threshold
        self.minFingers = minFingers
        self.cooldown = cooldown
    }

    mutating func track(_ touches: [TouchPoint], at time: TimeInterval) -> PinchPhase {
        measured = nil
        if touches.count < minFingers {
            // Fingers lifting (or never enough): finish any tracked gesture.
            defer {
                resetGesture()
                if touches.isEmpty { latched = false }
            }
            guard !latched, let dir = lastDirection else { return .none }
            let commit = commitsOnLift
            if commit { lastFire = time; latched = true }
            return .ended(direction: dir, committed: commit)
        }

        if latched || time - lastFire < cooldown { return .none }

        let spread = Self.spread(touches)
        let centroid = Self.centroid(touches)
        guard let start = startSpread, startCount == touches.count else {
            let claimed = lastDirection
            if let dir = claimed, touches.count < startCount {
                // Fewer fingers than the gesture started with, while still at or
                // above the minimum: the hand is lifting. Resolve the gesture now
                // rather than treating the remaining fingers as a fresh baseline
                // (which silently discarded the progress and never emitted an end).
                let commit = commitsOnLift
                resetGesture()
                latched = true   // ignore the rest of this lift; cleared once every finger is up
                if commit { lastFire = time }
                return .ended(direction: dir, committed: commit)
            }
            // More fingers landed, or no gesture in progress yet: start a fresh baseline.
            resetGesture()
            startSpread = spread
            startCentroid = centroid
            startCount = touches.count
            lastTime = time
            // A finger landing mid-gesture changes the geometry: roll back whatever
            // was shown instead of leaving the panel half-presented.
            if let dir = claimed { return .ended(direction: dir, committed: false) }
            return .none
        }
        guard start > 0 else { return .none }
        let closing = 1 - spread / start   // > 0 fingers converging, < 0 spreading

        let travel = ((centroid.x - startCentroid.x) * (centroid.x - startCentroid.x)
                    + (centroid.y - startCentroid.y) * (centroid.y - startCentroid.y)).squareRoot()
        let swipeLike = travel > abs(spread - start) * swipeDominance
        measured = (spread, start, travel)
        if swipeLike && travel >= swipeMinTravel {
            // The hand is sliding, not pinching: ignore it until every finger lifts,
            // and roll back anything already shown.
            let shown = lastDirection
            resetGesture()
            latched = true
            if let dir = shown { return .ended(direction: dir, committed: false) }
            return .none
        }

        let direction: PinchDirection
        if let locked = lastDirection {
            direction = locked
        } else {
            guard !swipeLike, abs(closing) / threshold >= claimMinProgress else {
                // Not yet clearly a pinch: keep watching without reporting progress.
                lastTime = time
                return .none
            }
            // The direction is fixed for the rest of the gesture. Spacing that wobbles
            // back past the start just reads as zero progress; flipping to the
            // opposite direction would turn a half-shown panel into a "hide"
            // whose roll-back fully opens it.
            direction = closing > 0 ? .pinchIn : .pinchOut
            lastDirection = direction
            lastTime = nil
        }
        let progress = min(1, max(0, direction == .pinchIn ? closing : -closing) / threshold)
        if let lt = lastTime, time > lt {
            velocity = (progress - lastProgress) / (time - lt)
        } else {
            velocity = 0
        }
        lastTime = time
        lastProgress = progress

        if progress >= 1 {
            latched = true
            lastFire = time
            return .ended(direction: direction, committed: true)
        }
        return .changed(direction: direction, progress: progress)
    }

    private var commitsOnLift: Bool {
        lastProgress >= 1 || (lastProgress >= flickMinProgress && velocity >= flickVelocity)
    }

    private mutating func resetGesture() {
        startSpread = nil
        lastDirection = nil
        lastProgress = 0
        velocity = 0
        lastTime = nil
    }

    /// Convenience for callers that only care about committed gestures.
    mutating func process(_ touches: [TouchPoint], at time: TimeInterval) -> PinchDirection? {
        if case .ended(let d, true) = track(touches, at: time) { return d }
        return nil
    }

    static func centroid(_ touches: [TouchPoint]) -> TouchPoint {
        let n = Double(touches.count)
        return TouchPoint(x: touches.reduce(0) { $0 + $1.x } / n, y: touches.reduce(0) { $0 + $1.y } / n)
    }

    /// Mean distance from the centroid.
    static func spread(_ touches: [TouchPoint]) -> Double {
        let c = centroid(touches)
        return touches.reduce(0) { $0 + ((($1.x - c.x) * ($1.x - c.x)) + (($1.y - c.y) * ($1.y - c.y))).squareRoot() } / Double(touches.count)
    }
}

/// 多點觸控幀過濾（在 MultitouchSupport 的背景執行緒上跑）。
///
/// 手指數低於門檻、且上一幀也低於門檻的幀直接丟掉，日常一、二指操作不會叫醒主執行緒。
/// 但要放行「第一個掉到門檻以下的幀」和「全部抬起的空白幀」：手是一根根抬起的
/// （5 → 4 → 3 → 2 → 1 → 0），少了最後的空白幀，辨識器「一次手勢只觸發一次」的鎖
/// 永遠解不開，之後每次捏合都會被默默忽略。
enum MultitouchDelivery {
    static func shouldDeliver(count n: Int32, previous: Int32, threshold t: Int32) -> Bool {
        if n >= t || previous >= t { return true }
        return n == 0 && previous != 0
    }
}
