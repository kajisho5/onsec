import Foundation

// 時刻合わせ（HTTP で NTP と同じ考え方をする）。Web の web/src/sync/timeSync.ts と同じ計算。
// 端末の単調時計（止まらず戻らない時計）に補正値を足して正しい時刻を出す。
// 端末の時計（Date）は使わないので、端末の時計を誰かが変えても表示はぶれない。

/// 1回の問い合わせの結果
public struct Sample: Equatable, Sendable {
    /// 問い合わせを送った時刻（単調時計, ms）
    public var sentAt: Double
    /// 応答を受け取った時刻（単調時計, ms）
    public var receivedAt: Double
    /// サーバーがリクエストを受け取った時刻（UNIX ms）
    public var serverTime: Double

    public init(sentAt: Double, receivedAt: Double, serverTime: Double) {
        self.sentAt = sentAt
        self.receivedAt = receivedAt
        self.serverTime = serverTime
    }
}

/// 合わせた結果
public struct Estimate: Equatable, Sendable {
    /// 正しい時刻 = 単調時計の UNIX 換算 + offsetMs
    public var offsetMs: Double
    /// 誤差の上限（往復時間の半分）
    public var errorMs: Double
    /// 合わせた時点（単調時計, ms）
    public var at: Double

    public init(offsetMs: Double, errorMs: Double, at: Double) {
        self.offsetMs = offsetMs
        self.errorMs = errorMs
        self.at = at
    }
}

public enum TimeSync {
    /// 端末の時計の進み方のずれとして見込む量（50ppm = 1秒あたり 0.05ms）
    public static let driftPerMs = 50e-6
    /// これより長く同期していないと「注意」
    public static let staleAfterMs: Double = 5 * 60_000
    /// 誤差がこれを超えると「注意」
    public static let maxGoodErrorMs: Double = 50
    /// 1回の同期で問い合わせる回数
    public static let rounds = 8
    /// いちばん新しい答えより、これより古い答えは使わない。
    /// 同期の途中でアプリが止められ（裏に回るなど）、何時間も後に続きが動いたとき、止まる前の答えで合わせないため
    public static let maxSampleAgeMs: Double = 30_000

    /// 往復時間が一番短い1回だけを使う。
    /// サーバーの時刻はリクエスト到着時点の値なので、往復の真ん中の時点の時刻とみなす。
    /// origin は単調時計の 0 にあたる UNIX ms
    public static func estimate(_ samples: [Sample], origin: Double) -> Estimate? {
        var best: Sample?
        for s in samples {
            let rtt = s.receivedAt - s.sentAt
            guard rtt >= 0, s.serverTime.isFinite else { continue }
            if let b = best, !(rtt < b.receivedAt - b.sentAt) { continue }
            best = s
        }
        guard let best else { return nil }
        let rtt = best.receivedAt - best.sentAt
        let mid = best.sentAt + rtt / 2
        return Estimate(offsetMs: best.serverTime - (origin + mid), errorMs: rtt / 2, at: best.receivedAt)
    }

    /// 合わせてからの経過を含めた、今の誤差の上限
    public static func currentError(_ e: Estimate, monoNow: Double) -> Double {
        e.errorMs + max(0, monoNow - e.at) * driftPerMs
    }

    public static func status(_ e: Estimate?, monoNow: Double, attempted: Bool) -> SyncStatus {
        guard let e else { return attempted ? .unsynced : .first }
        let since = monoNow - e.at
        let err = currentError(e, monoNow: monoNow)
        if since > staleAfterMs { return .staleOld(sinceMs: since, errorMs: err) }
        if err > maxGoodErrorMs { return .staleSlow(errorMs: err) }
        return .synced(errorMs: err)
    }

    /// 何回か問い合わせて推定する。全部失敗したら最後のエラーを投げる。
    /// fetch はサーバーの時刻（UNIX ms）を返す。mono は単調時計（ms）
    public static func syncOnce(
        rounds: Int = TimeSync.rounds,
        origin: Double,
        mono: @Sendable () -> Double,
        fetch: @Sendable () async throws -> Double
    ) async throws -> Estimate {
        var samples: [Sample] = []
        var lastError: (any Error)?
        for _ in 0..<rounds {
            let sentAt = mono()
            do {
                let t = try await fetch()
                samples.append(Sample(sentAt: sentAt, receivedAt: mono(), serverTime: t))
            } catch {
                lastError = error
            }
        }
        let newest = samples.map(\.receivedAt).max() ?? 0
        let fresh = samples.filter { newest - $0.receivedAt <= maxSampleAgeMs }
        if let e = estimate(fresh, origin: origin) { return e }
        throw lastError ?? TimeSyncError.unreachable
    }

    /// サーバーの応答（{"t": UNIX ms}）を読む
    public static func parseResponse(status: Int, body: Data) throws -> Double {
        guard (200..<300).contains(status) else { throw TimeSyncError.badStatus(status) }
        struct Body: Decodable { var t: Double }
        guard let b = try? JSONDecoder().decode(Body.self, from: body), b.t.isFinite else { throw TimeSyncError.badBody }
        return b.t
    }
}

/// 同期の状態（画面の▲・■の決まりのもと）
public enum SyncStatus: Equatable, Sendable {
    /// 初回の問い合わせ中
    case first
    /// 一度も合わせられていない
    case unsynced
    case synced(errorMs: Double)
    case staleOld(sinceMs: Double, errorMs: Double)
    case staleSlow(errorMs: Double)

    /// 画面の色と形：ok（無色）、warn（▲）、stop（■）
    public var level: Level {
        switch self {
        case .first, .synced: .ok
        case .staleOld, .staleSlow: .warn
        case .unsynced: .stop
        }
    }

    public enum Level: String, Sendable { case ok, warn, stop }
}

public enum TimeSyncError: Error, Equatable, CustomStringConvertible {
    case unreachable
    case badStatus(Int)
    case badBody

    public var description: String {
        switch self {
        case .unreachable: L("時刻サーバーに届きませんでした", "Could not reach the time server")
        case .badStatus(let s): L("時刻サーバーの応答が異常です（\(s)）", "The time server returned an error (\(s))")
        case .badBody: L("時刻サーバーの応答の形が違います", "Unexpected response from the time server")
        }
    }
}
