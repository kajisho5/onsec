import Foundation
import Observation
import OnSecCore

/// ストップウォッチの操作と保存。押した時刻は、時計と同じ「同期した時刻」で残す。
/// 計っている途中でアプリを閉じても、開き直すと続きから出る。
@MainActor
@Observable
final class StopwatchStore {
    private static let key = "onsec.stopwatch.v1"
    private static let openKey = "onsec.stopwatchOpen"

    private(set) var watch: Stopwatch
    /// ストップウォッチを出しているか（最後の状態を覚えておく）
    var isOpen: Bool {
        didSet { if !isDemo { UserDefaults.standard.set(isOpen, forKey: Self.openKey) } }
    }

    /// 画面写真用の見本を出しているか。見本の状態は端末に残さない
    @ObservationIgnored private var isDemo = false

    @ObservationIgnored private let time: TimeService

    init(time: TimeService) {
        self.time = time
        isOpen = UserDefaults.standard.bool(forKey: Self.openKey)
        var w = Stopwatch()
        if let raw = UserDefaults.standard.data(forKey: Self.key) {
            do {
                w = try JSONDecoder().decode(Stopwatch.self, from: raw)
            } catch {
                print("onsec: ストップウォッチの記録を読めませんでした: \(error)")
            }
        }
        w.resume(mono: TimeService.mono(), wall: Self.wall())
        watch = w
        #if DEBUG
        if let demo = DebugHarness.stopwatchDemo(now: time.now()) {
            isDemo = true
            watch = demo
            isOpen = true
        }
        #endif
    }

    func elapsed() -> Double { watch.elapsed(mono: TimeService.mono()) }

    func startOrStop() {
        let mono = TimeService.mono(), now = time.now()
        if watch.isRunning {
            watch.stop(mono: mono, clockMs: now, trusted: trusted)
        } else {
            watch.start(mono: mono, wall: Self.wall(), clockMs: now, trusted: trusted)
        }
        save()
    }

    func lap() {
        watch.lap(mono: TimeService.mono(), clockMs: time.now(), trusted: trusted)
        save()
    }

    func reset() {
        watch.reset()
        save()
    }

    /// 一度でも時刻を合わせられていれば、押した時刻を信じてよい
    private var trusted: Bool { time.estimate != nil }

    private static func wall() -> Double { Date().timeIntervalSince1970 * 1000 }

    private func save() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(watch), forKey: Self.key)
        } catch {
            print("onsec: ストップウォッチの記録を保存できませんでした: \(error)")
        }
    }
}
