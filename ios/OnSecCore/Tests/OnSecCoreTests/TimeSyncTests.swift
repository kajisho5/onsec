import Foundation
import Testing
@testable import OnSecCore

// Web の web/src/sync/timeSync.test.ts と同じ値で確かめる

@Suite struct EstimateTests {
    @Test func 往復が一番短い回を使い往復の真ん中をサーバー時刻とみなす() throws {
        let origin = 1_000_000.0
        // 本当の時刻 = origin + mono + 500（端末が 500ms 遅れている）
        let e = try #require(TimeSync.estimate([
            Sample(sentAt: 0, receivedAt: 200, serverTime: origin + 0 + 500 + 150),
            Sample(sentAt: 300, receivedAt: 320, serverTime: origin + 310 + 500),
            Sample(sentAt: 400, receivedAt: 480, serverTime: origin + 420 + 500),
        ], origin: origin))
        #expect(e.offsetMs == 500)
        #expect(e.errorMs == 10)
        #expect(e.at == 320)
    }

    @Test func 使える回がなければnil() {
        #expect(TimeSync.estimate([], origin: 0) == nil)
        #expect(TimeSync.estimate([Sample(sentAt: 10, receivedAt: 5, serverTime: 1)], origin: 0) == nil)
        #expect(TimeSync.estimate([Sample(sentAt: 0, receivedAt: 5, serverTime: .nan)], origin: 0) == nil)
    }
}

@Suite struct StatusTests {
    let e = Estimate(offsetMs: 0, errorMs: 12, at: 1000)

    @Test func 初回の問い合わせ前と一度も合わなかったとき() {
        #expect(TimeSync.status(nil, monoNow: 0, attempted: false) == .first)
        #expect(TimeSync.status(nil, monoNow: 0, attempted: true) == .unsynced)
    }

    @Test func 合わせた直後は同期済み経過に応じて誤差が増える() {
        guard case .synced(let err) = TimeSync.status(e, monoNow: 1000 + 60_000, attempted: true) else {
            Issue.record("同期済みになっていない")
            return
        }
        #expect(abs(err - (12 + 60_000 * TimeSync.driftPerMs)) < 1e-9)
    }

    @Test func 五分を超えると注意() {
        let s = TimeSync.status(e, monoNow: 1000 + TimeSync.staleAfterMs + 1, attempted: true)
        guard case .staleOld = s else { Issue.record("止まっている注意になっていない: \(s)"); return }
        #expect(s.level == .warn)
    }

    @Test func 誤差が50msを超えると注意() {
        var slow = e
        slow.errorMs = 90
        let s = TimeSync.status(slow, monoNow: 1000, attempted: true)
        guard case .staleSlow = s else { Issue.record("回線が遅い注意になっていない: \(s)"); return }
    }
}

/// 問い合わせの回数と単調時計をまねる
private final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var t = 0.0
    private var calls = 0
    func now() -> Double { lock.withLock { t } }
    func next(failOn: Int) throws -> Double {
        try lock.withLock {
            calls += 1
            if calls == failOn { throw TimeSyncError.unreachable }
            t += 40 // 往復 40ms
            return t - 20 + 1000 // 真ん中の時点で 1000ms 進んでいる
        }
    }
}

@Suite struct SyncOnceTests {
    @Test func 失敗した回は飛ばして推定する() async throws {
        let c = FakeClock()
        let e = try await TimeSync.syncOnce(rounds: 3, origin: 0, mono: { c.now() }, fetch: { try c.next(failOn: 2) })
        #expect(e.offsetMs == 1000)
        #expect(e.errorMs == 20)
    }

    @Test func 全部失敗したらエラーを投げる() async {
        await #expect(throws: TimeSyncError.badStatus(503)) {
            try await TimeSync.syncOnce(rounds: 2, origin: 0, mono: { 0 }, fetch: { throw TimeSyncError.badStatus(503) })
        }
    }

    @Test func サーバーの応答を読む() throws {
        #expect(try TimeSync.parseResponse(status: 200, body: Data(#"{"t":1765600000123}"#.utf8)) == 1_765_600_000_123)
        #expect(throws: TimeSyncError.badStatus(500)) { try TimeSync.parseResponse(status: 500, body: Data()) }
        #expect(throws: TimeSyncError.badBody) { try TimeSync.parseResponse(status: 200, body: Data(#"{"t":"x"}"#.utf8)) }
    }
}

/// 同期の途中でアプリが長く止められたときの時計（3 回目の問い合わせの前に 2 時間止まる）
private final class PausedClock: @unchecked Sendable {
    private var t: Double = 0
    private var calls = 0
    func now() -> Double { t }
    func next() -> Double {
        calls += 1
        if calls == 3 { t += 2 * 3_600_000 }
        // 止まる前の 2 回は往復 10ms、止まった後は往復 80ms
        let rtt: Double = calls <= 2 ? 10 : 80
        let server = 1_000_000 + t + rtt / 2
        t += rtt
        return server
    }
}

@Suite struct StaleSampleTests {
    @Test func 途中で長く止まったら止まる前の答えは使わない() async throws {
        let c = PausedClock()
        let e = try await TimeSync.syncOnce(rounds: 4, origin: 0, mono: { c.now() }, fetch: { c.next() })
        // 止まる前の答え（往復 10ms）のほうが速いが、2 時間前のものなので使わない
        #expect(e.errorMs == 40)
        #expect(c.now() - e.at <= TimeSync.maxSampleAgeMs)
    }
}
