import AVFoundation

/// 音の扱いをまとめて決める所。フロート表示（小窓は動画の再生と同じ扱い）とトーンが、互いの設定を消し合わないようにする
@MainActor
enum AudioSession {
    static var pip = false
    /// トーンを使っているか。nil は使っていない、true は消音モードでも鳴らす
    static var tone: Bool?

    /// いまの使い方に合わせる。ほかのアプリの音は止めない
    static func apply() throws {
        let s = AVAudioSession.sharedInstance()
        if !pip, tone == nil {
            try s.setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        if pip || tone == true {
            try s.setCategory(.playback, mode: pip ? .moviePlayback : .default, options: [.mixWithOthers])
        } else {
            // ambient は消音モードに従い、もともとほかの音と混ざる
            try s.setCategory(.ambient, mode: .default)
        }
        try s.setActive(true)
    }
}
