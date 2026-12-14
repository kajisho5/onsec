// 数字の切り替わり方（Web の web/src/clock/transition.ts と同じ動き）。
// 正しい秒が変わった瞬間から 120 ミリ秒で動き終わる。変わった桁だけ動かす。
// 画面は「今の時刻」だけから絵を決める（前の状態を覚えない）。秒の頭から何ミリ秒たったかで、古い数字と新しい数字の姿を出す。

/// 1文字の姿。dy は文字の高さに対する割合（下が正）、blur は文字の大きさに対する割合
public struct DigitLayer: Equatable, Sendable {
    public var dy: Double = 0
    public var scaleY: Double = 1
    public var opacity: Double = 1
    public var blur: Double = 0

    public init(dy: Double = 0, scaleY: Double = 1, opacity: Double = 1, blur: Double = 0) {
        self.dy = dy
        self.scaleY = scaleY
        self.opacity = opacity
        self.blur = blur
    }
}

public enum DigitAnim {
    public static let durationMs: Double = 120

    /// 秒の頭から elapsedMs たったときの、古い数字（nil は出さない）と新しい数字の姿
    public static func frame(_ tr: Transition, elapsedMs: Double) -> (old: DigitLayer?, new: DigitLayer) {
        let t = min(1, max(0, elapsedMs / durationMs))
        if t >= 1 || tr == .instant { return (nil, DigitLayer()) }
        let e = ease(t)
        switch tr {
        case .instant:
            return (nil, DigitLayer())
        case .fade:
            return (DigitLayer(opacity: 1 - e), DigitLayer(opacity: e))
        case .slide:
            // 古い数字は動きの半分で消え、上へ 60% まで動く。新しい数字は下 60% から上がってくる
            let old = DigitLayer(dy: -0.6 * e, opacity: max(0, 1 - e / 0.5))
            return (old, DigitLayer(dy: 0.6 * (1 - e), opacity: e))
        case .roll:
            // 一定の速さ。前半で古い数字が縦につぶれ、後半で新しい数字が開く
            if t < 0.5 { return (DigitLayer(scaleY: 1 - t / 0.5), DigitLayer(scaleY: 0)) }
            return (nil, DigitLayer(scaleY: (t - 0.5) / 0.5))
        case .blur:
            return (nil, DigitLayer(opacity: 0.3 + 0.7 * e, blur: 0.08 * (1 - e)))
        }
    }

    /// cubic-bezier(.215,.61,.355,1)。動き始めが速く、最後にゆっくり止まる
    public static func ease(_ x: Double) -> Double {
        bezier(x, 0.215, 0.61, 0.355, 1)
    }

    static func bezier(_ x: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func at(_ t: Double, _ a: Double, _ b: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
        }
        // x(t) = x を二分法で解く（x(t) は 0〜1 で増えるだけ）
        var lo = 0.0, hi = 1.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if at(mid, x1, x2) < x { lo = mid } else { hi = mid }
        }
        return at((lo + hi) / 2, y1, y2)
    }

    /// 端末の時計（UNIX ms）で、次に描き直す時刻。秒の頭と、動いている 120 ミリ秒の間は 1/fps 秒ごと
    /// （fps は画面のいちばん速い描き替え。ProMotion なら 120）。
    /// - shiftMs：端末の時計に足すと正しい時刻になる量
    /// - 秒の頭のちょうどでは、端末の時計の細かい揺れで前の秒を描くおそれがあるので 1 ミリ秒あとにする
    public static func nextDraw(afterDeviceMs d: Double, shiftMs: Double, animating: Bool, fps: Double = 60) -> Double {
        let now = d + shiftMs
        let sec = (now / 1000).rounded(.down)
        let into = now - sec * 1000
        if animating, into < durationMs + 17 {
            let step = 1000.0 / max(1, fps)
            var next = ((into / step).rounded(.down) + 1) * step
            // 小数の誤差で同じ時刻を返さないように、今より 0.5 ミリ秒以上あとにする
            if sec * 1000 + next - shiftMs <= d + 0.5 { next += step }
            if next <= durationMs + 17 { return sec * 1000 + next - shiftMs }
        }
        return (sec + 1) * 1000 + 1 - shiftMs
    }
}
