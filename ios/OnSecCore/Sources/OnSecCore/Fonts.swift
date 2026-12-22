// 同梱の書体。一覧（FontCatalog.swift）は scripts/ios-fonts.py が Web の fontCatalog.ts から作る。

/// 書体ファイル1つ。太さの範囲（Web の @font-face の font-weight と同じ）と、太さを変えられる書体なら wght 軸の範囲
public struct FontFace: Sendable, Equatable {
    public var file: String
    public var minWeight: Int
    public var maxWeight: Int
    public var postScriptName: String
    public var weightAxis: ClosedRange<Double>?

    public init(file: String, minWeight: Int, maxWeight: Int, postScriptName: String, weightAxis: ClosedRange<Double>?) {
        self.file = file
        self.minWeight = minWeight
        self.maxWeight = maxWeight
        self.postScriptName = postScriptName
        self.weightAxis = weightAxis
    }

    /// この書体ファイルで、指定の太さを描くときの wght の値（太さを変えられない書体は nil）
    public func axisValue(for weight: Int) -> Double? {
        guard let a = weightAxis else { return nil }
        let w = Double(min(max(weight, minWeight), maxWeight))
        return min(max(w, a.lowerBound), a.upperBound)
    }
}

public struct FontDef: Sendable, Identifiable {
    public var id: String
    public var label: String
    public var cat: FontCat
    public var faces: [FontFace]

    public init(id: String, label: String, cat: FontCat, faces: [FontFace]) {
        self.id = id
        self.label = label
        self.cat = cat
        self.faces = faces
    }

    public static func find(_ id: String) -> FontDef? { all.first { $0.id == id } }

    /// 時計に向く書体（一覧の先頭に「おすすめ」として出す）。離れても数字の形を見分けやすいものを選んである
    public static let recommended: [FontDef] = [
        "Archivo", "Inter", "Manrope", "Sora", "Roboto Flex", "Oswald", "Bebas Neue", "IBM Plex Mono", "DSEG7", "M PLUS Rounded 1c",
    ].compactMap(find)

    /// 一覧に出す名前（Archivo は標準）
    public var displayName: String { id == "Archivo" ? L("\(label)（標準）", "\(label) (default)") : label }

    /// 指定の太さで使う書体ファイル。ブラウザ（CSS）の決まりと同じ選び方をする：
    /// - 範囲に入る書体があればそれ
    /// - 400 未満：より細いもののうち近いもの、なければ太いもののうち近いもの
    /// - 500 より上：より太いもののうち近いもの、なければ細いもの
    /// - 400〜500：500 までの太いもの、なければ細いもの、なければ 500 より太いもの
    /// https://www.w3.org/TR/css-fonts-4/#font-style-matching
    public func face(for weight: Int) -> FontFace {
        if let f = faces.first(where: { $0.minWeight <= weight && weight <= $0.maxWeight }) { return f }
        let lighter = faces.filter { $0.maxWeight < weight }.sorted { $0.maxWeight > $1.maxWeight }
        let heavier = faces.filter { $0.minWeight > weight }.sorted { $0.minWeight < $1.minWeight }
        let pick: FontFace?
        if weight < 400 {
            pick = lighter.first ?? heavier.first
        } else if weight > 500 {
            pick = heavier.first ?? lighter.first
        } else {
            pick = heavier.first { $0.minWeight <= 500 } ?? lighter.first ?? heavier.first
        }
        return pick ?? faces[0]
    }
}

extension FontChoice {
    /// 書体の名前（Web の fontLabel と同じ）
    public func label(japanese j: Bool = Lang.ja) -> String {
        switch self {
        case .bundled(let id):
            if id == "Inter" { return L("Inter（標準）", "Inter (default)", japanese: j) }
            return FontDef.find(id)?.label ?? id
        case .local(let family):
            return L("\(family)（この端末）", "\(family) (this device)", japanese: j)
        case .file(_, _, let label):
            return L("\(label)（読み込んだ書体）", "\(label) (imported)", japanese: j)
        }
    }

    public var label: String { label() }
}
