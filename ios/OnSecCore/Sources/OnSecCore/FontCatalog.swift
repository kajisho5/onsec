// このファイルは scripts/ios-fonts.py が作る。手で直さない（書体の一覧は web/src/appearance/fontCatalog.ts）。

/// 書体の種類（id は日本語のまま。Web と同じ）
public enum FontCat: String, CaseIterable, Sendable {
    case standard = "標準"
    case condensed = "細長い"
    case futuristic = "近未来"
    case monospace = "等幅"
    case serif = "明朝・セリフ"
    case rounded = "丸い"
    case dot7seg = "ドット・7セグ"

    public var label: String {
        switch self {
        case .standard: L("標準", "Standard")
        case .condensed: L("コンデンス", "Condensed")
        case .futuristic: L("フューチャー", "Futuristic")
        case .monospace: L("等幅", "Monospace")
        case .serif: L("セリフ", "Serif")
        case .rounded: L("ラウンド", "Rounded")
        case .dot7seg: L("ドット・7セグ", "Dot / 7-seg")
        }
    }
}

extension FontDef {
    /// 同梱の47書体（Web と同じ並び）
    public static let all: [FontDef] = [
        FontDef(id: "Inter", label: "Inter", cat: .standard, faces: [FontFace(file: "Inter-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "Inter-Regular", weightAxis: 100...900)]),
        FontDef(id: "IBM Plex Sans", label: "IBM Plex Sans", cat: .standard, faces: [FontFace(file: "IBM-Plex-Sans-100-700.ttf", minWeight: 100, maxWeight: 700, postScriptName: "IBMPlexSans-Regular", weightAxis: 100...700)]),
        FontDef(id: "Manrope", label: "Manrope", cat: .standard, faces: [FontFace(file: "Manrope-200-800.ttf", minWeight: 200, maxWeight: 800, postScriptName: "Manrope-ExtraLight", weightAxis: 200...800)]),
        FontDef(id: "Space Grotesk", label: "Space Grotesk", cat: .standard, faces: [FontFace(file: "Space-Grotesk-300-700.ttf", minWeight: 300, maxWeight: 700, postScriptName: "SpaceGrotesk-Light", weightAxis: 300...700)]),
        FontDef(id: "Outfit", label: "Outfit", cat: .standard, faces: [FontFace(file: "Outfit-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "Outfit-Thin", weightAxis: 100...900)]),
        FontDef(id: "Sora", label: "Sora", cat: .standard, faces: [FontFace(file: "Sora-100-800.ttf", minWeight: 100, maxWeight: 800, postScriptName: "Sora-Regular", weightAxis: 100...800)]),
        FontDef(id: "Archivo", label: "Archivo", cat: .standard, faces: [FontFace(file: "Archivo-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "ArchivoSemiBold-Regular", weightAxis: 100...900)]),
        FontDef(id: "Rubik", label: "Rubik", cat: .standard, faces: [FontFace(file: "Rubik-300-900.ttf", minWeight: 300, maxWeight: 900, postScriptName: "Rubik-Light", weightAxis: 300...900)]),
        FontDef(id: "Roboto Flex", label: "Roboto Flex", cat: .standard, faces: [FontFace(file: "Roboto-Flex-100-1000.ttf", minWeight: 100, maxWeight: 1000, postScriptName: "RobotoFlex-Regular", weightAxis: 100...1000)]),
        FontDef(id: "Noto Sans JP", label: "Noto Sans JP", cat: .standard, faces: [FontFace(file: "Noto-Sans-JP-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "NotoSansJP-Thin", weightAxis: 100...900)]),
        FontDef(id: "Oswald", label: "Oswald", cat: .condensed, faces: [FontFace(file: "Oswald-200-700.ttf", minWeight: 200, maxWeight: 700, postScriptName: "Oswald-Regular", weightAxis: 200...700)]),
        FontDef(id: "Bebas Neue", label: "Bebas Neue", cat: .condensed, faces: [FontFace(file: "Bebas-Neue-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "BebasNeue-Regular", weightAxis: nil)]),
        FontDef(id: "Anton", label: "Anton", cat: .condensed, faces: [FontFace(file: "Anton-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "Anton-Regular", weightAxis: nil)]),
        FontDef(id: "Big Shoulders Display", label: "Big Shoulders Display", cat: .condensed, faces: [FontFace(file: "Big-Shoulders-Display-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "BigShouldersDisplay-Thin", weightAxis: 100...900)]),
        FontDef(id: "Teko", label: "Teko", cat: .condensed, faces: [FontFace(file: "Teko-300-700.ttf", minWeight: 300, maxWeight: 700, postScriptName: "Teko-Light", weightAxis: 300...700)]),
        FontDef(id: "Saira", label: "Saira", cat: .condensed, faces: [FontFace(file: "Saira-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "SairaThin-Regular", weightAxis: 100...900)]),
        FontDef(id: "Rajdhani", label: "Rajdhani", cat: .condensed, faces: [FontFace(file: "Rajdhani-300.ttf", minWeight: 300, maxWeight: 300, postScriptName: "Rajdhani-Light", weightAxis: nil), FontFace(file: "Rajdhani-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "Rajdhani-Regular", weightAxis: nil), FontFace(file: "Rajdhani-500.ttf", minWeight: 500, maxWeight: 500, postScriptName: "Rajdhani-Medium", weightAxis: nil), FontFace(file: "Rajdhani-600.ttf", minWeight: 600, maxWeight: 600, postScriptName: "Rajdhani-SemiBold", weightAxis: nil), FontFace(file: "Rajdhani-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "Rajdhani-Bold", weightAxis: nil)]),
        FontDef(id: "Orbitron", label: "Orbitron", cat: .futuristic, faces: [FontFace(file: "Orbitron-400-900.ttf", minWeight: 400, maxWeight: 900, postScriptName: "Orbitron-Regular", weightAxis: 400...900)]),
        FontDef(id: "Michroma", label: "Michroma", cat: .futuristic, faces: [FontFace(file: "Michroma-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "Michroma-Regular", weightAxis: nil)]),
        FontDef(id: "Audiowide", label: "Audiowide", cat: .futuristic, faces: [FontFace(file: "Audiowide-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "Audiowide-Regular", weightAxis: nil)]),
        FontDef(id: "Chakra Petch", label: "Chakra Petch", cat: .futuristic, faces: [FontFace(file: "Chakra-Petch-300.ttf", minWeight: 300, maxWeight: 300, postScriptName: "ChakraPetch-Light", weightAxis: nil), FontFace(file: "Chakra-Petch-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "ChakraPetch-Regular", weightAxis: nil), FontFace(file: "Chakra-Petch-500.ttf", minWeight: 500, maxWeight: 500, postScriptName: "ChakraPetch-Medium", weightAxis: nil), FontFace(file: "Chakra-Petch-600.ttf", minWeight: 600, maxWeight: 600, postScriptName: "ChakraPetch-SemiBold", weightAxis: nil), FontFace(file: "Chakra-Petch-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "ChakraPetch-Bold", weightAxis: nil)]),
        FontDef(id: "Exo 2", label: "Exo 2", cat: .futuristic, faces: [FontFace(file: "Exo-2-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "Exo2-Regular", weightAxis: 100...900)]),
        FontDef(id: "Unbounded", label: "Unbounded", cat: .futuristic, faces: [FontFace(file: "Unbounded-200-900.ttf", minWeight: 200, maxWeight: 900, postScriptName: "Unbounded-Regular", weightAxis: 200...900)]),
        FontDef(id: "JetBrains Mono", label: "JetBrains Mono", cat: .monospace, faces: [FontFace(file: "JetBrains-Mono-100-800.ttf", minWeight: 100, maxWeight: 800, postScriptName: "JetBrainsMono-Regular", weightAxis: 100...800)]),
        FontDef(id: "Space Mono", label: "Space Mono", cat: .monospace, faces: [FontFace(file: "Space-Mono-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "SpaceMono-Regular", weightAxis: nil), FontFace(file: "Space-Mono-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "SpaceMono-Bold", weightAxis: nil)]),
        FontDef(id: "IBM Plex Mono", label: "IBM Plex Mono", cat: .monospace, faces: [FontFace(file: "IBM-Plex-Mono-100.ttf", minWeight: 100, maxWeight: 100, postScriptName: "IBMPlexMono-Thin", weightAxis: nil), FontFace(file: "IBM-Plex-Mono-200.ttf", minWeight: 200, maxWeight: 200, postScriptName: "IBMPlexMono-ExtraLight", weightAxis: nil), FontFace(file: "IBM-Plex-Mono-300.ttf", minWeight: 300, maxWeight: 300, postScriptName: "IBMPlexMono-Light", weightAxis: nil), FontFace(file: "IBM-Plex-Mono-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "IBMPlexMono-Regular", weightAxis: nil), FontFace(file: "IBM-Plex-Mono-500.ttf", minWeight: 500, maxWeight: 500, postScriptName: "IBMPlexMono-Medium", weightAxis: nil), FontFace(file: "IBM-Plex-Mono-600.ttf", minWeight: 600, maxWeight: 600, postScriptName: "IBMPlexMono-SemiBold", weightAxis: nil), FontFace(file: "IBM-Plex-Mono-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "IBMPlexMono-Bold", weightAxis: nil)]),
        FontDef(id: "Fira Code", label: "Fira Code", cat: .monospace, faces: [FontFace(file: "Fira-Code-300-700.ttf", minWeight: 300, maxWeight: 700, postScriptName: "FiraCode-Light", weightAxis: 300...700)]),
        FontDef(id: "Roboto Mono", label: "Roboto Mono", cat: .monospace, faces: [FontFace(file: "Roboto-Mono-100-700.ttf", minWeight: 100, maxWeight: 700, postScriptName: "RobotoMono-Regular", weightAxis: 100...700)]),
        FontDef(id: "Red Hat Mono", label: "Red Hat Mono", cat: .monospace, faces: [FontFace(file: "Red-Hat-Mono-300-700.ttf", minWeight: 300, maxWeight: 700, postScriptName: "RedHatMono-Regular", weightAxis: 300...700)]),
        FontDef(id: "Share Tech Mono", label: "Share Tech Mono", cat: .monospace, faces: [FontFace(file: "Share-Tech-Mono-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "ShareTechMono-Regular", weightAxis: nil)]),
        FontDef(id: "Playfair Display", label: "Playfair Display", cat: .serif, faces: [FontFace(file: "Playfair-Display-400-900.ttf", minWeight: 400, maxWeight: 900, postScriptName: "PlayfairDisplay-Regular", weightAxis: 400...900)]),
        FontDef(id: "DM Serif Display", label: "DM Serif Display", cat: .serif, faces: [FontFace(file: "DM-Serif-Display-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "DMSerifDisplay-Regular", weightAxis: nil)]),
        FontDef(id: "Fraunces", label: "Fraunces", cat: .serif, faces: [FontFace(file: "Fraunces-100-900.ttf", minWeight: 100, maxWeight: 900, postScriptName: "Fraunces-Regular", weightAxis: 100...900)]),
        FontDef(id: "Instrument Serif", label: "Instrument Serif", cat: .serif, faces: [FontFace(file: "Instrument-Serif-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "InstrumentSerif-Regular", weightAxis: nil)]),
        FontDef(id: "Bodoni Moda", label: "Bodoni Moda", cat: .serif, faces: [FontFace(file: "Bodoni-Moda-400-900.ttf", minWeight: 400, maxWeight: 900, postScriptName: "BodoniModa11pt-Regular", weightAxis: 400...900)]),
        FontDef(id: "M PLUS Rounded 1c", label: "M PLUS Rounded 1c", cat: .rounded, faces: [FontFace(file: "M-PLUS-Rounded-1c-100.ttf", minWeight: 100, maxWeight: 100, postScriptName: "RoundedMplus1c-Thin", weightAxis: nil), FontFace(file: "M-PLUS-Rounded-1c-300.ttf", minWeight: 300, maxWeight: 300, postScriptName: "RoundedMplus1c-Light", weightAxis: nil), FontFace(file: "M-PLUS-Rounded-1c-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "RoundedMplus1c-Regular", weightAxis: nil), FontFace(file: "M-PLUS-Rounded-1c-500.ttf", minWeight: 500, maxWeight: 500, postScriptName: "RoundedMplus1c-Medium", weightAxis: nil), FontFace(file: "M-PLUS-Rounded-1c-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "RoundedMplus1c-Bold", weightAxis: nil), FontFace(file: "M-PLUS-Rounded-1c-800.ttf", minWeight: 800, maxWeight: 800, postScriptName: "RoundedMplus1c-ExtraBold", weightAxis: nil), FontFace(file: "M-PLUS-Rounded-1c-900.ttf", minWeight: 900, maxWeight: 900, postScriptName: "RoundedMplus1c-Black", weightAxis: nil)]),
        FontDef(id: "Nunito", label: "Nunito", cat: .rounded, faces: [FontFace(file: "Nunito-200-1000.ttf", minWeight: 200, maxWeight: 1000, postScriptName: "Nunito-ExtraLight", weightAxis: 200...1000)]),
        FontDef(id: "Quicksand", label: "Quicksand", cat: .rounded, faces: [FontFace(file: "Quicksand-300-700.ttf", minWeight: 300, maxWeight: 700, postScriptName: "Quicksand-Light", weightAxis: 300...700)]),
        FontDef(id: "Comfortaa", label: "Comfortaa", cat: .rounded, faces: [FontFace(file: "Comfortaa-300-700.ttf", minWeight: 300, maxWeight: 700, postScriptName: "Comfortaa-Regular", weightAxis: 300...700)]),
        FontDef(id: "DSEG7", label: "DSEG7 Classic", cat: .dot7seg, faces: [FontFace(file: "DSEG7-100-349.ttf", minWeight: 100, maxWeight: 349, postScriptName: "DSEG7Classic-Light", weightAxis: nil), FontFace(file: "DSEG7-350-549.ttf", minWeight: 350, maxWeight: 549, postScriptName: "DSEG7Classic-Regular", weightAxis: nil), FontFace(file: "DSEG7-550-900.ttf", minWeight: 550, maxWeight: 900, postScriptName: "DSEG7Classic-Bold", weightAxis: nil)]),
        FontDef(id: "DSEG7 Modern", label: "DSEG7 Modern", cat: .dot7seg, faces: [FontFace(file: "DSEG7-Modern-300.ttf", minWeight: 300, maxWeight: 300, postScriptName: "DSEG7Modern-Light", weightAxis: nil), FontFace(file: "DSEG7-Modern-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "DSEG7Modern-Regular", weightAxis: nil), FontFace(file: "DSEG7-Modern-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "DSEG7Modern-Bold", weightAxis: nil)]),
        FontDef(id: "DSEG14 Classic", label: "DSEG14 Classic", cat: .dot7seg, faces: [FontFace(file: "DSEG14-Classic-300.ttf", minWeight: 300, maxWeight: 300, postScriptName: "DSEG14Classic-Light", weightAxis: nil), FontFace(file: "DSEG14-Classic-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "DSEG14Classic-Regular", weightAxis: nil), FontFace(file: "DSEG14-Classic-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "DSEG14Classic-Bold", weightAxis: nil)]),
        FontDef(id: "VT323", label: "VT323", cat: .dot7seg, faces: [FontFace(file: "VT323-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "VT323-Regular", weightAxis: nil)]),
        FontDef(id: "Silkscreen", label: "Silkscreen", cat: .dot7seg, faces: [FontFace(file: "Silkscreen-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "Silkscreen-Regular", weightAxis: nil), FontFace(file: "Silkscreen-700.ttf", minWeight: 700, maxWeight: 700, postScriptName: "Silkscreen-Bold", weightAxis: nil)]),
        FontDef(id: "Press Start 2P", label: "Press Start 2P", cat: .dot7seg, faces: [FontFace(file: "Press-Start-2P-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "PressStart2P-Regular", weightAxis: nil)]),
        FontDef(id: "DotGothic16", label: "DotGothic16", cat: .dot7seg, faces: [FontFace(file: "DotGothic16-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "DotGothic16-Regular", weightAxis: nil)]),
        FontDef(id: "Major Mono Display", label: "Major Mono Display", cat: .dot7seg, faces: [FontFace(file: "Major-Mono-Display-400.ttf", minWeight: 400, maxWeight: 400, postScriptName: "MajorMonoDisplay-Regular", weightAxis: nil)]),
    ]
}
