import AVFoundation
import AVKit
import CoreMedia
import OnSecCore
import UIKit

/// フロート表示（iPhone 本体のピクチャ・イン・ピクチャ）。
/// 時計の画面から「この瞬間の正しい時刻・同期の状態・色・字の画像」を受け取り、1秒ごとの絵を描いて小窓に流す。
///
/// 止まった時計を出さないための決まり：
/// - 絵は「その秒になった瞬間に出る」ように時刻つきで先に数秒ぶん積み、0.5秒ごとに積み直す。
/// - 積んだ最後に「更新が止まりました」の絵を置く。アプリが裏で止められて積み直せなくなると、数秒後にこの絵に変わる。
/// - 時刻は、受け取った時刻に「受け取ってからの経過」を足して進める。経過は端末が眠っている間も進む時計で測る。
@MainActor
final class ClockPip: NSObject {
    static let shared = ClockPip()

    /// 先に積む秒数。アプリが止められたとき、最大この秒数で「更新が止まりました」に変わる
    private static let horizon = 3
    /// 小窓の絵の大きさ。デジタルは横長、アナログは上に正方形の文字盤・下に同期の状態の1行
    /// （アナログは web/src/float/analogFrame.ts の ANALOG_FRAME と同じ）
    private static let digitalSize = CGSize(width: 600, height: 200)
    private static let analogSize = CGSize(width: 480, height: 480)

    let displayLayer = AVSampleBufferDisplayLayer()
    private var controller: AVPictureInPictureController?
    private var params: Params?
    /// アナログの部品の画像（見た目の変わったときだけ届く）
    private var layers: AnalogLayers?
    /// デジタルの字の画像（画面で選んだ書体で描いたもの。PipGlyphs.swift。見た目の変わったときだけ届く）
    private var glyphs: Glyphs?
    /// params を受け取った時点（端末が眠っている間も進む時計, ns）
    private var receivedAt: UInt64 = 0
    private var timer: Timer?
    private var startWaiter: CheckedContinuation<Void, any Error>?
    private var formatDescription: CMVideoFormatDescription?
    /// 秒の下の桁（ミリ秒など）を出すときの絵の間隔と、先に積む長さ。1 秒に 30 枚、1.5 秒ぶん
    private static let framesPerSecond = 30
    private static let frameHorizon = 45
    /// 描いた絵の控え（何枚目の絵か → 絵）。0.5 秒ごとに積み直すとき、同じ時刻の絵を描き直さない
    private var frameCache: [Int: CVPixelBuffer] = [:]
    private var frameCacheKey = ""

    var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }
    var isActive: Bool { controller?.isPictureInPictureActive ?? false }

    /// 小窓の元になる層を画面に置いたら呼ぶ（層が画面の中にないと小窓を開けない）
    func attach() {
        guard controller == nil, isSupported else { return }
        displayLayer.videoGravity = .resizeAspect
        let timebase = try? CMTimebase(sourceClock: .hostTimeClock)
        try? timebase?.setTime(CMClock.hostTimeClock.time)
        try? timebase?.setRate(1)
        displayLayer.controlTimebase = timebase
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let c = AVPictureInPictureController(contentSource: source)
        c.delegate = self
        c.requiresLinearPlayback = true
        controller = c
        refill()
    }

    // MARK: 時計の画面からの呼び出し

    func update(_ p: Params) {
        params = p
        if let l = p.analog {
            layers = l
            debugLog("layers \(l.secondStyle) \(Int(l.dial.size.width))px")
        }
        if let g = p.glyphs {
            glyphs = g
            debugLog("glyphs \(Int(g.height))px")
        }
        receivedAt = clock_gettime_nsec_np(CLOCK_MONOTONIC)
        if isActive { refill() }
    }

    /// 開いていれば閉じ、閉じていれば開く。開閉した後の状態（"open" / "closed"）を返す
    func toggle(_ p: Params) async throws -> String {
        update(p)
        guard let controller else { throw PipError.unsupported }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
            return "closed"
        }
        // 小窓は音の再生と同じ扱い。ほかのアプリの音は止めない
        do {
            AudioSession.pip = true
            try AudioSession.apply()
            refill()
            // 層に絵が入ってから開けるようになるまで、少し待つ
            for _ in 0..<30 where !controller.isPictureInPicturePossible {
                try await Task.sleep(for: .milliseconds(100))
            }
            guard controller.isPictureInPicturePossible else { throw PipError.notPossible }
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, any Error>) in
                startWaiter = cont
                controller.startPictureInPicture()
            }
        } catch {
            // 開けなかったときは、音の扱いを元に戻す（開けたときは、閉じたときに戻している）
            AudioSession.pip = false
            try? AudioSession.apply()
            throw error
        }
        startTimer()
        return "open"
    }

    // MARK: 絵を積む

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { ClockPip.shared.refill() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    #if DEBUG
    private var refills = 0
    #endif

    /// 積んである絵を捨て、今の秒から horizon 秒先までの絵と「更新が止まりました」の絵を積み直す
    func refill() {
        #if DEBUG
        refills += 1
        if refills % 10 == 0 {
            let state = UIApplication.shared.applicationState == .active ? "active" : "background"
            debugLog("refill \(refills) \(state) \(params?.display ?? "-") \(Face.hms(correctedNowMs()))")
        }
        #endif
        guard let timebase = displayLayer.controlTimebase else { return }
        let renderer = displayLayer.sampleBufferRenderer
        let hostNow = timebase.time.seconds
        let nowMs = correctedNowMs()
        let currentSecond = floor(nowMs / 1000)
        // flush は積んである絵だけを捨て、いま出ている絵は残す（ちらつかない）
        renderer.flush()
        // アナログは、送られてきた部品の画像が今の見た目の物であるときだけ描く（違う文字盤を出さない）
        var analog: AnalogLayers?
        if let params, params.display == "analog", let l = layers, l.key == params.analogKey { analog = l }
        // デジタルの字も、今の見た目の物であるときだけ使う
        var digits: Glyphs?
        if let params, params.display == "digital", let g = glyphs, g.key == params.glyphsKey { digits = g }
        // 秒の下の桁を出すとき（スタジオ）は、1 秒ごとではなく 1 秒に 30 枚の絵を積む
        if analog == nil, params?.timecode != nil || (params?.fractionDigits ?? 0) > 0 {
            refillFrames(hostNow: hostNow, nowMs: nowMs, glyphs: digits)
            return
        }
        if !frameCache.isEmpty { frameCache.removeAll() }
        // 今の秒の絵はすぐに出す
        enqueue(render(Face.clock(at: currentSecond * 1000, p: params, ageExtraMs: elapsedMs()), analog: analog, glyphs: digits), at: hostNow)
        for i in 1...Self.horizon {
            let secondMs = (currentSecond + Double(i)) * 1000
            let when = hostNow + (secondMs - nowMs) / 1000
            enqueue(render(Face.clock(at: secondMs, p: params, ageExtraMs: elapsedMs() + (secondMs - nowMs)), analog: analog, glyphs: digits), at: when)
        }
        let stopMs = (currentSecond + Double(Self.horizon + 1)) * 1000
        enqueue(render(Face.stopped(p: params), analog: analog, glyphs: digits), at: hostNow + (stopMs - nowMs) / 1000)
    }

    /// 秒の下の桁つきの絵を積む。絵は「1/30 秒の何枚目か」で決まる時刻のもの。
    /// タイムコードのときは、そのフレームレートの頭の時刻に合わせる（50・60 系は、描く重さを抑えるため 2 フレームに 1 枚）。
    /// 積み直しのたびに全部を描くと重いので、一度描いた絵は控えておき、新しく要る分だけ描く。
    /// 最後に「更新が止まりました」の絵を置くのは、1 秒ごとのときと同じ（アプリが止められたら 1.5 秒でこの絵に変わる）
    private func refillFrames(hostNow: Double, nowMs: Double, glyphs: Glyphs?) {
        let p = params
        let tc = p?.timecode
        // タイムコードは、その日の 0 時から数える
        var dayStart = 0.0
        if tc != nil, let zone = p?.timeZone {
            dayStart = nowMs - Timecode.msOfDay(TimeFormat.zoned(nowMs, zone), ms: nowMs - (nowMs / 1000).rounded(.down) * 1000)
            dayStart = dayStart.rounded()
        }
        let key = [
            p?.glyphsKey ?? "", glyphs == nil ? "0" : "1", p?.timeZone.identifier ?? "", p?.hourFormat ?? "",
            "\(p?.fractionDigits ?? 0)", "\(p?.synced ?? false)", "\(p?.attempted ?? false)", p?.bg.description ?? "", p?.timecode?.rawValue ?? "", "\(dayStart)",
        ].joined(separator: "|")
        if key != frameCacheKey {
            frameCacheKey = key
            frameCache.removeAll()
        }
        let fps = tc.map { $0.nominal > 30 ? $0.fps / 2 : $0.fps } ?? Double(Self.framesPerSecond)
        let first = Int(((nowMs - dayStart) * fps / 1000).rounded(.down))
        frameCache = frameCache.filter { $0.key >= first }
        for i in 0..<Self.frameHorizon {
            let k = first + i
            // 秒の変わり目（30 枚ごと）がちょうどの値になる順で計算する
            let t = dayStart + Double(k) * 1000 / fps
            let buffer = frameCache[k] ?? render(Face.clock(at: t, p: p, ageExtraMs: elapsedMs() + (t - nowMs)), analog: nil, glyphs: glyphs)
            frameCache[k] = buffer
            enqueue(buffer, at: i == 0 ? hostNow : hostNow + (t - nowMs) / 1000)
        }
        let stopMs = dayStart + Double(first + Self.frameHorizon) * 1000 / fps
        enqueue(render(Face.stopped(p: p), analog: nil, glyphs: glyphs), at: hostNow + (stopMs - nowMs) / 1000)
    }

    private func elapsedMs() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_MONOTONIC) &- receivedAt) / 1_000_000
    }

    private func correctedNowMs() -> Double {
        guard let params else { return Date().timeIntervalSince1970 * 1000 }
        return params.nowMs + elapsedMs()
    }

    private func enqueue(_ buffer: CVPixelBuffer?, at seconds: Double) {
        guard let buffer else { return }
        // デジタルとアナログで絵の大きさが変わるので、合わなくなったら作り直す
        if formatDescription.map({ !CMVideoFormatDescriptionMatchesImageBuffer($0, imageBuffer: buffer) }) ?? true {
            formatDescription = try? CMVideoFormatDescription(imageBuffer: buffer)
        }
        guard let formatDescription else { return }
        let pts = CMTime(seconds: seconds, preferredTimescale: 1_000_000)
        let timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        guard let sample = try? CMSampleBuffer(imageBuffer: buffer, formatDescription: formatDescription, sampleTiming: timing) else { return }
        displayLayer.sampleBufferRenderer.enqueue(sample)
    }

    // MARK: 絵を描く

    private func render(_ face: Face, analog: AnalogLayers?, glyphs: Glyphs?) -> CVPixelBuffer? {
        let size = analog == nil ? Self.digitalSize : Self.analogSize
        let w = Int(size.width), h = Int(size.height)
        var pb: CVPixelBuffer?
        let attrs: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary, kCVPixelBufferCGImageCompatibilityKey: true]
        guard CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb) == kCVReturnSuccess, let pb else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pb), width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        // UIKit の向き（左上が原点）で描く
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }
        let rect = CGRect(origin: .zero, size: size)
        if let analog {
            face.drawAnalog(in: rect, layers: analog)
        } else if let glyphs {
            face.draw(in: rect, glyphs: glyphs)
        } else {
            face.draw(in: rect)
        }
        return pb
    }
}

/// 開発用の記録（Debug ビルドだけ。CI のシミュレーターで小窓の動きを確かめる）
@inline(__always) func debugLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    FileHandle.standardError.write(Data("onsec-pip \(message())\n".utf8))
    #endif
}

enum PipError: LocalizedError {
    case unsupported, notPossible, failed(String)
    var errorDescription: String? {
        switch self {
        case .unsupported: Lang.ja ? "この端末はピクチャ・イン・ピクチャに対応していません" : "This device does not support Picture in Picture"
        case .notPossible: Lang.ja ? "いまは小窓を開けません" : "The floating window cannot open right now"
        case .failed(let m): m
        }
    }
}

extension ClockPip {
    /// 時計の画面から受け取る内容
    struct Params {
        var nowMs: Double
        var synced: Bool
        var attempted: Bool
        var errorMs: Double
        var syncAgeMs: Double
        var digit: UIColor
        var separator: UIColor
        var sub: UIColor
        var warn: UIColor
        var stop: UIColor
        var bg: UIColor
        var weight: Int
        /// "digital" / "analog"
        var display: String
        /// "h24" / "h12en" / "h12ja"（web/src/clock/format.ts の HourFormat）
        var hourFormat: String
        /// 時刻の地域（画面で選んだもの。web/src/timeZone.ts）
        var timeZone: TimeZone
        /// アナログのとき、どの部品の画像で描くか
        var analogKey: String
        /// 部品の画像（見た目が変わったときだけ届く）
        var analog: AnalogLayers?
        /// デジタルのとき、どの字の画像で描くか
        var glyphsKey: String
        /// 字の画像（見た目が変わったときだけ届く）
        var glyphs: Glyphs?
        /// 秒の下の桁の数（スタジオで「ミリ秒」なら 3、「1/100秒」なら 2。出さないときは 0）
        var fractionDigits = 0
        /// タイムコードを出すときのフレームレート（出さないときは nil）
        var timecode: TimecodeRate?
        /// 時刻の代わりに、次の正時までの残りを出す
        var backtime = false

        init(
            nowMs: Double, synced: Bool, attempted: Bool, errorMs: Double, syncAgeMs: Double,
            digit: UIColor, separator: UIColor, sub: UIColor, warn: UIColor, stop: UIColor, bg: UIColor, weight: Int,
            display: String, hourFormat: String, timeZone: TimeZone, analogKey: String, analog: AnalogLayers?,
            glyphsKey: String, glyphs: Glyphs?, fractionDigits: Int = 0, timecode: TimecodeRate? = nil, backtime: Bool = false
        ) {
            self.nowMs = nowMs
            self.synced = synced
            self.attempted = attempted
            self.errorMs = errorMs
            self.syncAgeMs = syncAgeMs
            self.digit = digit
            self.separator = separator
            self.sub = sub
            self.warn = warn
            self.stop = stop
            self.bg = bg
            self.weight = weight
            self.display = display
            self.hourFormat = hourFormat
            self.timeZone = timeZone
            self.analogKey = analogKey
            self.analog = analog
            self.glyphsKey = glyphsKey
            self.glyphs = glyphs
            self.fractionDigits = fractionDigits
            self.timecode = timecode
            self.backtime = backtime
        }
    }

    /// アナログ時計の部品（web/src/clock/analogLayers.ts の AnalogLayers）。
    /// 画像はどれも 300×300 の座標の正方形で、針は12時を向いている。回して重ねるだけで文字盤ができる
    struct AnalogLayers {
        var key: String
        var dial: UIImage
        var hour: UIImage
        var minute: UIImage
        var second: UIImage
        var cap: UIImage
        /// 点・目盛りがすべて光った文字盤（secondStyle が "lit" のときだけ）
        var dialOn: UIImage?
        /// "hand"（秒針）/ "dots"（外周の点が満ちる）/ "dot"（外周を点が回る）/ "sector"（扇形が広がる）
        /// / "lit"（文字盤の点が 12 時から今の秒まで光る。実物風の文字盤）
        var secondStyle: String
        /// 針に影を付ける（実物風の文字盤）
        var handShadow: Bool
        var h24: Bool
        var digitalY: Double?
        var digitalSize: Double?

        init(
            key: String, dial: UIImage, hour: UIImage, minute: UIImage, second: UIImage, cap: UIImage, dialOn: UIImage?,
            secondStyle: String, handShadow: Bool, h24: Bool, digitalY: Double?, digitalSize: Double?
        ) {
            self.key = key
            self.dial = dial
            self.hour = hour
            self.minute = minute
            self.second = second
            self.cap = cap
            self.dialOn = dialOn
            self.secondStyle = secondStyle
            self.handShadow = handShadow
            self.h24 = h24
            self.digitalY = digitalY
            self.digitalSize = digitalSize
        }
    }

    /// デジタルの字の画像（web/src/float/glyphs.ts の GlyphSet）。
    /// 画面で選んだ書体で描いた字（PipGlyphs.swift）を並べる
    struct Glyphs {
        var key: String
        var height: CGFloat
        var baseline: CGFloat
        var normal: [Character: UIImage]
        var stopped: [Character: UIImage]
        var period: [String: UIImage]

        init(key: String, height: CGFloat, baseline: CGFloat, normal: [Character: UIImage], stopped: [Character: UIImage], period: [String: UIImage]) {
            self.key = key
            self.height = height
            self.baseline = baseline
            self.normal = normal
            self.stopped = stopped
            self.period = period
        }
    }

    /// 小窓の1枚の絵
    struct Face {
        enum Mark { case none, warn, stop }
        /// 出す時刻（UNIX ms）。nil は「更新が止まりました」の絵
        var unixMs: Double?
        var mark: Mark
        var status: String
        var p: Params?

        /// 秒を信用してよいか。未同期のときは秒を出さない（画面の時計と同じ決まり）
        var trustSeconds: Bool { unixMs != nil && !(mark == .stop) }

        /// 同期の状態の決まりは web/src/sync/timeSync.ts の statusOf と同じ
        static func clock(at unixMs: Double, p: Params?, ageExtraMs: Double) -> Face {
            guard let p else { return Face(unixMs: unixMs, mark: .stop, status: "未同期（端末の時計）", p: nil) }
            if !p.synced {
                return p.attempted
                    ? Face(unixMs: unixMs, mark: .stop, status: "未同期（端末の時計）", p: p)
                    : Face(unixMs: unixMs, mark: .none, status: "時刻サーバーに問い合わせ中", p: p)
            }
            let age = p.syncAgeMs + ageExtraMs
            let err = p.errorMs + age * 50e-6
            if age > 5 * 60_000 { return Face(unixMs: unixMs, mark: .warn, status: "同期が\(sinceLabel(age))止まっています", p: p) }
            if err > 50 { return Face(unixMs: unixMs, mark: .warn, status: "誤差 \(errorLabel(err))（回線が遅い）", p: p) }
            return Face(unixMs: unixMs, mark: .none, status: "同期済み \(errorLabel(err))", p: p)
        }

        static func stopped(p: Params?) -> Face {
            Face(unixMs: nil, mark: .stop, status: "更新が止まりました。アプリを開いてください", p: p)
        }

        /// 秒の下の桁（出さないときは空）。秒を信じられないときと「更新が止まりました」の絵では「-」
        private var fraction: String {
            if p?.timecode != nil { return timecode.map { String(format: "%02d", $0.f) } ?? "--" }
            let n = p?.fractionDigits ?? 0
            guard n > 0 else { return "" }
            guard let unixMs, trustSeconds else { return StudioMath.unknownFraction(digits: n) }
            return StudioMath.fraction(ms: unixMs - (unixMs / 1000).rounded(.down) * 1000, digits: n)
        }

        /// この絵の時刻のタイムコード（出さない設定のときと、秒を信じられないときは nil）
        private var timecode: Timecode? {
            guard let rate = p?.timecode, let unixMs, trustSeconds else { return nil }
            // 絵の時刻はフレームの頭ちょうどなので、計算の誤差で 1 つ前に落ちないよう少しだけ進める
            let ms = unixMs - (unixMs / 1000).rounded(.down) * 1000 + 0.01, z = Zoned(unixMs, zone)
            return Timecode(msOfDay: Timecode.msOfDay(TimeParts(y: 0, mo: 1, d: 1, wd: 0, h: z.h, mi: z.mi, s: z.s), ms: ms), rate: rate)
        }

        /// 時:分:秒。タイムコードのときは、その番号のまま（いつも 24 時間表示）
        private func hms(_ parts: Zoned?, hour: String?) -> String {
            if let t = timecode { return String(format: "%02d:%02d:%02d", t.h, t.m, t.s) }
            if p?.backtime == true {
                guard let parts, trustSeconds else { return "--:--" }
                let b = Backtime(TimeParts(y: 0, mo: 1, d: 1, wd: 0, h: parts.h, mi: parts.mi, s: parts.s))
                return String(format: "%02d:%02d", b.minutes, b.seconds)
            }
            guard let parts, let hour else { return "--:--:--" }
            return "\(hour):" + String(format: "%02d:", parts.mi) + (trustSeconds ? String(format: "%02d", parts.s) : "--")
        }

        private var background: UIColor { p?.bg ?? UIColor(red: 0.043, green: 0.047, blue: 0.051, alpha: 1) }

        /// 字の画像がまだ届いていないとき（開いた直後の一瞬など）だけ使う。端末の書体で描く
        func draw(in rect: CGRect) {
            let stopped = unixMs == nil
            let format = p?.timecode != nil || p?.backtime == true ? "h24" : p?.hourFormat ?? "h24"
            let parts = unixMs.map { Zoned($0, zone) }
            let hp = parts.map { Face.hourParts($0.h, format) }
            // 小窓には同期の状態の文を出さない。秒を信じられないとき（未同期）は秒を「--」にする
            let digits = hms(parts, hour: hp?.hour)
            let period = hp?.period ?? ""
            let digitColor = stopped ? (p?.stop ?? .systemRed) : (p?.digit ?? .white)
            let sepColor = stopped ? digitColor : (p?.separator ?? .gray)
            background.setFill()
            UIRectFill(rect)

            // 時:分:秒。数字の幅がそろう字形で、小窓の幅いっぱいに出す
            // AM/PM・午前/午後は数字の 0.3 倍の大きさで、時の左に置く（画面の時計と同じ）
            let weight = Face.fontWeight(p?.weight ?? 600)
            let probe = UIFont.monospacedDigitSystemFont(ofSize: 100, weight: weight)
            let periodProbe = UIFont.systemFont(ofSize: 30, weight: .semibold)
            // タイムコードのフレームは同じ大きさで、ドロップフレームは「;」で区切る
            let tc = p?.timecode, point: Character = tc == nil ? "." : tc!.dropFrame ? ";" : ":"
            let frac = fraction.isEmpty ? "" : String(point) + fraction, fracScale: CGFloat = tc == nil ? 0.5 : 1
            let probeWidth = (digits as NSString).size(withAttributes: [.font: probe]).width
                + (frac as NSString).size(withAttributes: [.font: probe]).width * fracScale
                + (period.isEmpty ? 0 : (period as NSString).size(withAttributes: [.font: periodProbe]).width + 8)
            let size = min(100 * rect.width * 0.88 / max(probeWidth, 1), rect.height * 0.72)
            let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            let text = NSMutableAttributedString()
            if !period.isEmpty {
                text.append(NSAttributedString(string: period + " ", attributes: [
                    .font: UIFont.systemFont(ofSize: size * 0.3, weight: .semibold), .foregroundColor: p?.sub ?? .gray,
                    .baselineOffset: size * 0.42,
                ]))
            }
            for ch in digits {
                text.append(NSAttributedString(string: String(ch), attributes: [
                    .font: font, .foregroundColor: ch == ":" ? sepColor : digitColor,
                ]))
            }
            for ch in frac {
                text.append(NSAttributedString(string: String(ch), attributes: [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: size * fracScale, weight: weight),
                    .foregroundColor: ch == point ? sepColor : digitColor,
                ]))
            }
            let ts = text.size()
            text.draw(at: CGPoint(x: (rect.width - ts.width) / 2, y: rect.height * 0.5 - ts.height / 2))
        }

        /// デジタルを、画面で選んだ書体の字の画像で描く。並べ方は draw(in:) と同じ
        func draw(in rect: CGRect, glyphs g: Glyphs) {
            let stopped = unixMs == nil
            let format = p?.timecode != nil || p?.backtime == true ? "h24" : p?.hourFormat ?? "h24"
            let parts = unixMs.map { Zoned($0, zone) }
            let hp = parts.map { Face.hourParts($0.h, format) }
            let digits = hms(parts, hour: hp?.hour)
            let periodImage = (hp?.period).flatMap { g.period[$0] }
            background.setFill()
            UIRectFill(rect)

            let set = stopped ? g.stopped : g.normal
            let images = digits.compactMap { set[$0] }
            let gap: CGFloat = periodImage == nil ? 0 : g.height * 0.08
            // 秒の下の桁は、数字の半分の大きさで秒の右に置く。前に点を 1 つ。タイムコードのフレームは同じ大きさで、前に「:」か「;」
            let tc = p?.timecode
            let fracImages = fraction.compactMap { set[$0] }
            let fracScale: CGFloat = tc == nil ? 0.5 : 1
            let pointWidth: CGFloat = fracImages.isEmpty ? 0 : (set[":"]?.size.width ?? g.height * 0.25)
            let fracWidth = (pointWidth + fracImages.reduce(0) { $0 + $1.size.width }) * fracScale
            let total = images.reduce(0) { $0 + $1.size.width } + (periodImage.map { $0.size.width + gap } ?? 0) + fracWidth
            guard total > 0 else { return }
            // 小窓の幅いっぱい（高さは 8 割まで）に縮める
            let k = min(rect.width * 0.92 / total, rect.height * 0.8 / g.height)
            let h = g.height * k
            let top = rect.midY - h / 2
            var x = (rect.width - total * k) / 2
            // AM/PM・午前/午後は、数字の上端にそろえて時の左に置く
            if let pi = periodImage {
                pi.draw(in: CGRect(x: x, y: top, width: pi.size.width * k, height: pi.size.height * k))
                x += (pi.size.width + gap) * k
            }
            for img in images {
                let w = img.size.width * k
                img.draw(in: CGRect(x: x, y: top, width: w, height: h))
                x += w
            }
            guard !fracImages.isEmpty else { return }
            // タイムコードの区切りは「:」、ドロップフレームは「;」。「;」のない書体（7 セグなど）では、同じ意味で使われる「.」にする
            // 点は書体の「.」に頼らず丸で描く（7 セグの書体などは「.」が見えない）。数字の基準線にのせる
            let baselineY = top + g.baseline * k
            let fk = k * fracScale
            let r = g.height * fk * 0.07
            let pw = pointWidth * fk
            (stopped ? (p?.stop ?? .systemRed) : (p?.separator ?? .gray)).setFill()
            if let tc, let mark = set[tc.dropFrame ? ";" : ":"] {
                mark.draw(in: CGRect(x: x + (pw - mark.size.width * fk) / 2, y: baselineY - g.baseline * fk, width: mark.size.width * fk, height: g.height * fk))
            } else {
                UIBezierPath(ovalIn: CGRect(x: x + pw / 2 - r, y: baselineY - r * 2, width: r * 2, height: r * 2)).fill()
            }
            x += pw
            for img in fracImages {
                let w = img.size.width * fk
                // 小さい数字の基準線を、大きい数字の基準線にそろえる
                img.draw(in: CGRect(x: x, y: baselineY - g.baseline * fk, width: w, height: g.height * fk))
                x += w
            }
        }

        /// アナログ（web/src/float/analogFrame.ts の drawAnalogDial と同じ並べ方）。
        /// 文字盤だけの正方形（同期の状態の文は出さない）。「更新が止まりました」の絵は針を出さない
        func drawAnalog(in rect: CGRect, layers l: AnalogLayers) {
            background.setFill()
            UIRectFill(rect)
            guard let ctx = UIGraphicsGetCurrentContext() else { return }
            let side = rect.width
            let k = side / 300
            let center = CGPoint(x: side / 2, y: side / 2)
            l.dial.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            let trust = trustSeconds
            let parts = unixMs.map { Zoned($0, zone) }
            let digit = p?.digit ?? .white
            let sub = p?.sub ?? .gray

            func at(_ deg: Double, _ r: Double) -> CGPoint {
                let a = deg * .pi / 180
                return CGPoint(x: center.x + r * k * sin(a), y: center.y - r * k * cos(a))
            }
            if l.secondStyle == "dots" {
                for i in 0..<60 {
                    let on = trust && parts.map { i <= $0.s } == true
                    (on ? digit : sub.withAlphaComponent(0.35)).setFill()
                    let r = (i % 5 == 0 ? 5 : 3.4) * k
                    let c = at(Double(i) * 6, 136)
                    UIBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill()
                }
            }
            if l.secondStyle == "lit", trust, let parts, let on = l.dialOn {
                // 光った文字盤を、12 時の点から今の秒の点まで（点と点の間で切る。Web の analog.ts の litPath と同じ）
                ctx.saveGState()
                if parts.s < 59 {
                    let clip = UIBezierPath()
                    clip.move(to: center)
                    clip.addArc(withCenter: center, radius: side, startAngle: -.pi / 2 - 3 * .pi / 180,
                                endAngle: -.pi / 2 + Double(parts.s * 6 + 3) * .pi / 180, clockwise: true)
                    clip.close()
                    clip.addClip()
                }
                on.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
                ctx.restoreGState()
            }
            if l.secondStyle == "sector", trust, let parts, parts.s > 0 {
                let path = UIBezierPath()
                path.move(to: center)
                path.addArc(withCenter: center, radius: 132 * k, startAngle: -.pi / 2,
                            endAngle: -.pi / 2 + Double(parts.s) * 6 * .pi / 180, clockwise: true)
                path.close()
                digit.withAlphaComponent(0.16).setFill()
                path.fill()
            }
            if let parts, let y = l.digitalY, let size = l.digitalSize {
                var t = Face.timeLabel(parts, p?.hourFormat ?? "h24")
                if !trust, let r = t.range(of: #":\d\d(?=$| )"#, options: .regularExpression) { t.replaceSubrange(r, with: ":--") }
                drawCentered(t, font: .monospacedDigitSystemFont(ofSize: size * k, weight: .medium), color: sub, centerX: center.x, baselineY: center.y + y * k)
            }
            if !trust, unixMs != nil {
                drawCentered(Lang.ja ? "-- 秒" : "-- s", font: .systemFont(ofSize: 20 * k, weight: .semibold), color: p?.stop ?? .systemRed,
                             centerX: center.x, baselineY: center.y + (l.digitalY != nil ? 92 : 58) * k)
            }
            if let parts {
                let a = Face.handAngles(parts, h24: l.h24)
                func hand(_ img: UIImage, _ deg: Double) {
                    ctx.saveGState()
                    if l.handShadow {
                        // 影は回す前に決める（Core Graphics の影は回転の影響を受けないので、いつも右下へ落ちる。Web の HAND_SHADOW と同じ値）
                        ctx.setShadow(offset: CGSize(width: 1.6 * k, height: 2.4 * k), blur: 4.4 * k,
                                      color: UIColor.black.withAlphaComponent(0.5).cgColor)
                    }
                    ctx.translateBy(x: center.x, y: center.y)
                    ctx.rotate(by: deg * .pi / 180)
                    img.draw(in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
                    ctx.restoreGState()
                }
                hand(l.hour, a.hour)
                hand(l.minute, a.minute)
                if trust, l.secondStyle == "hand" || l.secondStyle == "dot" { hand(l.second, a.second) }
                l.cap.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            }
        }

        /// 文字の下の線（ベースライン）を baselineY に合わせ、左右の真ん中に置く
        private func drawCentered(_ s: String, font: UIFont, color: UIColor, centerX: CGFloat, baselineY: CGFloat) {
            let text = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
            let w = text.size().width
            text.draw(at: CGPoint(x: centerX - w / 2, y: baselineY - font.ascender))
        }

        static func fontWeight(_ w: Int) -> UIFont.Weight {
            switch w {
            case ..<150: .ultraLight
            case ..<250: .thin
            case ..<350: .light
            case ..<450: .regular
            case ..<550: .medium
            case ..<650: .semibold
            case ..<750: .bold
            case ..<850: .heavy
            default: .black
            }
        }

        /// 指定した地域の時・分・秒（web/src/clock/format.ts の toZoned と同じ）。地域は画面で選んだもの（最初は端末の地域）
        struct Zoned {
            var h: Int, mi: Int, s: Int
            init(_ unixMs: Double, _ zone: TimeZone) {
                let offset = zone.secondsFromGMT(for: Date(timeIntervalSince1970: unixMs / 1000))
                let sec = Int(floor(unixMs / 1000)) + offset
                let day = ((sec % 86_400) + 86_400) % 86_400
                h = day / 3600
                mi = (day / 60) % 60
                s = day % 60
            }
        }

        /// 地域がまだ届いていないとき（開いた直後の一瞬）は端末の地域
        var zone: TimeZone { p?.timeZone ?? .current }

        /// 24時間の 時:分:秒（開発用の記録に使う）
        static func hms(_ unixMs: Double) -> String {
            let j = Zoned(unixMs, .current)
            return String(format: "%02d:%02d:%02d", j.h, j.mi, j.s)
        }

        /// web/src/clock/format.ts の hourParts と同じ。AM/PM は正午 12 PM・午前0時 12 AM、午前/午後は正午 午後0・午前0時 午前0
        static func hourParts(_ h: Int, _ f: String) -> (hour: String, period: String) {
            switch f {
            case "h12en": return (String(h % 12 == 0 ? 12 : h % 12), h >= 12 ? "PM" : "AM")
            case "h12ja": return (String(h % 12), h >= 12 ? "午後" : "午前")
            default: return (String(format: "%02d", h), "")
            }
        }

        /// web/src/clock/format.ts の timeLabel と同じ
        static func timeLabel(_ j: Zoned, _ f: String) -> String {
            let hp = hourParts(j.h, f)
            let t = "\(hp.hour):" + String(format: "%02d:%02d", j.mi, j.s)
            if hp.period.isEmpty { return t }
            return f == "h12ja" ? hp.period + t : t + " " + hp.period
        }

        /// web/src/clock/analogFaces.ts の handAngles（1秒ごと）と同じ。12時が 0 度で時計回り
        static func handAngles(_ j: Zoned, h24: Bool) -> (hour: Double, minute: Double, second: Double) {
            let sec = Double(j.s)
            let min = Double(j.mi) + sec / 60
            let hour = h24 ? (Double(j.h) + min / 60) * 15 : (Double(j.h % 12) + min / 60) * 30
            return (hour, min * 6, sec * 6)
        }

        /// web/src/clock/format.ts の errorLabel と同じ
        static func errorLabel(_ ms: Double) -> String {
            if ms < 1000 { return "±\(max(1, Int(ms.rounded())))ミリ秒" }
            return "±" + String(format: "%.1f", ms / 1000) + "秒"
        }

        /// web/src/clock/format.ts の sinceLabel と同じ
        static func sinceLabel(_ ms: Double) -> String {
            let m = Int(ms / 60_000)
            if m < 60 { return "\(m)分" }
            return "\(m / 60)時間" + (m % 60 > 0 ? "\(m % 60)分" : "")
        }
    }
}

// MARK: 小窓の開閉の知らせ

extension ClockPip: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in
            debugLog("started")
            ClockPip.shared.startWaiter?.resume()
            ClockPip.shared.startWaiter = nil
        }
    }

    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: any Error) {
        let message = error.localizedDescription
        Task { @MainActor in
            debugLog("failed \(message)")
            ClockPip.shared.stopTimer()
            ClockPip.shared.startWaiter?.resume(throwing: PipError.failed(message))
            ClockPip.shared.startWaiter = nil
        }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in
            debugLog("stopped")
            ClockPip.shared.stopTimer()
            AudioSession.pip = false
            try? AudioSession.apply()
        }
    }

    nonisolated func pictureInPictureController(
        _ c: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(true)
    }
}

// 小窓の再生ボタンなどの扱い。時計は止めたり戻したりできない「生放送」として見せる
extension ClockPip: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {}

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { false }

    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    nonisolated func pictureInPictureController(
        _ c: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}

extension UIColor {
    /// "#RRGGBB" だけを受け付ける
    convenience init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
