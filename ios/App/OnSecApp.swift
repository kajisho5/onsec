import OnSecCore
import SwiftUI

/// onsec（現場時計）。時刻サーバーと秒まで合わせた時計を、全画面に出す。
/// 画面はすべて SwiftUI（Web の画面は使わない）。時刻だけ時刻サーバー（Web 版と同じもの）に問い合わせる。
@main
struct OnSecApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var time: TimeService
    @State private var stopwatch: StopwatchStore
    @State private var zones = ZoneStore()
    @State private var store: AppearanceStore
    @State private var battery = BatteryMonitor()
    @State private var tone: ToneEngine
    @Environment(\.scenePhase) private var phase

    init() {
        #if DEBUG
        DebugHarness.prepare()
        #endif
        let time = TimeService()
        _time = State(initialValue: time)
        _stopwatch = State(initialValue: StopwatchStore(time: time))
        _tone = State(initialValue: ToneEngine(time: time))
        _store = State(initialValue: AppearanceStore())
    }

    var body: some Scene {
        WindowGroup {
            ClockScreen(time: time, zones: zones, store: store, battery: battery, stopwatch: stopwatch, tone: tone, orientation: OrientationLock.shared)
                .onAppear {
                    OrientationLock.shared.apply()
                    time.start()
                }
                .onChange(of: phase, initial: true) { _, now in
                    // 時計を出している間は、画面が自動で消えないようにする
                    UIApplication.shared.isIdleTimerDisabled = (now == .active)
                    tone.foreground = now != .background
                    // 前に戻ってきたら、すぐ合わせ直す
                    if now == .active { time.sync() }
                }
        }
    }
}
