import Testing
@testable import OnSecCore

@Suite struct EffectTests {
    @Test func catalogMatchesSettings() {
        #expect(EffectDef.all.map(\.id) == EffectCatalog.ids)
        #expect(EffectDef.all.filter(\.points).count == 6)
        #expect(EffectDef.all.filter(\.usesSecond).map(\.id) == ["pulse", "scan", "radial", "attract"])
        #expect(EffectDef.find("bokeh")?.index == 19)
    }

    @Test func secMinFollowsCorrectedTime() {
        let ms = 1_700_000_096_250.0
        let r = EffectClock.secMin(epochMs: ms, t: 3.7, syncToSecond: true)
        #expect(abs(r.sec - 0.25) < 1e-9)
        #expect(abs(r.min - ms.truncatingRemainder(dividingBy: 60000) / 60000) < 1e-9)
        let f = EffectClock.secMin(epochMs: ms, t: 90.5, syncToSecond: false)
        #expect(abs(f.sec - 0.5) < 1e-9)
        #expect(abs(f.min - (90.5 / 60 - 1)) < 1e-9)
    }

    @Test func reduction() {
        #expect(EffectClock.reducedParticles(50000) == 20000)
        #expect(EffectClock.reducedParticles(20000) == 5000)
        #expect(EffectClock.reducedParticles(5000) == nil)
        #expect(EffectClock.slowLimitMs(lowPower: false) == 22)
    }
}
