import OnSecCore
import SwiftUI
import UIKit

extension Color {
    /// "#RRGGBB"。形が違うときは黒（保存値は Appearance.sanitize で確かめてあるので、ふつうは起きない）
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex) ?? .black)
    }

    /// 色を "#RRGGBB" にする（色を選ぶ画面の値を保存の形にする）
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        let srgb = UIColor(self).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        // 広い色の空間（Display P3）の色は sRGB に直し、0〜1 に収める
        let c = srgb.cgColor.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil).map(UIColor.init(cgColor:)) ?? srgb
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}

/// 画面の枠（設定画面など）の色。見た目の設定に左右されない固定の色（Web の styles.css の --ui-*）
enum UI {
    static let bg = Color(hex: "#16181A")
    /// 時計の下に並ぶ操作の地
    static let key = Color(hex: "#1C1F22")
    static let line = Color(hex: "#2A2D30")
    static let text = Color(hex: "#E8E6E1")
    static let sub = Color(hex: "#9A9DA0")
    static let button = Color(hex: "#3A3E42")
    static let field = Color(hex: "#0F1112")
    static let selected = Color(hex: "#2A2D31")
    static let warn = Color(hex: "#E0A82E")
}

/// 見た目の設定の色を SwiftUI の色にしたもの
struct Palette {
    var digit: Color
    var separator: Color
    var sub: Color
    var warn: Color
    var stop: Color
    var bg: Color

    init(_ a: Appearance) {
        digit = Color(hex: a.digit)
        separator = Color(hex: a.separator)
        sub = Color(hex: a.sub)
        warn = Color(hex: a.warn)
        stop = Color(hex: a.stop)
        bg = Color(hex: a.backgroundColor)
    }
}
