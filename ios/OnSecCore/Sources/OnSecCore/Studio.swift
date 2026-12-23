import Foundation

/// スタジオ（デジタルのスタジオ時計）の計算。見た目は App 側の StudioClock.swift
public enum StudioMath {
    /// 秒の下の桁。3 桁なら 0〜999、2 桁なら 1/100 秒（切り捨て）。0 桁なら空
    public static func fraction(ms: Double, digits: Int) -> String {
        let m = min(999, max(0, Int(ms.rounded(.down))))
        switch digits {
        case 3: return String(format: "%03d", m)
        case 2: return String(format: "%02d", m / 10)
        default: return ""
        }
    }

    /// 合っていないときに出す桁（数字の代わりの「-」）
    public static func unknownFraction(digits: Int) -> String {
        String(repeating: "-", count: max(0, digits))
    }

    /// 60 点の輪・60 目盛りのバーで、光らせる数（0 秒で 1 つ、59 秒で 60 個）
    public static func litCount(second s: Int) -> Int { min(60, max(0, s) + 1) }
}

/// リングスイープ：明るい点が 1 秒で 1 周する。真上を通る瞬間が秒の頭
extension StudioMath {
    /// 尾の長さ（60 点のうち）
    static let tail = 20.0

    /// 点 index（0 が真上）の明るさ 0〜1。ms は秒の頭からの経過
    public static func sweepLevel(index: Int, ms: Double) -> Double {
        let head = ms / 1000 * 60
        let d = (head - Double(index)).truncatingRemainder(dividingBy: 60)
        let behind = d < 0 ? d + 60 : d
        return behind < tail ? pow(1 - behind / tail, 1.6) : 0
    }
}

/// 次の正時までの残り。正時ちょうどの 1 秒間は 00:00（その正時まで）を出し、次の秒から 59:59 に変わる
public struct Backtime: Equatable, Sendable {
    public var minutes: Int, seconds: Int
    /// 向かっている正時（0〜23）
    public var targetHour: Int

    public init(_ p: TimeParts) {
        let left = (3600 - p.mi * 60 - p.s) % 3600
        minutes = left / 60
        seconds = left % 60
        targetHour = left == 0 ? p.h : (p.h + 1) % 24
    }
}

extension Appearance {
    /// LED スタジオの文字盤の色：数字の色が標準のままなら LED の赤、変えてあればその色
    public static let ledRed = "#FF3B30"

    /// 画面に出すときの見た目。LED スタジオは 7 セグの書体と LED の色にする。ほかはそのまま
    public var rendered: Appearance {
        guard display == .studio, studioFace == .led else { return self }
        var a = self
        a.font = .bundled("DSEG7")
        a.weight = 700
        if digit == Appearance.default.digit {
            a.digit = Self.ledRed
            a.separator = Self.ledRed
        }
        return a
    }
}
