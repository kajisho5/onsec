import Foundation
import Testing
@testable import OnSecCore

@Suite struct StopwatchTests {
    /// 2026-01-01 14:02:10.4（日本時間）
    private let t0 = 1_767_243_730_400.0
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    @Test func 開始から区切りと停止まで() {
        var w = Stopwatch()
        #expect(!w.isRunning && w.isEmpty)
        w.start(mono: 1000, wall: t0, clockMs: t0, trusted: true)
        #expect(w.isRunning)
        w.lap(mono: 95_500, clockMs: t0 + 94_500, trusted: true)
        w.stop(mono: 203_700, clockMs: t0 + 202_700, trusted: false)
        #expect(!w.isRunning)
        #expect(w.elapsed(mono: 999_999) == 202_700)
        #expect(w.marks.map(\.kind) == [.start, .lap, .stop])
        #expect(w.marks.map(\.splitMs) == [nil, 94_500, 108_200])
        #expect(w.marks.map(\.trusted) == [true, true, false])
        #expect(w.hasLaps)
    }

    @Test func 止めてから続きを計れる() {
        var w = Stopwatch()
        w.start(mono: 0, wall: t0, clockMs: t0, trusted: true)
        w.stop(mono: 5000, clockMs: t0 + 5000, trusted: true)
        w.start(mono: 60_000, wall: t0 + 60_000, clockMs: t0 + 60_000, trusted: true)
        #expect(w.elapsed(mono: 62_000) == 7000)
        w.lap(mono: 62_000, clockMs: t0 + 62_000, trusted: true)
        // 止まっていた間は、区間の長さに入れない
        #expect(w.marks.last?.splitMs == 2000)
    }

    @Test func 押せないときは何も変えない() {
        var w = Stopwatch()
        w.lap(mono: 0, clockMs: t0, trusted: true)
        w.stop(mono: 0, clockMs: t0, trusted: true)
        #expect(w == Stopwatch())
        w.start(mono: 0, wall: t0, clockMs: t0, trusted: true)
        let running = w
        w.start(mono: 10, wall: t0 + 10, clockMs: t0 + 10, trusted: true)
        w.reset()
        #expect(w == running)
        w.stop(mono: 10, clockMs: t0 + 10, trusted: true)
        w.reset()
        #expect(w == Stopwatch())
    }

    @Test func アプリを閉じても計り続ける() throws {
        var w = Stopwatch()
        w.start(mono: 500_000, wall: t0, clockMs: t0, trusted: true)
        var r = try JSONDecoder().decode(Stopwatch.self, from: JSONEncoder().encode(w))
        #expect(r == w)
        // 同じ起動のまま 10 秒後
        r.resume(mono: 510_000, wall: t0 + 10_000)
        #expect(r.elapsed(mono: 510_000) == 10_000)
        // 端末を再起動して 10 分後（単調時計は小さい値からになる）
        var b = w
        b.resume(mono: 30_000, wall: t0 + 600_000)
        #expect(b.elapsed(mono: 30_000) == 600_000)
        // 再起動のあと長く経って、単調時計が開始のときより大きいとき
        var c = w
        c.resume(mono: 900_000, wall: t0 + 7_200_000)
        #expect(c.elapsed(mono: 900_000) == 7_200_000)
    }

    @Test func 経過時間の表し方() {
        #expect(Stopwatch.elapsedLabel(0) == "0:00.00")
        #expect(Stopwatch.elapsedLabel(202_719) == "3:22.71")
        #expect(Stopwatch.elapsedLabel(3_802_710) == "1:03:22.71")
        #expect(Stopwatch.elapsedLabel(94_590, digits: 1) == "1:34.5")
        #expect(Stopwatch.elapsedLabel(-5) == "0:00.00")
    }

    @Test func 押した時刻の表し方() {
        #expect(Stopwatch.clockLabel(t0, tokyo, .h24) == "14:02:10.4")
        #expect(Stopwatch.clockLabel(t0, tokyo, .h12en) == "2:02:10.4 PM")
        #expect(Stopwatch.clockLabel(t0, tokyo, .h12ja) == "午後2:02:10.4")
    }
}
