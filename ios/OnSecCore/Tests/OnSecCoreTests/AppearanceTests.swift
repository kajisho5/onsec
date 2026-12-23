import Foundation
import Testing
@testable import OnSecCore

@Suite struct AppearanceTests {
    @Test func 保存した形から同じ見た目に戻る() throws {
        var a = Appearance.default
        a.font = .bundled("DSEG7")
        a.background = .image(id: "img-1", dim: 0.35)
        a.effect.id = "aurora"
        a.effect.color = "#4FE0B0"
        a.hourFormat = .h12ja
        a.weight = 300
        let back = try #require(Appearance.decode(a.encode()))
        #expect(back == a)
    }

    @Test func Webで保存したJSONも読める() throws {
        let web = ##"{"digit":"#FF9F1C","separator":"#FF9F1C","sub":"#A07A45","warn":"#E0A82E","stop":"#E5484D","bgColor":"#000000","background":{"kind":"color","color":"#000000"},"font":{"kind":"bundled","name":"DSEG7"},"weight":700,"effect":{"id":"none","strength":0.6,"speed":1,"color":null,"particles":20000,"syncToSecond":true,"lowPower":false,"inFloat":false},"transition":"slide","display":"digital","analogFace":"station","secondMotion":"tick","hourFormat":"h24"}"##
        let a = try #require(Appearance.decode(Data(web.utf8)))
        #expect(a.sameLook(Template.all.first { $0.id == "seg" }!.value))
        #expect(a.weight == 700)
        #expect(a.effect.strength == 0.6)
        #expect(a.effect.speed == 1)
    }

    @Test func おすすめの書体はどれも一覧にある() {
        #expect(FontDef.recommended.count == 10)
        #expect(FontDef.recommended.first?.id == "Archivo")
    }

    @Test func 標準のテンプレートは初期値と同じ見た目() {
        #expect(Appearance.default.sameLook(Template.all[0].value))
    }

    @Test func 壊れた所は初期値で埋める() {
        let a = Appearance.sanitize(["digit": "red", "weight": 5000, "font": ["kind": "bundled", "name": "Comic"], "effect": ["strength": 9, "particles": 7, "id": "nope"]])
        #expect(a.digit == Appearance.default.digit)
        #expect(a.weight == Appearance.default.weight)
        #expect(a.font == .bundled("Archivo"))
        #expect(a.effect.strength == 1)
        #expect(a.effect.particles == 20000)
        #expect(a.effect.id == "none")
        // 切り替わり方の項目がない古い設定は「瞬時」
        #expect(a.transition == .instant)
        #expect(Appearance.sanitize(nil).transition == .slide)
        // 数の 1 は true/false ではなく数として読む
        #expect(Appearance.sanitize(["effect": ["strength": 1]]).effect.strength == 1)
        #expect(Appearance.sanitize(["effect": ["lowPower": true]]).effect.lowPower == true)
    }

    @Test func テンプレートの小さい文字の色は背景に対して読める濃さ() {
        for t in Template.all {
            let r = Contrast.ratio(fg: t.value.sub, bg: t.value.bgColor)
            #expect(r >= Contrast.minimum, "\(t.id) の小さい文字の色の比が \(r)")
        }
    }

    @Test func テンプレートは20個で書体はどれも同梱のもの() {
        #expect(Template.all.count == 20)
        #expect(Set(Template.all.map(\.id)).count == 20)
        for t in Template.all {
            guard case .bundled(let id) = t.value.font else { Issue.record("\(t.id)"); continue }
            #expect(FontDef.find(id) != nil, "\(t.id) の書体 \(id) がない")
        }
    }

    @Test func テンプレートを当てても切り替わり方と時刻の表し方は残す() {
        var cur = Appearance.default
        cur.transition = .roll
        cur.hourFormat = .h12en
        cur.effect.particles = 50000
        cur.effect.lowPower = true
        let nixie = Template.all.first { $0.id == "nixie" }!.value
        let a = cur.applying(template: nixie)
        #expect(a.transition == .roll)
        #expect(a.hourFormat == .h12en)
        #expect(a.effect.particles == 50000 && a.effect.lowPower)
        #expect(a.effect.id == "bokeh" && a.effect.color == "#FF7A1A" && a.effect.strength == 0.5)
        #expect(a.sameLook(nixie))
        #expect(!cur.sameLook(nixie))
    }

    @Test func 見分けやすさ() {
        #expect(abs(Contrast.ratio(fg: "#FFFFFF", bg: "#000000") - 21) < 0.001)
        #expect(Contrast.ratio(fg: "#111111", bg: "#FFC400") > Contrast.minimum)
        #expect(Contrast.ratio(fg: "#777777", bg: "#888888") < Contrast.minimum)
    }
}

@Suite struct FontTests {
    @Test func 書体は47種() {
        #expect(FontDef.all.count == 47)
        #expect(Set(FontDef.all.map(\.id)).count == 47)
    }

    @Test func 太さに合う書体ファイルをブラウザと同じ決まりで選ぶ() throws {
        let dseg = try #require(FontDef.find("DSEG7"))
        #expect(dseg.face(for: 700).postScriptName == "DSEG7Classic-Bold")
        #expect(dseg.face(for: 400).postScriptName == "DSEG7Classic-Regular")
        #expect(dseg.face(for: 200).postScriptName == "DSEG7Classic-Light")
        let raj = try #require(FontDef.find("Rajdhani"))
        #expect(raj.face(for: 900).minWeight == 700)
        #expect(raj.face(for: 100).minWeight == 300)
        #expect(raj.face(for: 450).minWeight == 500)
        let bebas = try #require(FontDef.find("Bebas Neue"))
        #expect(bebas.face(for: 900).minWeight == 400)
        let inter = try #require(FontDef.find("Inter"))
        #expect(inter.face(for: 600).axisValue(for: 600) == 600)
        let plex = try #require(FontDef.find("IBM Plex Sans"))
        #expect(plex.face(for: 900).axisValue(for: 900) == 700)
    }
}

@Suite struct LayoutTests {
    @Test func 横長は1行を枠いっぱい() throws {
        let l = try #require(DigitalLayout.fit(rootWidth: 956, rootHeight: 440, faceHeight: 300, digitEm: 0.62, sepEm: 0.3, hourFormat: .h24, hourDigits: 2, compact: false))
        #expect(!l.portrait)
        // 幅：956×0.9 ÷ (0.62×6 + 0.3×2) = 199、高さ：300 ÷ 1.05 = 285 → 199
        #expect(l.size == 199)
    }

    @Test func 縦長は時分を上に小さく秒を下に大きく() throws {
        let l = try #require(DigitalLayout.fit(rootWidth: 440, rootHeight: 956, faceHeight: 800, digitEm: 0.62, sepEm: 0.3, hourFormat: .h24, hourDigits: 2, compact: false))
        #expect(l.portrait)
        #expect(l.hmSize <= l.size * DigitalLayout.hmToSec + 1)
        #expect(l.size == (440 * 0.94 / (2 * 0.62)).rounded(.down))
    }

    @Test func 電池() {
        #expect(BatteryReading(level: 0.2, charging: false).isLow)
        #expect(!BatteryReading(level: 0.2, charging: true).isLow)
        #expect(!BatteryReading(level: 0.21, charging: false).isLow)
        #expect(BatteryReading(level: 0.825, charging: false).percent == 83)
    }
}

@Suite struct BrokenDataTests {
    @Test func とても大きな数が入っていても落ちずに初期値に戻す() {
        let a = Appearance.sanitize(["msDigits": 1e30, "effect": ["id": "snow", "particles": 1e300]])
        #expect(a.msDigits == Appearance.default.msDigits)
        #expect(a.effect.particles == Appearance.sanitize(["effect": ["id": "snow"]]).effect.particles)
    }

    @Test func 全角の英数字は色として受け付けない() {
        #expect(Appearance.isHex("#FF00aa"))
        #expect(!Appearance.isHex("#ＦＦ００００"))
    }
}
