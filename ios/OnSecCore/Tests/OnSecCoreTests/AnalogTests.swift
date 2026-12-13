import Testing
@testable import OnSecCore

// Web の web/src/clock/analog.test.ts と同じ値になること
@Suite struct AnalogTests {
    @Test func secondHandQuarters() {
        #expect(AnalogMath.handAngles(h: 12, mi: 0, s: 0, ms: 0, motion: .tick, h24: false).second == 0)
        #expect(AnalogMath.handAngles(h: 12, mi: 0, s: 15, ms: 999, motion: .tick, h24: false).second == 90)
        #expect(AnalogMath.handAngles(h: 12, mi: 0, s: 45, ms: 0, motion: .tick, h24: false).second == 270)
    }

    @Test func tickStaysSweepMoves() {
        #expect(AnalogMath.handAngles(h: 0, mi: 0, s: 10, ms: 500, motion: .tick, h24: false).second == 60)
        #expect(AnalogMath.handAngles(h: 0, mi: 0, s: 10, ms: 500, motion: .sweep, h24: false).second == 63)
    }

    @Test func hourHand() {
        #expect(AnalogMath.handAngles(h: 19, mi: 30, s: 0, ms: 0, motion: .tick, h24: false).hour == 225)
        #expect(AnalogMath.handAngles(h: 19, mi: 30, s: 0, ms: 0, motion: .tick, h24: true).hour == 292.5)
    }

    @Test func minuteHandFollowsSeconds() {
        #expect(AnalogMath.handAngles(h: 0, mi: 45, s: 30, ms: 0, motion: .tick, h24: false).minute == 273)
    }

    @Test func litRange() {
        #expect(AnalogMath.litRange(0)! == (-3, 3))
        #expect(AnalogMath.litRange(30)! == (-3, 183))
        #expect(AnalogMath.litRange(59) == nil)
        #expect(AnalogMath.dotsOn(0) == 1)
        #expect(AnalogMath.dotsOn(59) == 60)
    }

    @Test func facesMatchWebList() {
        #expect(AnalogFaceDef.all.map(\.id) == [
            "station", "countdown", "minimal", "roman", "numerals", "bold",
            "dotsec", "radar", "quarter", "h24", "dual", "outline",
            "photo-studio", "photo-steel", "photo-glass",
        ])
        #expect(AnalogFaceDef.find("nope").id == "station")
        #expect(AnalogFaceDef.find("photo-studio").hasDialOn)
        #expect(!AnalogFaceDef.find("photo-steel").hasDialOn)
    }

    @Test func faceParts() {
        let station = AnalogFaceDef.find("station")
        #expect(station.dial.count == 12)
        #expect(station.secondStyle == .dots)
        // 目盛り：5本ごとに太い。skipMinor の文字盤は 12 本だけ
        #expect(AnalogFaceDef.find("minimal").dial.count == 60)
        #expect(AnalogFaceDef.find("outline").dial.count == 13)
        // 空の文字は置かない（12・3・6・9 は 4 つ）
        let q = AnalogFaceDef.find("quarter").dial.filter { if case .text = $0 { return true }; return false }
        #expect(q.count == 4)
        #expect(AnalogFaceDef.find("h24").h24)
        #expect(AnalogFaceDef.find("dual").digital?.y == 58)
    }

    @Test func readsAnalogSettings() {
        let a = Appearance.sanitize(["display": "analog", "analogFace": "roman", "secondMotion": "sweep", "hourFormat": "h12ja"])
        #expect(a.display == .analog)
        #expect(a.analogFace == "roman")
        #expect(a.secondMotion == .sweep)
        let b = Appearance.sanitize(["display": "x", "analogFace": "nope", "secondMotion": 1])
        #expect(b.display == .digital)
        #expect(b.analogFace == Appearance.default.analogFace)
        #expect(b.secondMotion == .tick)
    }
}
