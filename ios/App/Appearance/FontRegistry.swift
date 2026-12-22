import CoreText
import OnSecCore
import UIKit

/// 書体を使えるようにして、選んだ書体・太さの UIFont を作る。
/// - 同梱の47書体は ios/Fonts の .ttf。使うときに1つずつ登録する（アプリの中だけで使える登録）
/// - 太さを変えられる書体は wght 軸の値で、変えられない書体はブラウザと同じ決まりで近い太さのファイルを選ぶ（FontDef.face）
/// - 数字はどれも同じ幅の字形（tnum）と、高さのそろった字形（lnum）にする（Web の font-feature-settings と同じ）
@MainActor
final class FontRegistry {
    static let shared = FontRegistry()

    private var registered: Set<String> = []
    private let bundleDir = Bundle.main.url(forResource: "Fonts", withExtension: nil)

    /// 同梱の書体のファミリー名（「この端末の書体」の一覧から除く）
    private(set) var bundledFamilies: Set<String> = []

    /// 同梱の書体ファイルを登録する。登録済みなら何もしない
    @discardableResult
    func register(_ face: FontFace) -> Bool {
        if registered.contains(face.file) { return true }
        guard let url = bundleDir?.appendingPathComponent(face.file) else {
            print("onsec: 書体のフォルダがアプリに入っていません")
            return false
        }
        guard Self.registerFile(url) else { return false }
        registered.insert(face.file)
        if let f = UIFont(name: face.postScriptName, size: 12) { bundledFamilies.insert(f.familyName) }
        return true
    }

    /// 書体ファイルを、このアプリの中だけで使えるように登録する（登録済みのときも成功とみなす）
    static func registerFile(_ url: URL) -> Bool {
        var error: Unmanaged<CFError>?
        if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) { return true }
        let e = error?.takeRetainedValue()
        if let e, CFErrorGetCode(e) == CTFontManagerError.alreadyRegistered.rawValue { return true }
        print("onsec: 書体を登録できませんでした: \(url.lastPathComponent) \(e.map { String(describing: $0) } ?? "")")
        return false
    }

    /// 選んだ書体・太さ・大きさの字。見つからなければ Inter にする
    func font(_ choice: FontChoice, weight: Int, size: CGFloat) -> UIFont {
        if let f = make(choice, weight: weight, size: size) { return f }
        return make(.bundled("Inter"), weight: weight, size: size) ?? .monospacedDigitSystemFont(ofSize: size, weight: Self.uiWeight(weight))
    }

    private func make(_ choice: FontChoice, weight: Int, size: CGFloat) -> UIFont? {
        let desc: UIFontDescriptor
        switch choice {
        case .bundled(let id):
            guard let def = FontDef.find(id) else { return nil }
            let face = def.face(for: weight)
            guard register(face), let base = UIFont(name: face.postScriptName, size: size) else { return nil }
            var d = base.fontDescriptor
            if let v = face.axisValue(for: weight) {
                d = d.addingAttributes([Self.variationKey: [NSNumber(value: Self.wghtTag): NSNumber(value: v)]])
            }
            desc = d
        case .local(let family), .file(_, let family, _):
            desc = UIFontDescriptor(fontAttributes: [
                .family: family,
                .traits: [UIFontDescriptor.TraitKey.weight: Self.uiWeight(weight).rawValue],
            ])
        }
        let withDigits = desc.addingAttributes([.featureSettings: Self.digitFeatures])
        let f = UIFont(descriptor: withDigits, size: size)
        // 見つからない書体を指定すると、UIKit は黙って別の書体にする。ファミリー名で確かめる
        if case .local(let family) = choice, f.familyName != family { return nil }
        if case .file(_, let family, _) = choice, f.familyName != family { return nil }
        return f
    }

    /// この端末に入っている書体（同梱の書体を除く）
    func deviceFamilies() -> [String] {
        UIFont.familyNames.filter { !bundledFamilies.contains($0) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: 決まった値

    private static let variationKey = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
    /// 'wght' の4文字を数にしたもの
    private static let wghtTag: UInt32 = 0x7767_6874
    private static let digitFeatures: [[UIFontDescriptor.FeatureKey: Int]] = [
        [.type: kNumberSpacingType, .selector: kMonospacedNumbersSelector],
        [.type: kNumberCaseType, .selector: kUpperCaseNumbersSelector],
    ]

    /// CSS の太さ（100〜900）を UIKit の太さにする
    static func uiWeight(_ w: Int) -> UIFont.Weight {
        switch w {
        case ..<150: .ultraLight
        case ..<250: .thin
        case ..<350: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        case ..<750: .bold
        case ..<850: .heavy
        default: .black
        }
    }
}

/// 書体の寸法（数字の大きさに対する割合）。Web の clockView.ts の remeasure() と同じ測り方
extension FontRegistry {
    /// 書体にその字があるか（ないと、別の書体の字で代わりに描かれてしまう）
    nonisolated static func has(_ c: Character, in font: UIFont) -> Bool {
        let u = Array(String(c).utf16)
        var g = [CGGlyph](repeating: 0, count: u.count)
        return CTFontGetGlyphsForCharacters(font as CTFont, u, &g, u.count)
    }
}

struct DigitMetrics: Equatable {
    /// 数字1文字の幅（一番広い数字）
    var digitEm: CGFloat
    /// 「:」の幅（区切りは太さ 400 で描く）。数字に詰まらないよう、点の両側のすきまを確かめてある
    var sepEm: CGFloat
    /// 文字の上端から基準線まで、基準線から下端まで（CSS の line-height: 1 の置き方に使う）
    var ascender: CGFloat
    var descender: CGFloat

    static let fallback = DigitMetrics(digitEm: 0.62, sepEm: 0.3, ascender: 0.97, descender: 0.24)

    @MainActor
    static func measure(_ choice: FontChoice, weight: Int) -> DigitMetrics {
        let f = FontRegistry.shared.font(choice, weight: weight, size: 100)
        let sep = FontRegistry.shared.font(choice, weight: 400, size: 100)
        var w: CGFloat = 0
        for c in "0123456789" {
            w = max(w, (String(c) as NSString).size(withAttributes: [.font: f]).width)
        }
        let s = (":" as NSString).size(withAttributes: [.font: sep]).width
        // 細長い書体（Anton など）は「:」の左右のすきまがほとんどない。点の両側に数字の大きさの 8% ずつあける
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: ":", attributes: [.font: sep]))
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).width
        guard w > 0 else { return .fallback }
        return DigitMetrics(digitEm: w / 100, sepEm: max(s / 100, ink / 100 + 0.16, 0.2), ascender: f.ascender / 100, descender: -f.descender / 100)
    }

    /// 1em の高さの行で、文字の基準線を上から何 em に置くか（CSS の line-height: 1 と同じ：文字の上下の幅を行の真ん中に置く）
    var baselineEm: CGFloat { (1 - (ascender + descender)) / 2 + ascender }
}
