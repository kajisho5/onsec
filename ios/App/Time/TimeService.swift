import Foundation
import Network
import Observation
import OnSecCore
import QuartzCore

/// 時刻の窓口。時刻サーバーと合わせ、正しい時刻と同期の状態を出す。画面はここだけを見る（Web の web/src/time.ts と同じ役目）。
///
/// - 正しい時刻 = 単調時計（端末が眠っている間も進み、戻らない時計）の UNIX 換算 + ずれ
/// - 1分ごと、アプリが前に出たとき、通信がつながったとき、端末の時計が飛んだとき（スリープ明けなど）に合わせ直す
@MainActor
@Observable
final class TimeService {
    /// 時刻サーバー（Web 版と同じ。記録は残さない作り。docs/release/design.md）
    nonisolated static let endpoint = URL(string: "https://onsec.seventh-well.com/api/time")!
    private static let resyncSeconds: Double = 60
    /// 単調時計と端末の時計の差がこれ以上変わったら、スリープ明けなどとみなして合わせ直す
    private static let jumpMs: Double = 1000

    private(set) var estimate: Estimate?
    private(set) var attempted = false
    private(set) var syncing = false
    private(set) var lastError: String?
    /// 状態が変わるたびに増える（小窓に時刻を渡し直すきっかけ）
    private(set) var revision = 0

    /// 単調時計の 0 にあたる UNIX ms（起動時に端末の時計から決める。ずれは offsetMs が埋める）
    @ObservationIgnored let origin: Double
    @ObservationIgnored private var lastGap: Double = 0
    @ObservationIgnored private var wasOnline = true
    @ObservationIgnored private var resyncTask: Task<Void, Never>?
    @ObservationIgnored private var jumpTimer: Timer?
    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    @ObservationIgnored private let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.timeoutIntervalForRequest = 3
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
        origin = Date().timeIntervalSince1970 * 1000 - Self.mono()
    }

    /// 単調時計（ms）。Apple の端末の CLOCK_MONOTONIC は、端末が眠っている間も進む
    nonisolated static func mono() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000
    }

    func start() {
        sync()
        lastGap = Date().timeIntervalSince1970 * 1000 - (origin + Self.mono())
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkJump() }
        }
        RunLoop.main.add(t, forMode: .common)
        jumpTimer = t
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let ok = path.status == .satisfied
            Task { @MainActor in self?.networkChanged(online: ok) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "onsec.path"))
    }

    /// 通信がつながり直したときだけ合わせ直す
    private func networkChanged(online: Bool) {
        if online, !wasOnline { sync() }
        wasOnline = online
    }

    private func checkJump() {
        let gap = Date().timeIntervalSince1970 * 1000 - (origin + Self.mono())
        if abs(gap - lastGap) > Self.jumpMs { sync() }
        lastGap = gap
    }

    /// 合わせ直す（同期中なら何もしない）
    func sync() {
        guard !syncing else { return }
        resyncTask?.cancel()
        syncing = true
        revision += 1
        let session = session
        let origin = origin
        Task {
            do {
                let e = try await TimeSync.syncOnce(origin: origin, mono: { TimeService.mono() }) {
                    try await Self.fetch(session)
                }
                estimate = e
                lastError = nil
            } catch {
                lastError = String(describing: error)
                print("onsec: 時刻の同期に失敗しました: \(lastError ?? "")")
            }
            attempted = true
            syncing = false
            revision += 1
            resyncTask = Task {
                try? await Task.sleep(for: .seconds(Self.resyncSeconds))
                if !Task.isCancelled { sync() }
            }
        }
    }

    nonisolated private static func fetch(_ session: URLSession) async throws -> Double {
        var c = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "r", value: String(UInt64.random(in: 0...UInt64.max), radix: 36))]
        var req = URLRequest(url: c.url!)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 3
        let (data, res) = try await session.data(for: req)
        return try TimeSync.parseResponse(status: (res as? HTTPURLResponse)?.statusCode ?? 0, body: data)
    }

    /// 正しい時刻（UNIX ms）。一度も合わせられていなければ端末の時計
    func now() -> Double {
        guard let estimate else { return Date().timeIntervalSince1970 * 1000 }
        return origin + Self.mono() + estimate.offsetMs
    }

    /// 画面のコマが出る時刻 host（CACurrentMediaTime と同じ時計の秒）での正しい時刻。nil はいま
    func now(at host: Double?) -> Double {
        now() + (host.map { max(0, $0 - CACurrentMediaTime()) } ?? 0) * 1000
    }

    /// 端末の時計（Date）に足すと正しい時刻になる量（ms）。画面を秒の境目で描き直す予定を立てるのに使う
    func shiftFromDeviceClock() -> Double {
        now() - Date().timeIntervalSince1970 * 1000
    }

    func status() -> SyncStatus {
        TimeSync.status(estimate, monoNow: Self.mono(), attempted: attempted)
    }

    /// 最後に合わせた時点の正しい時刻（UNIX ms）
    func lastSyncAt() -> Double? {
        estimate.map { origin + $0.at + $0.offsetMs }
    }

    /// 小窓に渡す、この瞬間の時刻と同期の情報
    func snapshot() -> (nowMs: Double, synced: Bool, attempted: Bool, errorMs: Double, syncAgeMs: Double) {
        let m = Self.mono()
        return (now(), estimate != nil, attempted, estimate?.errorMs ?? 0, estimate.map { m - $0.at } ?? 0)
    }
}
