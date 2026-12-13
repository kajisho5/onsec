import OnSecCore
import SwiftUI
import UIKit

/// 時計の後ろ：背景の色、背景の画像と暗さ、背景エフェクト（Web の body の背景と .fx の canvas）
struct BackgroundLayer: View {
    let look: Appearance
    let now: () -> Double
    let onNote: (String) -> Void

    var body: some View {
        ZStack {
            Color(hex: look.backgroundColor)
            if case let .image(id, dim) = look.background, let img = BackgroundImages.image(id) {
                // 画面いっぱいに切り抜いて敷き、上に黒を重ねて暗くする
                Color.clear
                    .overlay(Image(uiImage: img).resizable().scaledToFill())
                    .clipped()
                Color.black.opacity(dim)
            }
            if look.effect.id != "none", EffectSupport.available {
                EffectView(settings: look.effect, colorHex: look.effectColor, now: now, onReduce: onNote)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 背景に選んだ画像（アプリの中に保存したファイル）
@MainActor
enum BackgroundImages {
    private static var cache: [String: UIImage] = [:]
    private static var averages: [String: (Double, Double, Double)] = [:]

    static func image(_ id: String) -> UIImage? {
        if let img = cache[id] { return img }
        guard let url = FileStore.url(id), let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache[id] = img
        return img
    }

    /// 平均の色（数字との見分けやすさの計算に使う。Web の averageColor と同じく、小さく縮めて平均する）
    static func averageRGB(_ id: String) -> (Double, Double, Double)? {
        if let hit = averages[id] { return hit }
        guard let img = image(id)?.cgImage else { return nil }
        let w = 32, h = 32
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(
            data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        var r = 0.0, g = 0.0, b = 0.0
        for i in stride(from: 0, to: px.count, by: 4) {
            r += Double(px[i]); g += Double(px[i + 1]); b += Double(px[i + 2])
        }
        let n = Double(w * h)
        let avg = (r / n, g / n, b / n)
        averages[id] = avg
        return avg
    }
}
