import Foundation

/// 画面の言葉。端末の第一言語が日本語なら日本語、それ以外は英語（Web の web/src/i18n.ts と同じ決まり）。
/// 言葉は使う所に「日本語, 英語」の組で書く：L("閉じる", "Close")
public enum Lang {
    public static let ja: Bool = isJapanese(Locale.preferredLanguages)

    public static func isJapanese(_ preferred: [String]) -> Bool {
        (preferred.first ?? "ja").lowercased().hasPrefix("ja")
    }
}

/// 日本語と英語の組から、今の言葉を選ぶ
public func L(_ ja: String, _ en: String, japanese: Bool = Lang.ja) -> String {
    japanese ? ja : en
}
