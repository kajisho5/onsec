import Foundation
import Testing
@testable import OnSecCore

@Suite struct StudioTests {
    @Test func 秒の下の桁() {
        #expect(StudioMath.fraction(ms: 386.9, digits: 3) == "386")
        #expect(StudioMath.fraction(ms: 7, digits: 3) == "007")
        #expect(StudioMath.fraction(ms: 386.9, digits: 2) == "38")
        #expect(StudioMath.fraction(ms: 999.99, digits: 2) == "99")
        #expect(StudioMath.fraction(ms: 500, digits: 0) == "")
        #expect(StudioMath.unknownFraction(digits: 3) == "---")
    }

    @Test func 光らせる数() {
        #expect(StudioMath.litCount(second: 0) == 1)
        #expect(StudioMath.litCount(second: 42) == 43)
        #expect(StudioMath.litCount(second: 59) == 60)
    }

    @Test func スタジオの設定を保存して戻せる() throws {
        var a = Appearance.default
        a.display = .studio
        a.studioFace = .timecode
        a.msDigits = 2
        let back = try #require(Appearance.decode(a.encode()))
        #expect(back.display == .studio)
        #expect(back.studioFace == .timecode)
        #expect(back.msDigits == 2)
    }

    @Test func 知らない値は初期値() {
        let a = Appearance.sanitize(["display": "wall", "studioFace": "x", "msDigits": 5])
        #expect(a.display == .digital)
        #expect(a.studioFace == .ring)
        #expect(a.msDigits == 3)
        #expect(Appearance.sanitize(["msDigits": true]).msDigits == 3)
    }

    @Test func テンプレートを選んでもスタジオの設定は残る() {
        var a = Appearance.default
        a.display = .studio
        a.studioFace = .bar
        a.msDigits = 0
        let b = a.applying(template: Template.all[3].value)
        #expect(b.display == .studio && b.studioFace == .bar && b.msDigits == 0)
    }
}
