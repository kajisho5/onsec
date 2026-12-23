import Foundation

/// 秒の頭で鳴らすトーンの決まりと波形
public enum ToneMode: String, CaseIterable, Sendable { case off, everySecond, everyMinute, timeSignal }
public enum ToneSound: String, CaseIterable, Sendable { case sine, click, wood }
/// 鳴らす音。pre と top は時報の予報音（440 Hz）と正報音（880 Hz）
public enum ToneKind: Hashable, Sendable { case mark(ToneSound), pre, top }

public enum ToneMath {
    /// UNIX 秒 second の頭で鳴らす音。鳴らさないときは nil
    public static func kind(mode: ToneMode, sound: ToneSound, second: Int) -> ToneKind? {
        let s = ((second % 60) + 60) % 60
        switch mode {
        case .off: return nil
        case .everySecond: return .mark(sound)
        case .everyMinute: return s == 0 ? .mark(sound) : nil
        case .timeSignal: return s == 0 ? .top : s >= 57 ? .pre : nil
        }
    }

    /// 波形（モノラル、−1〜1）。どれも 1 秒より短い（次の秒の音と重ならない）
    public static func samples(_ kind: ToneKind, sampleRate: Double) -> [Float] {
        func make(_ seconds: Double, _ f: (Double) -> Double) -> [Float] {
            (0..<Int(seconds * sampleRate)).map { Float(f(Double($0) / sampleRate)) }
        }
        /// 正弦波。頭は 1 ミリ秒、終わりは release 秒で立ち上げ・立ち下げ、ノイズが出ないようにする
        func sine(_ hz: Double, _ seconds: Double, release: Double) -> [Float] {
            make(seconds) { t in 0.5 * sin(2 * .pi * hz * t) * min(1, t / 0.001, (seconds - t) / release) }
        }
        switch kind {
        case .mark(.sine): return sine(1000, 0.05, release: 0.003)
        case .mark(.click): return make(0.012) { t in 0.8 * sin(2 * .pi * 2500 * t) * exp(-t / 0.002) }
        case .mark(.wood): return make(0.09) { t in (0.5 * sin(2 * .pi * 850 * t) + 0.3 * sin(2 * .pi * 1310 * t)) * exp(-t / 0.014) }
        case .pre: return sine(440, 0.1, release: 0.005)
        case .top: return sine(880, 0.8, release: 0.5)
        }
    }
}

/// リップシンク：音が鳴る秒の頭からのずれ
public enum LipSync {
    /// 正しい時刻を、いちばん近い秒の頭からのずれ（−500〜+500 ミリ秒）に直す。＋は音声遅延
    public static func offset(nowMs: Double) -> Double {
        let ms = nowMs - (nowMs / 1000).rounded(.down) * 1000
        return ms < 500 ? ms : ms - 1000
    }

    /// 「+79」「−120」「0」。マイナスは幅のそろった「−」
    public static func label(_ v: Double, decimals: Int = 0) -> String {
        let s = String(format: "%.\(decimals)f", abs(v))
        if Double(s) == 0 { return s }
        return (v < 0 ? "−" : "+") + s
    }
}
