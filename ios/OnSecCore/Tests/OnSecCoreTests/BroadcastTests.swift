import Foundation
import Testing
@testable import OnSecCore

@Suite struct TimecodeTests {
    private func text(_ index: Int, _ r: TimecodeRate) -> String {
        let t = Timecode(index: index, rate: r)
        return String(format: "%02d:%02d:%02d;%02d", t.h, t.m, t.s, t.f)
    }

    @Test func ドロップフレームは分の頭で番号を飛ばす() {
        #expect(text(1799, .df2997) == "00:00:59;29")
        #expect(text(1800, .df2997) == "00:01:00;02")
        #expect(text(3597, .df2997) == "00:01:59;29")
        #expect(text(3598, .df2997) == "00:02:00;02")
        #expect(text(17981, .df2997) == "00:09:59;29")
        #expect(text(17982, .df2997) == "00:10:00;00")
        #expect(text(3599, .df5994) == "00:00:59;59")
        #expect(text(3600, .df5994) == "00:01:00;04")
    }

    @Test func 一日の全フレームで番号が進み_飛ばした番号は出ない() {
        for r in TimecodeRate.allCases {
            let perDay = Timecode.frameIndex(msOfDay: 1e12, rate: r) + 1
            var last = -1, bad = 0
            for i in 0..<perDay {
                let t = Timecode(index: i, rate: r)
                let n = ((t.h * 60 + t.m) * 60 + t.s) * r.nominal + t.f
                if n <= last { bad += 1 }
                if r.dropFrame, t.s == 0, t.m % 10 != 0, t.f < r.drop { bad += 1 }
                last = n
            }
            #expect(bad == 0, "\(r)")
            #expect(last == r.nominal * 86_400 - 1, "\(r)")
        }
    }

    /// 画面の説明に書いている「実時刻との差は最大 約0.15秒」を確かめる
    @Test func ドロップフレームと実時刻の差() {
        for r in TimecodeRate.allCases {
            var worst = 0.0
            for i in stride(from: 0, to: Timecode.frameIndex(msOfDay: 1e12, rate: r), by: 7) {
                let t = Timecode(index: i, rate: r)
                let shown = Double((t.h * 60 + t.m) * 60 + t.s) * 1000 + Double(t.f) * 1000 / Double(r.nominal)
                worst = max(worst, abs(shown - Timecode.startMs(index: i, rate: r)))
            }
            #expect(r.dropFrame ? worst < 160 : worst < 0.001, "\(r) \(worst)")
            print("onsec-tc \(r.rawValue) worst \(worst)")
        }
    }

    @Test func フレームの頭の時刻はそのフレームになる() {
        for r in TimecodeRate.allCases {
            for i in [0, 1, 1800, 123_457, 2_000_000] {
                #expect(Timecode.frameIndex(msOfDay: Timecode.startMs(index: i, rate: r), rate: r) == i, "\(r) \(i)")
            }
        }
        #expect(Timecode(msOfDay: 86_399_999.9, rate: .df2997) == Timecode(index: 2_589_407, rate: .df2997))
    }

    @Test func 設定を保存して戻せる() throws {
        var a = Appearance.default
        a.timecodeRate = .f25
        a.ringMotion = .sweep
        let back = try #require(Appearance.decode(a.encode()))
        #expect(back.timecodeRate == .f25 && back.ringMotion == .sweep)
        let old = Appearance.sanitize(["display": "studio", "timecodeRate": "23"])
        #expect(old.timecodeRate == .df2997 && old.ringMotion == .tick)
        #expect(a.applying(template: Template.all[3].value).timecodeRate == .f25)
    }
}

@Suite struct ToneTests {
    @Test func 時報は57秒から予報音_0秒に正報音() {
        let k = (55...61).map { ToneMath.kind(mode: .timeSignal, sound: .sine, second: $0) }
        #expect(k == [nil, nil, .pre, .pre, .pre, .top, nil])
        #expect(ToneMath.kind(mode: .everyMinute, sound: .click, second: 120) == .mark(.click))
        #expect(ToneMath.kind(mode: .everyMinute, sound: .click, second: 121) == nil)
        #expect(ToneMath.kind(mode: .off, sound: .click, second: 0) == nil)
    }

    @Test func 波形は1秒より短く_音割れしない() {
        for k in [ToneKind.mark(.sine), .mark(.click), .mark(.wood), .pre, .top] {
            let s = ToneMath.samples(k, sampleRate: 48_000)
            #expect(!s.isEmpty && s.count < 48_000)
            #expect(s.allSatisfy { abs($0) <= 1 })
            // すぐ立ち上がる（秒の頭がぼやけない）
            #expect(s.prefix(144).contains { abs($0) > 0.1 })
            #expect(abs(s.last ?? 1) < 0.02)
        }
    }
}

@Suite struct LipSyncTests {
    @Test func ずれの表し方() {
        #expect(LipSync.offset(nowMs: 5_000) == 0)
        #expect(LipSync.offset(nowMs: 5_079) == 79)
        #expect(LipSync.offset(nowMs: 5_900) == -100)
        #expect(LipSync.label(79.4) == "+79")
        #expect(LipSync.label(-120) == "−120")
        #expect(LipSync.label(-0.3) == "0")
        #expect(LipSync.label(2.367, decimals: 1) == "+2.4")
    }

    @Test func スイープは秒の頭で真上がいちばん明るい() {
        let top = (0..<60).map { StudioMath.sweepLevel(index: $0, ms: 0) }
        #expect(top[0] == 1 && top.max() == 1)
        #expect(top[1] == 0 && top[59] > 0.9 && top[30] == 0)
        #expect(StudioMath.sweepLevel(index: 30, ms: 500) == 1)
    }
}

@Suite struct StudioFaceTests {
    private func parts(_ h: Int, _ m: Int, _ s: Int) -> TimeParts { TimeParts(y: 2026, mo: 12, d: 22, wd: 2, h: h, mi: m, s: s) }

    @Test func 正時までの残り() {
        let a = Backtime(parts(19, 46, 7))
        #expect(a.minutes == 13 && a.seconds == 53 && a.targetHour == 20)
        let zero = Backtime(parts(20, 0, 0))
        #expect(zero.minutes == 0 && zero.seconds == 0 && zero.targetHour == 20)
        let next = Backtime(parts(23, 0, 1))
        #expect(next.minutes == 59 && next.seconds == 59 && next.targetHour == 0)
    }

    @Test func LEDは標準の色のときだけ赤くする() {
        var a = Appearance.default
        #expect(a.rendered == a)
        a.display = .studio
        a.studioFace = .led
        #expect(a.rendered.digit == Appearance.ledRed && a.rendered.font == .bundled("DSEG7"))
        a.digit = "#3DFF6E"
        #expect(a.rendered.digit == "#3DFF6E")
    }

    @Test func 地域の短い名前() {
        #expect(Zone.city(TimeZone(identifier: "Asia/Tokyo")!) == "TOKYO")
        #expect(Zone.city(TimeZone(identifier: "America/New_York")!) == "NEW YORK")
        #expect(Zone.city(TimeZone(identifier: "UTC")!) == "UTC")
    }
}
