// テンプレート20個（Web の web/src/appearance/appearance.ts の TEMPLATES、docs/templates.md）。
// 1つ押すと色・背景・書体・太さ・背景エフェクトがまとめて変わる。

public struct Template: Sendable, Identifiable {
    public var id: String
    public var label: String
    public var value: Appearance
}

extension Template {
    private static func tpl(
        _ id: String, _ label: String, digit: String, separator: String, sub: String, warn: String, stop: String,
        bg: String, font: String, weight: Int, effect: EffectSettings = .default
    ) -> Template {
        let d = Appearance.default
        return Template(id: id, label: label, value: Appearance(
            digit: digit, separator: separator, sub: sub, warn: warn, stop: stop, bgColor: bg, background: .color(bg),
            font: .bundled(font), weight: weight, effect: effect, transition: d.transition, display: d.display,
            analogFace: d.analogFace, secondMotion: d.secondMotion, hourFormat: d.hourFormat
        ))
    }

    private static func fx(_ id: String, _ strength: Double, _ color: String) -> EffectSettings {
        var e = EffectSettings.default
        e.id = id
        e.strength = strength
        e.color = color
        return e
    }

    public static let all: [Template] = [
        tpl("standard", L("標準", "Standard"), digit: "#E8E6E1", separator: "#8A8D90", sub: "#8A8D90", warn: "#E0A82E", stop: "#E5484D", bg: "#0B0C0D", font: "Archivo", weight: 700),
        tpl("light", L("ホワイト", "Light"), digit: "#111111", separator: "#9A9890", sub: "#6B6A66", warn: "#A86A00", stop: "#C8262C", bg: "#F2F0EB", font: "Inter", weight: 600),
        tpl("seg", L("7セグ アンバー", "7-seg Amber"), digit: "#FF9F1C", separator: "#FF9F1C", sub: "#A07A45", warn: "#E0A82E", stop: "#E5484D", bg: "#000000", font: "DSEG7", weight: 700),
        tpl("seg-red", L("7セグ レッド", "7-seg Red"), digit: "#FF2A2A", separator: "#FF2A2A", sub: "#C46A6A", warn: "#E0A82E", stop: "#E5484D", bg: "#070000", font: "DSEG7", weight: 700),
        tpl("seg-green", L("7セグ グリーン", "7-seg Green"), digit: "#3DFF6E", separator: "#3DFF6E", sub: "#4F9A63", warn: "#E0A82E", stop: "#E5484D", bg: "#000805", font: "DSEG7 Modern", weight: 700),
        tpl("nixie", L("ニキシー管", "Nixie"), digit: "#FF8A2A", separator: "#B5561A", sub: "#B07E5C", warn: "#E0A82E", stop: "#E5484D", bg: "#120703", font: "Big Shoulders Display", weight: 300, effect: fx("bokeh", 0.5, "#FF7A1A")),
        tpl("studio", L("スタジオ", "Studio"), digit: "#FF3B30", separator: "#FF3B30", sub: "#B8706A", warn: "#E0A82E", stop: "#E5484D", bg: "#000000", font: "Michroma", weight: 400, effect: fx("radial", 0.4, "#FF3B30")),
        tpl("broadcast", L("ブロードキャスト", "Broadcast"), digit: "#5CE1FF", separator: "#2F8CA6", sub: "#5B8A99", warn: "#E0A82E", stop: "#E5484D", bg: "#040A12", font: "Orbitron", weight: 600, effect: fx("scan", 0.6, "#5CE1FF")),
        tpl("terminal", L("ターミナル", "Terminal"), digit: "#33FF66", separator: "#1FA845", sub: "#3C9A55", warn: "#E0A82E", stop: "#E5484D", bg: "#020904", font: "VT323", weight: 400, effect: fx("scan", 0.5, "#33FF66")),
        tpl("pixel", L("ピクセル", "Pixel"), digit: "#FFD84A", separator: "#FF7A59", sub: "#9AA3C7", warn: "#E0A82E", stop: "#E5484D", bg: "#0E1633", font: "Press Start 2P", weight: 400, effect: fx("stars", 0.45, "#FFFFFF")),
        tpl("deep-sea", L("深海", "Deep Sea"), digit: "#C8F3F2", separator: "#5FA9AE", sub: "#5F8F95", warn: "#E0A82E", stop: "#E5484D", bg: "#03141C", font: "Manrope", weight: 300, effect: fx("caustic", 0.8, "#3FC1C9")),
        tpl("aurora", L("オーロラ", "Aurora"), digit: "#EFFBF6", separator: "#7FD6B8", sub: "#7FA59A", warn: "#E0A82E", stop: "#E5484D", bg: "#03100D", font: "Outfit", weight: 200, effect: fx("aurora", 1, "#4FE0B0")),
        tpl("starry", L("星空", "Starry Sky"), digit: "#FFFFFF", separator: "#8C93B0", sub: "#8C93B0", warn: "#E0A82E", stop: "#E5484D", bg: "#05070F", font: "Sora", weight: 200, effect: fx("galaxy", 0.5, "#C9D4FF")),
        tpl("snow", L("雪", "Snow"), digit: "#F4F7FA", separator: "#9FB0C2", sub: "#9FB0C2", warn: "#E0A82E", stop: "#E5484D", bg: "#1A2330", font: "Quicksand", weight: 500, effect: fx("snow", 0.45, "#FFFFFF")),
        tpl("ink", L("紙と墨", "Paper & Ink"), digit: "#161514", separator: "#8C857A", sub: "#6E685E", warn: "#A86A00", stop: "#C8262C", bg: "#EFE9DD", font: "Instrument Serif", weight: 400),
        tpl("gold", L("金と緑", "Gold & Green"), digit: "#D9B45B", separator: "#8E7A45", sub: "#8E9A85", warn: "#E0A82E", stop: "#E5484D", bg: "#0D2A20", font: "Playfair Display", weight: 600, effect: fx("gradient", 0.4, "#D9B45B")),
        tpl("neon", L("ネオン", "Neon"), digit: "#FF3D7F", separator: "#3DE0FF", sub: "#9A8A9A", warn: "#E0A82E", stop: "#E5484D", bg: "#07070A", font: "Unbounded", weight: 600, effect: fx("flow", 0.45, "#FF3D7F")),
        tpl("high-vis", L("高視認", "High Vis"), digit: "#111111", separator: "#111111", sub: "#3A3000", warn: "#7A3E00", stop: "#A3001B", bg: "#FFC400", font: "Anton", weight: 400),
        tpl("outdoor", L("屋外", "Outdoor"), digit: "#FFFFFF", separator: "#FFFFFF", sub: "#B0B0B0", warn: "#E0A82E", stop: "#E5484D", bg: "#000000", font: "Bebas Neue", weight: 400),
        tpl("drafting", L("製図", "Drafting"), digit: "#E6E1D3", separator: "#8A8478", sub: "#8A8478", warn: "#E0A82E", stop: "#E5484D", bg: "#161513", font: "IBM Plex Mono", weight: 500, effect: fx("contour", 0.6, "#E6E1D3")),
    ]
}
