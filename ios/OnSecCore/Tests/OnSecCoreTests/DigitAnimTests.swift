import Testing
@testable import OnSecCore

@Suite struct DigitAnimTests {
    @Test func easeEnds() {
        #expect(DigitAnim.ease(0) == 0)
        #expect(DigitAnim.ease(1) == 1)
        // 動き始めが速い（半分の時間で 8 割以上進む）
        #expect(DigitAnim.ease(0.5) > 0.8)
    }

    @Test func finishedAfter120ms() {
        for tr in Transition.allCases {
            let f = DigitAnim.frame(tr, elapsedMs: 120)
            #expect(f.old == nil)
            #expect(f.new == DigitLayer())
        }
    }

    @Test func slideStart() {
        let f = DigitAnim.frame(.slide, elapsedMs: 0)
        #expect(f.old == DigitLayer(dy: 0, opacity: 1))
        #expect(f.new == DigitLayer(dy: 0.6, opacity: 0))
    }

    @Test func rollHalves() {
        let a = DigitAnim.frame(.roll, elapsedMs: 30)
        #expect(a.old?.scaleY == 0.5)
        #expect(a.new.scaleY == 0)
        let b = DigitAnim.frame(.roll, elapsedMs: 90)
        #expect(b.old == nil)
        #expect(b.new.scaleY == 0.5)
    }

    @Test func instantNeverAnimates() {
        #expect(DigitAnim.frame(.instant, elapsedMs: 0).old == nil)
    }

    @Test func nextDrawLandsJustAfterBoundary() {
        // 正しい時刻が端末の時計より 250 ms 進んでいる
        let shift = 250.0
        let d = 1_000_000.0 + 500 - shift // 正しい時刻で 1000.500 秒
        #expect(DigitAnim.nextDraw(afterDeviceMs: d, shiftMs: shift, animating: false) == 1_001_000 + 1 - shift)
        // 秒の頭から 10 ms：動いている間は 1/60 秒ごと
        let d2 = 1_001_010.0 - shift
        let n = DigitAnim.nextDraw(afterDeviceMs: d2, shiftMs: shift, animating: true)
        #expect(abs(n - (1_001_000 + 1000.0 / 60 - shift)) < 1e-6)
    }
}

@Suite struct ScheduleTests {
    @Test func alwaysMovesForward() {
        // どこから始めても、次の時刻は必ず今より後で、2秒ぶんで 2 回は秒の頭を通る
        for shift in [-333.3, 0, 250, 999.9] {
            var d = 5_000_000.123 - shift
            var boundaries = 0
            for _ in 0..<100 {
                let n = DigitAnim.nextDraw(afterDeviceMs: d, shiftMs: shift, animating: true)
                #expect(n > d)
                let into = (n + shift).truncatingRemainder(dividingBy: 1000)
                if abs(into - 1) < 1e-6 { boundaries += 1 }
                d = n
            }
            #expect(boundaries >= 2)
        }
    }

    @Test func 速い画面では細かく描く() {
        let shift = 0.0
        // 秒の頭から 10 ミリ秒：60 なら 16.7 ミリ秒、120 なら 8.3 ミリ秒の刻みの次
        let d = 1_000_010.0
        let n60 = DigitAnim.nextDraw(afterDeviceMs: d, shiftMs: shift, animating: true, fps: 60)
        let n120 = DigitAnim.nextDraw(afterDeviceMs: d, shiftMs: shift, animating: true, fps: 120)
        #expect(abs(n60 - (1_000_000 + 1000.0 / 60)) < 0.001)
        #expect(abs(n120 - (1_000_000 + 2 * 1000.0 / 120)) < 0.001)
    }
}
