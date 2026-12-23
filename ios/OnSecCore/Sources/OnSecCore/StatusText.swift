// 同期の状態の1行（場合分けは Web の web/src/clock/clockView.ts の renderStatus と同じ。言葉はアプリ側が現場の用語）。
// 正常は無色。手を出す必要があるときだけ色と形（▲ 注意、■ 止まっている）を付ける。

public struct StatusText: Equatable, Sendable {
    public var level: SyncStatus.Level
    public var text: String
    /// 右端の文（「最終同期 12:00:05」「同期中…」）
    public var right: String

    /// - compact：狭い画面の短い文
    /// - lastSync：最後に合わせた時刻の表示（例 "12:00:05"）。まだなら nil
    public static func make(_ st: SyncStatus, compact c: Bool, lastSync: String?, syncing: Bool, japanese j: Bool = Lang.ja) -> StatusText {
        var right = ""
        let level = st.level
        let text: String
        switch st {
        case .first:
            text = L("時刻サーバーに接続中", "Asking the time server", japanese: j)
        case .unsynced:
            text = c
                ? L("未同期（端末時刻）", "Not synced (device clock)", japanese: j)
                : L("未同期：端末の内部時刻を表示中", "Not synced: showing this device’s own clock", japanese: j)
        case .synced(let err):
            let e = TimeFormat.errorLabel(err, japanese: j)
            text = c ? L("同期済み \(e)", "Synced \(e)", japanese: j) : L("同期済み　誤差 \(e)", "Synced with the time server   error \(e)", japanese: j)
            if let lastSync { right = L("最終同期 \(lastSync)", "Synced at \(lastSync)", japanese: j) }
        case .staleOld(let since, let err):
            let s = TimeFormat.sinceLabel(since, japanese: j), e = TimeFormat.errorLabel(err, japanese: j)
            text = c
                ? L("\(s)未同期", "No sync for \(s)", japanese: j)
                : L("\(s)未同期　最大誤差 \(e)", "No sync for \(s). May be off by up to \(e)", japanese: j)
        case .staleSlow(let err):
            let e = TimeFormat.errorLabel(err, japanese: j)
            text = c ? L("誤差 \(e)（ネットワーク遅延）", "Error \(e) (slow network)", japanese: j) : L("ネットワーク遅延　誤差 \(e)", "Slow network: error \(e)", japanese: j)
        }
        if syncing, st != .first { right = L("同期中…", "Syncing…", japanese: j) }
        return StatusText(level: level, text: text, right: right)
    }
}
