import OnSecCore
import SwiftUI
import UIKit

// アナログ時計（Web の web/src/clock/analog.ts と同じ描き方）。
// 文字盤の形は OnSecCore の AnalogFaceDefs.swift。ここでは 1辺 300 の座標で描き、表示の大きさに合わせて縮める。

/// 描く時刻。AnalogClock に nil を渡すと見本の時刻（10:08:36）を描く
struct AnalogTime {
    var parts: TimeParts
    /// その秒の中の経過（ミリ秒）
    var ms: Double
    var motion: SecondMotion
    var hourFormat: HourFormat
    /// false なら秒を出さない（未同期：秒を信用させない）
    var trustSeconds: Bool
}

struct AnalogClock: View {
    let face: AnalogFaceDef
    let look: Appearance
    let time: AnalogTime?

    var body: some View {
        Canvas { ctx, size in
            let side = min(size.width, size.height)
            ctx.translateBy(x: size.width / 2, y: size.height / 2)
            AnalogPainter(face: face, look: look).draw(&ctx, side: side, time: time)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// 実物風の文字盤の画像（ios/Faces/<dir>/<part>.webp）
@MainActor
enum PhotoFaces {
    private static var cache: [String: UIImage] = [:]

    static func image(_ dir: String, _ part: String) -> UIImage? {
        let key = "\(dir)/\(part)"
        if let img = cache[key] { return img }
        guard let url = Bundle.main.url(forResource: part, withExtension: "webp", subdirectory: "Faces/\(dir)"),
              let img = UIImage(contentsOfFile: url.path)
        else { return nil }
        cache[key] = img
        return img
    }
}

/// 文字盤の部品。フロート表示には部品ごとの画像を渡す
enum AnalogPart: CaseIterable { case dial, dialOn, hour, minute, second, cap }

/// 実物風の針の影（Web の analog.ts の HAND_SHADOW と同じ。文字盤の座標で右下へ落ちる）
private let handShadow = (dx: 1.6, dy: 2.4, blur: 2.2, opacity: 0.5)

@MainActor
struct AnalogPainter {
    let face: AnalogFaceDef
    let look: Appearance

    private var palette: Palette { Palette(look) }

    private func color(_ c: FaceColor) -> Color {
        switch c {
        case .digit: palette.digit
        case .sep: palette.separator
        case .sub: palette.sub
        case .bg: palette.bg
        }
    }

    private func font(_ weight: Int, _ size: Double) -> Font {
        Font(FontRegistry.shared.font(look.font, weight: weight, size: size))
    }

    /// 中心が原点の ctx に、1辺 side の時計を描く
    func draw(_ ctx: inout GraphicsContext, side: CGFloat, time: AnalogTime?) {
        ctx.scaleBy(x: side / 300, y: side / 300)
        drawPart(.dial, in: ctx)
        // 見本（time が nil）は 10:08:36 を指す（Web の見た目の一覧と同じ）
        let sample = AnalogTime(
            parts: TimeParts(y: 2026, mo: 1, d: 1, wd: 4, h: 10, mi: 8, s: 36), ms: 0, motion: .tick,
            hourFormat: look.hourFormat, trustSeconds: true
        )
        drawMoving(ctx, time ?? sample)
    }

    /// 部品1つを、針は12時を向けたまま描く（フロート表示に渡す画像用）
    func drawPart(_ part: AnalogPart, in ctx: GraphicsContext) {
        if let dir = face.photo {
            let name: String
            switch part {
            case .dial: name = "dial"
            case .dialOn: name = "dial-on"
            case .hour: name = "hour"
            case .minute: name = "minute"
            case .second: name = "second"
            case .cap: name = "cap"
            }
            if part == .second, face.secondStyle != .hand { return }
            if part == .dialOn, !face.hasDialOn { return }
            if let img = PhotoFaces.image(dir, name) {
                ctx.draw(Image(uiImage: img), in: CGRect(x: -150, y: -150, width: 300, height: 300))
            }
            return
        }
        let marks: [FaceMark]
        switch part {
        case .dial: marks = face.dial
        case .dialOn: marks = []
        case .hour: marks = face.hour
        case .minute: marks = face.minute
        case .second: marks = face.secondStyle == .dot ? secondDot : face.second
        case .cap: marks = face.cap
        }
        for m in marks { paint(m, in: ctx) }
    }

    private func drawMoving(_ ctx: GraphicsContext, _ t: AnalogTime) {
        let p = t.parts
        let a = AnalogMath.handAngles(h: p.h, mi: p.mi, s: p.s, ms: t.ms, motion: t.motion, h24: face.h24)
        let trust = t.trustSeconds

        switch face.secondStyle {
        case .dots:
            let on = trust ? AnalogMath.dotsOn(p.s) : 0
            for i in 0..<60 {
                let r = i % 5 == 0 ? 5.0 : 3.4
                let c = at(Double(i) * 6, 136)
                let shape = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                if i < on { ctx.fill(shape, with: .color(palette.digit)) } else { ctx.fill(shape, with: .color(palette.sub.opacity(0.35))) }
            }
        case .sector:
            if trust, a.second > 0 {
                ctx.fill(wedge(from: 0, to: min(a.second, 360), r: 132), with: .color(palette.digit.opacity(0.16)))
            }
        case .lit:
            if trust {
                var c = ctx
                if let r = AnalogMath.litRange(p.s) { c.clip(to: wedge(from: r.from, to: r.to, r: 215)) }
                drawPart(.dialOn, in: c)
            }
        case .hand, .dot:
            break
        }

        if let d = face.digital {
            var label = TimeFormat.timeLabel(p, t.hourFormat)
            if !trust, let r = label.range(of: #":\d\d(?=$| )"#, options: .regularExpression) { label.replaceSubrange(r, with: ":--") }
            text(label, size: d.size, weight: 500, color: palette.sub, baselineY: d.y, in: ctx)
        }
        if !trust {
            text(Lang.ja ? "-- 秒" : "-- s", size: 20, weight: 600, color: palette.stop, baselineY: face.digital != nil ? 92 : 58, in: ctx)
        }

        hand(.hour, a.hour, ctx)
        hand(.minute, a.minute, ctx)
        if trust, face.secondStyle == .hand || face.secondStyle == .dot { hand(.second, a.second, ctx) }
        drawPart(.cap, in: ctx)
    }

    private func hand(_ part: AnalogPart, _ deg: Double, _ ctx: GraphicsContext) {
        if face.photo != nil {
            // 影は回す前に付ける（影の向きが針と一緒に回らないように）
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(handShadow.opacity), radius: handShadow.blur, x: handShadow.dx, y: handShadow.dy))
                layer.rotate(by: .degrees(deg))
                drawPart(part, in: layer)
            }
        } else {
            var c = ctx
            c.rotate(by: .degrees(deg))
            drawPart(part, in: c)
        }
    }

    // MARK: 部品

    private func paint(_ m: FaceMark, in ctx: GraphicsContext) {
        var c = ctx
        switch m {
        case let .line(from, to, width, col, round, rotate):
            c.rotate(by: .degrees(rotate))
            var p = Path()
            p.move(to: pt(from))
            p.addLine(to: pt(to))
            c.stroke(p, with: .color(color(col)), style: StrokeStyle(lineWidth: width, lineCap: round ? .round : .butt))
        case let .rect(x, y, w, h, col, rotate):
            c.rotate(by: .degrees(rotate))
            c.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(color(col)))
        case let .circle(center, r, fill, stroke, lw):
            let shape = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            if let fill { c.fill(shape, with: .color(color(fill))) }
            if let stroke { c.stroke(shape, with: .color(color(stroke)), lineWidth: lw) }
        case let .text(s, at, size, weight, col):
            let resolved = c.resolve(Text(s).font(font(weight, size)).foregroundColor(color(col)))
            c.draw(resolved, at: pt(at), anchor: .center)
        case let .polygon(points, fill, stroke, lw):
            var p = Path()
            p.addLines(points.map(pt))
            p.closeSubpath()
            if let fill { c.fill(p, with: .color(color(fill))) }
            if let stroke { c.stroke(p, with: .color(color(stroke)), style: StrokeStyle(lineWidth: lw, lineJoin: .miter)) }
        }
    }

    /// 文字の下の線（ベースライン）を baselineY に合わせ、左右の真ん中に置く（SVG の text と同じ置き方）
    private func text(_ s: String, size: Double, weight: Int, color: Color, baselineY: Double, in ctx: GraphicsContext) {
        let resolved = ctx.resolve(Text(s).font(font(weight, size).monospacedDigit()).foregroundColor(color))
        let box = resolved.measure(in: CGSize(width: 600, height: 600))
        let base = resolved.firstBaseline(in: box)
        ctx.draw(resolved, at: CGPoint(x: -box.width / 2, y: baselineY - base), anchor: .topLeading)
    }

    private func pt(_ p: FacePoint) -> CGPoint { CGPoint(x: p.x, y: p.y) }

    private func at(_ deg: Double, _ r: Double) -> CGPoint {
        let a = deg * .pi / 180
        return CGPoint(x: r * sin(a), y: -r * cos(a))
    }

    /// 12時から時計回りに from〜to 度の扇形（半径 r）
    private func wedge(from: Double, to: Double, r: Double) -> Path {
        var p = Path()
        p.move(to: .zero)
        // 画面の座標は下向きが正なので、clockwise: false が見た目の時計回り
        p.addArc(center: .zero, radius: r, startAngle: .degrees(from - 90), endAngle: .degrees(to - 90), clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: フロート表示に渡す部品の画像

@MainActor
extension ClockPip.AnalogLayers {
    /// 見た目が同じなら同じ値（Web の analogLayers.ts の layersKey。数字の目盛りに使う書体も含める）
    static func key(_ a: Appearance) -> String {
        [a.analogFace, a.digit, a.separator, a.sub, a.backgroundColor, "\(a.font)", String(a.weight)].joined(separator: "|")
    }

    /// 文字盤と針を1枚ずつ、1辺 px の画像にする
    static func make(_ a: Appearance, px: CGFloat = 480) -> ClockPip.AnalogLayers? {
        let face = AnalogFaceDef.find(a.analogFace)
        let painter = AnalogPainter(face: face, look: a)
        func image(_ part: AnalogPart) -> UIImage? {
            let view = Canvas { ctx, size in
                ctx.translateBy(x: size.width / 2, y: size.height / 2)
                ctx.scaleBy(x: size.width / 300, y: size.height / 300)
                painter.drawPart(part, in: ctx)
            }
            .frame(width: px, height: px)
            let r = ImageRenderer(content: view)
            r.scale = 1
            r.isOpaque = false
            return r.uiImage
        }
        guard let dial = image(.dial), let hour = image(.hour), let minute = image(.minute),
              let second = image(.second), let cap = image(.cap)
        else { return nil }
        return ClockPip.AnalogLayers(
            key: key(a), dial: dial, hour: hour, minute: minute, second: second, cap: cap,
            dialOn: face.hasDialOn ? image(.dialOn) : nil,
            secondStyle: face.secondStyle.rawValue, handShadow: face.photo != nil, h24: face.h24,
            digitalY: face.digital?.y, digitalSize: face.digital?.size
        )
    }
}
