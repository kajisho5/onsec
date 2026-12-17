import OnSecCore
import SwiftUI
import WidgetKit

// ロック画面とホーム画面のウィジェット。時:分:秒を 1 行で出す。
// ウィジェットは 1 秒ごとに描き直せないので、iOS が自分で進めるタイマーの文字を使う（OnSecCore の WidgetClock）。
// 時刻はウィジェット自身が時刻サーバーと合わせる（アプリとデータを共有しない。地域は端末の設定に従う）。
// iOS が文字を進めるので、アプリの時計ほどの正確さ（ミリ秒）は出ない。

@main
struct OnSecWidgets: WidgetBundle {
    var body: some Widget { ClockWidget() }
}

struct ClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "onsec.clock", provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetColors.bg }
        }
        .configurationDisplayName(L("時計", "Clock"))
        .description(L("時刻サーバーに合わせた時刻を、秒まで出します。", "The time, synced to a time server, down to the second."))
        .supportedFamilies([.accessoryRectangular, .systemSmall, .systemMedium])
    }
}

enum WidgetColors {
    static let bg = Color(red: 0x0B / 255, green: 0x0C / 255, blue: 0x0D / 255)
    static let text = Color(red: 0xED / 255, green: 0xEA / 255, blue: 0xE3 / 255)
    static let sub = Color(red: 0x8A / 255, green: 0x8D / 255, blue: 0x91 / 255)
    static let warn = Color(red: 0xFF / 255, green: 0xC4 / 255, blue: 0x00 / 255)
}

struct ClockEntry: TimelineEntry {
    /// 切り替わる時刻（端末の時計）
    let date: Date
    /// タイマーの文字の起点（端末の時計）
    let anchor: Date
    let prefix: String
    let period: String
    let stale: Bool
}

struct ClockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ClockEntry

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                time(size: 30)
                if entry.stale { stale(size: 12) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            VStack(spacing: 6) {
                time(size: 62)
                if entry.stale {
                    stale(size: 14)
                } else {
                    Text(entry.date, style: .date)
                        .font(.system(size: 14))
                        .foregroundStyle(WidgetColors.sub)
                }
            }
        default:
            VStack(spacing: 6) {
                time(size: 34)
                if entry.stale { stale(size: 12) }
            }
        }
    }

    /// 時:分:秒。iOS が 1 秒ごとに進める
    private func time(size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.12) {
            Text("\(Text(verbatim: entry.prefix))\(Text(entry.anchor, style: .timer))")
                .font(.system(size: size, weight: .bold).monospacedDigit())
                .foregroundStyle(WidgetColors.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .multilineTextAlignment(family == .accessoryRectangular ? .leading : .center)
            if !entry.period.isEmpty {
                Text(verbatim: entry.period)
                    .font(.system(size: max(11, size * 0.3), weight: .semibold))
                    .foregroundStyle(WidgetColors.sub)
            }
        }
    }

    private func stale(size: CGFloat) -> some View {
        Text(L("▲ 6時間以上 未同期", "▲ Not synced for 6 h+"))
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(WidgetColors.warn)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

struct ClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry { Self.sample() }

    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(Self.sample())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        // 終わりの知らせ（completion）を、通信を待つ別の処理へ持ち込むための箱。呼ぶのは 1 回だけ
        let done = Handoff(call: completion)
        Task {
            let fresh = await WidgetSync.sync()
            if let fresh { WidgetSync.save(fresh) }
            let state = fresh ?? WidgetSync.load()
            done.call(Self.timeline(state: state, now: Date()))
        }
    }

    private struct Handoff: @unchecked Sendable {
        let call: (Timeline<ClockEntry>) -> Void
    }

    /// 見本（ウィジェットを選ぶ画面に出る）。端末の時計のまま
    static func sample() -> ClockEntry {
        let now = Date()
        let ms = now.timeIntervalSince1970 * 1000
        let list = WidgetClock.entries(nowMs: ms, syncedAtMs: ms, hour12: uses12Hour(), hours: 1) {
            TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: $0 / 1000))
        }
        let e = list[0]
        return ClockEntry(date: now, anchor: Date(timeIntervalSince1970: e.anchorMs / 1000), prefix: e.prefix, period: e.period, stale: false)
    }

    static func timeline(state: WidgetSync.State?, now: Date) -> Timeline<ClockEntry> {
        // 本当の時刻 = 端末の時計 + offsetMs。一度も合わせていなければ端末の時計のまま「未同期」と出す
        let offsetMs = state?.offsetMs ?? 0
        let trueNow = now.timeIntervalSince1970 * 1000 + offsetMs
        let list = WidgetClock.entries(nowMs: trueNow, syncedAtMs: state?.syncedAtMs, hour12: uses12Hour()) {
            TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: $0 / 1000))
        }
        let entries = list.map { e in
            ClockEntry(
                date: Date(timeIntervalSince1970: (e.startMs - offsetMs) / 1000),
                anchor: Date(timeIntervalSince1970: (e.anchorMs - offsetMs) / 1000),
                prefix: e.prefix, period: e.period, stale: e.stale
            )
        }
        // 1 時間ごとに合わせ直す（iOS が回数を絞るので、実際はもっと間があくことがある）
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600)))
    }

    /// 端末の設定が 12時間表示か
    static func uses12Hour() -> Bool {
        (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
    }
}

/// ウィジェット自身の時刻合わせ。結果はウィジェットの中だけに覚えておく（通信できなかったときに前の値を使う）
enum WidgetSync {
    struct State {
        /// 本当の時刻 − 端末の時計（ms）
        var offsetMs: Double
        /// 合わせた時刻（本当の時刻, UNIX ms）
        var syncedAtMs: Double
    }

    private static let endpoint = URL(string: "https://onsec.kajisho5.workers.dev/api/time")!
    private static let offsetKey = "onsec.widget.offsetMs"
    private static let syncedKey = "onsec.widget.syncedAtMs"

    static func sync() async -> State? {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.timeoutIntervalForRequest = 3
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        let mono: @Sendable () -> Double = { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000 }
        let origin = Date().timeIntervalSince1970 * 1000 - mono()
        guard let e = try? await TimeSync.syncOnce(rounds: 3, origin: origin, mono: mono, fetch: {
            let (data, res) = try await session.data(from: endpoint)
            return try TimeSync.parseResponse(status: (res as? HTTPURLResponse)?.statusCode ?? 0, body: data)
        }) else { return nil }
        let trueNow = origin + mono() + e.offsetMs
        return State(offsetMs: trueNow - Date().timeIntervalSince1970 * 1000, syncedAtMs: trueNow)
    }

    static func save(_ s: State) {
        UserDefaults.standard.set(s.offsetMs, forKey: offsetKey)
        UserDefaults.standard.set(s.syncedAtMs, forKey: syncedKey)
    }

    static func load() -> State? {
        guard UserDefaults.standard.object(forKey: syncedKey) != nil else { return nil }
        return State(offsetMs: UserDefaults.standard.double(forKey: offsetKey), syncedAtMs: UserDefaults.standard.double(forKey: syncedKey))
    }
}
