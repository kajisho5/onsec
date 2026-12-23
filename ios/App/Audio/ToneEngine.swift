import AVFoundation
import Observation
import OnSecCore
import QuartzCore

/// 正しい秒の頭でトーンを鳴らす。
/// 音は「何時何分に鳴らすか」を付けて先に予約する（画面の動きが遅れても、鳴る時刻はずれない）。
/// 端末の出力の遅れ（outputLatency）のぶんだけ早く出し、耳に届く時刻を秒の頭に合わせる。
/// 鳴らすのは、アプリが前に出ているときと、フロート表示を開いているときだけ
@MainActor
@Observable
final class ToneEngine {
    var mode: ToneMode { didSet { UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey); refresh() } }
    var sound: ToneSound { didSet { UserDefaults.standard.set(sound.rawValue, forKey: Self.soundKey); refresh() } }
    /// 消音モードでも鳴らす
    var ignoresSilent: Bool { didSet { UserDefaults.standard.set(ignoresSilent, forKey: Self.silentKey); refresh() } }
    /// リップシンクの画面を開いているあいだは、設定によらず毎秒 1 kHz を鳴らす
    var lipSync = false { didSet { refresh() } }
    var foreground = true { didSet { refresh() } }
    private(set) var error: String?
    /// 音の出口の名前と、無線（遅れが大きく、端末の申告どおりとは限らない）か
    private(set) var route: (name: String, wireless: Bool) = ("", false)

    private static let modeKey = "onsec.tone.mode", soundKey = "onsec.tone.sound", silentKey = "onsec.tone.ignoresSilent"
    /// 先に予約しておく長さ（ミリ秒）。時刻を合わせ直したときも、この時間のうちに新しい時刻に乗り換わる
    private static let horizonMs = 1500.0
    private static let rate = 48_000.0

    @ObservationIgnored private let time: TimeService
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var player: AVAudioPlayerNode?
    @ObservationIgnored private var buffers: [ToneKind: AVAudioPCMBuffer] = [:]
    @ObservationIgnored private var timer: Timer?
    /// どの設定で予約したか。変わったら予約を取り消してやり直す
    @ObservationIgnored private var plan = ""
    /// 予約を済ませた最後の秒（UNIX 秒）
    @ObservationIgnored private var scheduled = 0
    @ObservationIgnored private var retryAt = 0.0

    init(time: TimeService) {
        self.time = time
        let d = UserDefaults.standard
        mode = d.string(forKey: Self.modeKey).flatMap(ToneMode.init(rawValue:)) ?? .off
        sound = d.string(forKey: Self.soundKey).flatMap(ToneSound.init(rawValue:)) ?? .sine
        ignoresSilent = d.object(forKey: Self.silentKey) as? Bool ?? true
    }

    /// 設定が変わったときと、起動したときに呼ぶ
    func refresh() {
        retryAt = 0
        let wanted = lipSync || mode != .off
        if wanted, timer == nil {
            let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if !wanted {
            timer?.invalidate()
            timer = nil
        }
        tick()
    }

    private func tick() {
        let floating = ClockPip.shared.isActive
        // 未同期のときは鳴らさない（誤った時刻に合わせないため）。リップシンクは映像との差だけを見るので鳴らす
        let clockTone = mode != .off && time.status() != .unsynced && (foreground || (floating && ignoresSilent))
        guard (lipSync && foreground) || clockTone else {
            stop()
            return
        }
        let now = CACurrentMediaTime()
        guard now >= retryAt else { return }
        do {
            try start(silentToo: lipSync || ignoresSilent)
            if error != nil { error = nil }
        } catch {
            print("onsec: トーンを出力できませんでした: \(error)")
            self.error = error.localizedDescription
            stop()
            // 通話中などで出せないときは、2 秒おきに試す
            retryAt = now + 2
            return
        }
        schedule()
    }

    private func start(silentToo: Bool) throws {
        if AudioSession.tone != silentToo {
            AudioSession.tone = silentToo
            try AudioSession.apply()
        }
        let format = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 1)!
        if engine == nil {
            let e = AVAudioEngine(), p = AVAudioPlayerNode()
            e.attach(p)
            e.connect(p, to: e.mainMixerNode, format: format)
            engine = e
            player = p
        }
        guard let engine, let player else { return }
        // イヤホンの抜き差しや着信のあとは止まっているので、動かし直す
        if !engine.isRunning {
            try AudioSession.apply()
            try engine.start()
            plan = ""
        }
        if !player.isPlaying { player.play() }
        let out = AVAudioSession.sharedInstance().currentRoute.outputs.first
        let wireless = [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .airPlay].contains(out?.portType)
        let name = out?.portName ?? ""
        if route.name != name || route.wireless != wireless { route = (name, wireless) }
    }

    private func schedule() {
        guard let player else { return }
        let m: ToneMode = lipSync ? .everySecond : mode, s: ToneSound = lipSync ? .sine : sound
        let key = "\(m)|\(s)"
        let now = time.now(), host = CACurrentMediaTime()
        let current = Int((now / 1000).rounded(.down))
        // 設定が変わったときと、時刻が大きく動いたときは、予約を捨ててやり直す
        if key != plan || scheduled > current + 3 || scheduled < current - 1 {
            player.stop()
            player.play()
            plan = key
            scheduled = current
        }
        let latency = AVAudioSession.sharedInstance().outputLatency
        while Double(scheduled + 1) * 1000 - now < Self.horizonMs {
            scheduled += 1
            guard let kind = ToneMath.kind(mode: m, sound: s, second: scheduled) else { continue }
            let at = host + (Double(scheduled) * 1000 - now) / 1000 - latency
            // もう間に合わない音は鳴らさない（遅れて鳴ると、誤った秒の頭に聞こえる）
            guard at > host + 0.02, let b = buffer(kind) else { continue }
            player.scheduleBuffer(b, at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: at)), options: [], completionHandler: nil)
        }
    }

    private func buffer(_ kind: ToneKind) -> AVAudioPCMBuffer? {
        if let b = buffers[kind] { return b }
        let s = ToneMath.samples(kind, sampleRate: Self.rate)
        guard let f = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 1),
              let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(s.count)), let ch = b.floatChannelData else { return nil }
        for (i, v) in s.enumerated() { ch[0][i] = v }
        b.frameLength = AVAudioFrameCount(s.count)
        buffers[kind] = b
        return b
    }

    private func stop() {
        guard AudioSession.tone != nil || engine?.isRunning == true else { return }
        player?.stop()
        engine?.stop()
        plan = ""
        AudioSession.tone = nil
        do { try AudioSession.apply() } catch { print("onsec: 音の扱いを戻せませんでした: \(error)") }
    }
}
