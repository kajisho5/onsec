import OnSecCore
import UIKit

/// 小窓のデジタルの字の画像を、画面で選んだ書体で作る（Web の web/src/float/glyphs.ts と同じ形）。
/// - 数字はどれも「いちばん幅の広い数字」の幅にそろえる（桁が動かない）
/// - 高さは書体の上端〜下端に、上下 4% の余白
/// - 通常の色と、更新が止まったときの色（停止の色）の2組。AM/PM・午前/午後は 0.3 倍の太字で補足の色
@MainActor
extension ClockPip.Glyphs {
    static let fontPx: CGFloat = 160
    static let chars = "0123456789:-"

    /// 見た目が変わったかを見分ける鍵
    static func key(_ a: Appearance) -> String {
        "\(a.font)|\(a.weight)|\(a.digit)|\(a.separator)|\(a.sub)|\(a.stop)|\(a.hourFormat.rawValue)"
    }

    static func make(_ a: Appearance) -> ClockPip.Glyphs {
        let font = FontRegistry.shared.font(a.font, weight: a.weight, size: fontPx)
        let pad = fontPx * 0.04
        let height = ceil(font.ascender - font.descender + pad * 2)
        let baseline = pad + font.ascender
        let digitWidth = ceil("0123456789".map { width(String($0), font) }.max() ?? fontPx * 0.6)

        func image(_ s: String, _ f: UIFont, _ color: UIColor, width w: CGFloat, height h: CGFloat, baseline b: CGFloat) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { _ in
                let tw = width(s, f)
                (s as NSString).draw(at: CGPoint(x: (w - tw) / 2, y: b - f.ascender), withAttributes: [.font: f, .foregroundColor: color])
            }
        }
        func set(digit: UIColor, sep: UIColor) -> [Character: UIImage] {
            var out: [Character: UIImage] = [:]
            // 「;」（ドロップフレームの区切り）は、書体にあるときだけ作る
            for ch in chars + (FontRegistry.has(";", in: font) ? ";" : "") {
                let s = String(ch)
                let isDigitLike = ch.isNumber || ch == "-"
                let w = isDigitLike ? digitWidth : ceil(width(s, font))
                out[ch] = image(s, font, ch == ":" || ch == ";" ? sep : digit, width: w, height: height, baseline: baseline)
            }
            return out
        }
        let digit = UIColor(hex: a.digit) ?? .white
        let stop = UIColor(hex: a.stop) ?? .systemRed
        let normal = set(digit: digit, sep: UIColor(hex: a.separator) ?? .gray)
        let stopped = set(digit: stop, sep: stop)

        var period: [String: UIImage] = [:]
        let pf = FontRegistry.shared.font(a.font, weight: 600, size: fontPx * 0.3)
        for p in a.hourFormat == .h12en ? ["AM", "PM"] : a.hourFormat == .h12ja ? ["午前", "午後"] : [] {
            let w = ceil(width(p, pf))
            let h = ceil(pf.ascender - pf.descender)
            period[p] = image(p, pf, UIColor(hex: a.sub) ?? .gray, width: w, height: h, baseline: pf.ascender)
        }
        return ClockPip.Glyphs(key: key(a), height: height, baseline: baseline, normal: normal, stopped: stopped, period: period)
    }

    private static func width(_ s: String, _ f: UIFont) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: f]).width
    }
}
