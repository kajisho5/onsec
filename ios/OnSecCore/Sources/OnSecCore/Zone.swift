import Foundation

/// 時計に出す時刻の地域。初期は「この端末の地域」（iPhone の設定の地域）。日本時間などに決めておくこともできる。
/// Web の web/src/timeZone.ts と同じ決まり。見た目の設定とは別に保存する（テンプレートや保存枠を切り替えても変わらない）。
public enum Zone {
    public static let device = "device"
    public static let storageKey = "onsec.timeZone.v1"
    /// 一覧の上に出す、よく使う地域
    public static let fixed = ["Asia/Tokyo", "UTC"]

    public static func isValid(_ id: String) -> Bool { TimeZone(identifier: id) != nil }

    /// 保存されていた値を読む。知らない値は「この端末の地域」にする
    public static func sanitize(_ raw: String?) -> String {
        guard let raw, raw != device, isValid(raw) else { return device }
        return raw
    }

    /// 実際に使う地域
    public static func resolve(_ choice: String, deviceZone: TimeZone = .current) -> TimeZone {
        choice == device ? deviceZone : (TimeZone(identifier: choice) ?? deviceZone)
    }

    /// 地域の呼び名。日本時間と UTC は決まった名前、ほかは端末の言葉での正式な呼び名（例：Pacific Standard Time）
    public static func label(_ zone: TimeZone, at date: Date, japanese: Bool = Lang.ja) -> String {
        let id = zone.identifier
        if id == "Asia/Tokyo" { return L("日本時間", "Japan Time", japanese: japanese) }
        // TimeZone(identifier: "UTC") の名前は端末によって "GMT" になる
        if ["UTC", "Etc/UTC", "GMT"].contains(id) {
            return L("UTC", "UTC", japanese: japanese)
        }
        let style: TimeZone.NameStyle = zone.isDaylightSavingTime(for: date) ? .daylightSaving : .standard
        return zone.localizedName(for: style, locale: Locale(identifier: japanese ? "ja" : "en")) ?? id
    }

    /// 文字盤に出す短い名前（TOKYO、NEW YORK、UTC）
    public static func city(_ zone: TimeZone) -> String {
        let id = zone.identifier
        if ["UTC", "Etc/UTC", "GMT"].contains(id) { return "UTC" }
        return (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ").uppercased()
    }

    /// 2 つめの地域（デュアルゾーン）の保存先。初期は UTC
    public static let secondKey = "onsec.timeZone.second"

    /// 選べる地域の一覧（よく使う地域を除く）
    public static func others() -> [String] {
        TimeZone.knownTimeZoneIdentifiers.filter { !fixed.contains($0) }.sorted()
    }
}
