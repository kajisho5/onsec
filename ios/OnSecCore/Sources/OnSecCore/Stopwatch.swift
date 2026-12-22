import Foundation

/// ストップウォッチ。経過時間と、「開始・区切り・停止」を押した時刻（同期した時刻）を持つ。
/// 経過時間は単調時計（端末が眠っている間も進み、戻らない時計）で計る。時刻の合わせ直しで飛ばないようにするため。
public struct Stopwatch: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case start, lap, stop
    }

    /// 押した記録の1行
    public struct Mark: Codable, Equatable, Sendable {
        public var kind: Kind
        /// 押した時刻（UNIX ms）
        public var clockMs: Double
        /// 押したとき、時刻を合わせられていたか
        public var trusted: Bool
        /// 押したときの経過時間（ms）
        public var elapsedMs: Double
        /// 1つ前の記録からの長さ（ms）。開始にはない
        public var splitMs: Double?
    }

    /// 前に止めるまでの合計（ms）
    private var accumulated: Double = 0
    /// 計っているとき、開始を押した瞬間の単調時計（ms）
    private var startedMono: Double?
    /// 開始を押した瞬間の、端末の時計（UNIX ms）。端末を再起動したあとの計り直しに使う
    private var startedWall: Double?
    public private(set) var marks: [Mark] = []

    public init() {}

    public var isRunning: Bool { startedMono != nil }
    public var isEmpty: Bool { marks.isEmpty }
    /// 0 に戻すと消えて困る記録（区切り）があるか
    public var hasLaps: Bool { marks.contains { $0.kind == .lap } }

    public func elapsed(mono: Double) -> Double {
        accumulated + (startedMono.map { max(0, mono - $0) } ?? 0)
    }

    public mutating func start(mono: Double, wall: Double, clockMs: Double, trusted: Bool) {
        guard !isRunning else { return }
        startedMono = mono
        startedWall = wall
        marks.append(Mark(kind: .start, clockMs: clockMs, trusted: trusted, elapsedMs: accumulated, splitMs: nil))
    }

    public mutating func lap(mono: Double, clockMs: Double, trusted: Bool) {
        guard isRunning else { return }
        add(.lap, elapsed(mono: mono), clockMs, trusted)
    }

    public mutating func stop(mono: Double, clockMs: Double, trusted: Bool) {
        guard isRunning else { return }
        let e = elapsed(mono: mono)
        add(.stop, e, clockMs, trusted)
        accumulated = e
        startedMono = nil
        startedWall = nil
    }

    /// 0 に戻す（止まっているときだけ）
    public mutating func reset() {
        guard !isRunning else { return }
        self = Stopwatch()
    }

    private mutating func add(_ kind: Kind, _ e: Double, _ clockMs: Double, _ trusted: Bool) {
        marks.append(Mark(kind: kind, clockMs: clockMs, trusted: trusted, elapsedMs: e, splitMs: e - (marks.last?.elapsedMs ?? 0)))
    }

    /// 保存してあったものを読み戻したときに呼ぶ。単調時計は端末を再起動すると 0 からになるので、
    /// 端末の時計と 1 分以上食い違うときは再起動したとみなし、端末の時計で計った長さに置き直す
    public mutating func resume(mono: Double, wall: Double) {
        guard let m = startedMono, let w = startedWall else { return }
        let byMono = mono - m, byWall = max(0, wall - w)
        if byMono < 0 || abs(byMono - byWall) > 60_000 { startedMono = mono - byWall }
    }

    // MARK: 画面の言葉

    /// 経過時間：「3:22.71」。1時間からは「1:03:22.71」。digits は秒の下の桁数（1 か 2）。端数は切り捨てる
    public static func elapsedLabel(_ ms: Double, digits: Int = 2) -> String {
        let unit = digits == 1 ? 100.0 : 10.0
        let n = Int((max(0, ms) / unit).rounded(.down))
        let per = digits == 1 ? 10 : 100
        let sec = n / per
        let f = digits == 1 ? "\(n % per)" : TimeFormat.pad2(n % per)
        let h = sec / 3600, m = sec / 60 % 60, s = TimeFormat.pad2(sec % 60)
        return h > 0 ? "\(h):\(TimeFormat.pad2(m)):\(s).\(f)" : "\(m):\(s).\(f)"
    }

    /// 押した時刻：「14:02:10.4」。12時間の表し方では「2:02:10.4 PM」「午後2:02:10.4」
    public static func clockLabel(_ unixMs: Double, _ zone: TimeZone, _ f: HourFormat) -> String {
        let tenth = Int((unixMs / 100).rounded(.down)) % 10
        let p = TimeFormat.zoned(unixMs, zone)
        let hp = TimeFormat.hourParts(p.h, f)
        let t = "\(hp.hour):\(TimeFormat.pad2(p.mi)):\(TimeFormat.pad2(p.s)).\(tenth)"
        switch f {
        case .h24: return t
        case .h12en: return "\(t) \(hp.period)"
        case .h12ja: return hp.period + t
        }
    }
}
