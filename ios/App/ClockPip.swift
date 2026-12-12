import AVFoundation
import AVKit
import CoreMedia
import UIKit

/// フロート表示（iPhone 本体のピクチャ・イン・ピクチャ）。
/// 時計の画面（Web）から「この瞬間の正しい時刻・同期の状態・色」を受け取り、アプリ側で1秒ごとの絵を描いて小窓に流す。
/// Web の動画の小窓は、アプリを裏に回すと画面の処理が止まり、時計も止まるおそれがあるため使わない。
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
    private static let size = CGSize(width: 600, height: 200)

    let displayLayer = AVSampleBufferDisplayLayer()
    private var controller: AVPictureInPictureController?
    private var params: Params?
    /// params を受け取った時点（端末が眠っている間も進む時計, ns）
    private var receivedAt: UInt64 = 0
    private var timer: Timer?
    private var startWaiter: CheckedContinuation<Void, any Error>?
    private var formatDescription: CMVideoFormatDescription?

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

    // MARK: Web からの呼び出し

    func update(_ p: Params) {
        params = p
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
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        try AVAudioSession.sharedInstance().setActive(true)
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
            debugLog("refill \(refills) \(state) \(Face.hms(correctedNowMs()))")
        }
        #endif
        guard let timebase = displayLayer.controlTimebase else { return }
        let renderer = displayLayer.sampleBufferRenderer
        let hostNow = timebase.time.seconds
        let nowMs = correctedNowMs()
        let currentSecond = floor(nowMs / 1000)
        // flush は積んである絵だけを捨て、いま出ている絵は残す（ちらつかない）
        renderer.flush()
        // 今の秒の絵はすぐに出す
        enqueue(render(Face.clock(at: currentSecond * 1000, p: params, ageExtraMs: elapsedMs())), at: hostNow)
        for i in 1...Self.horizon {
            let secondMs = (currentSecond + Double(i)) * 1000
            let when = hostNow + (secondMs - nowMs) / 1000
            enqueue(render(Face.clock(at: secondMs, p: params, ageExtraMs: elapsedMs() + (secondMs - nowMs))), at: when)
        }
        let stopMs = (currentSecond + Double(Self.horizon + 1)) * 1000
        enqueue(render(Face.stopped(p: params)), at: hostNow + (stopMs - nowMs) / 1000)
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
        if formatDescription == nil {
            formatDescription = try? CMVideoFormatDescription(imageBuffer: buffer)
        }
        guard let formatDescription else { return }
        let pts = CMTime(seconds: seconds, preferredTimescale: 1_000_000)
        let timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        guard let sample = try? CMSampleBuffer(imageBuffer: buffer, formatDescription: formatDescription, sampleTiming: timing) else { return }
        displayLayer.sampleBufferRenderer.enqueue(sample)
    }

    // MARK: 絵を描く

    private func render(_ face: Face) -> CVPixelBuffer? {
        let w = Int(Self.size.width), h = Int(Self.size.height)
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
        face.draw(in: CGRect(origin: .zero, size: Self.size))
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
        case .unsupported: "この端末はピクチャ・イン・ピクチャに対応していません"
        case .notPossible: "いまは小窓を開けません"
        case .failed(let m): m
        }
    }
}

extension ClockPip {
    /// Web から受け取る内容（web/src/float/nativeFloat.ts の NativeFloatParams）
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

        init(_ body: [String: Any]) throws {
            func num(_ k: String) throws -> Double {
                guard let v = body[k] as? NSNumber, v.doubleValue.isFinite else { throw PipError.failed("値が正しくありません（\(k)）") }
                return v.doubleValue
            }
            func flag(_ k: String) throws -> Bool {
                guard let v = body[k] as? Bool else { throw PipError.failed("値が正しくありません（\(k)）") }
                return v
            }
            func color(_ k: String) throws -> UIColor {
                guard let s = body[k] as? String, let c = UIColor(hex: s) else { throw PipError.failed("色の値が正しくありません（\(k)）") }
                return c
            }
            nowMs = try num("nowMs")
            synced = try flag("synced")
            attempted = try flag("attempted")
            errorMs = try num("errorMs")
            syncAgeMs = try num("syncAgeMs")
            digit = try color("digit")
            separator = try color("separator")
            sub = try color("sub")
            warn = try color("warn")
            stop = try color("stop")
            bg = try color("bg")
            weight = Int(try num("weight"))
        }
    }

    /// 小窓の1枚の絵
    struct Face {
        enum Mark { case none, warn, stop }
        var digits: String
        var mark: Mark
        var status: String
        var p: Params?

        /// 同期の状態の決まりは web/src/sync/timeSync.ts の statusOf と同じ
        static func clock(at unixMs: Double, p: Params?, ageExtraMs: Double) -> Face {
            let digits = hms(unixMs)
            guard let p else { return Face(digits: digits, mark: .stop, status: "未同期（端末の時計）", p: nil) }
            if !p.synced {
                return p.attempted
                    ? Face(digits: digits, mark: .stop, status: "未同期（端末の時計）", p: p)
                    : Face(digits: digits, mark: .none, status: "時刻サーバーに問い合わせ中", p: p)
            }
            let age = p.syncAgeMs + ageExtraMs
            let err = p.errorMs + age * 50e-6
            if age > 5 * 60_000 { return Face(digits: digits, mark: .warn, status: "同期が\(sinceLabel(age))止まっています", p: p) }
            if err > 50 { return Face(digits: digits, mark: .warn, status: "誤差 \(errorLabel(err))（回線が遅い）", p: p) }
            return Face(digits: digits, mark: .none, status: "同期済み \(errorLabel(err))", p: p)
        }

        static func stopped(p: Params?) -> Face {
            Face(digits: "--:--:--", mark: .stop, status: "更新が止まりました。アプリを開いてください", p: p)
        }

        func draw(in rect: CGRect) {
            let bg = p?.bg ?? UIColor(red: 0.043, green: 0.047, blue: 0.051, alpha: 1)
            let digitColor = mark == .stop && digits.hasPrefix("-") ? (p?.stop ?? .systemRed) : (p?.digit ?? .white)
            let sepColor = mark == .stop && digits.hasPrefix("-") ? digitColor : (p?.separator ?? .gray)
            bg.setFill()
            UIRectFill(rect)

            // 時:分:秒。数字の幅がそろう字形で、小窓の幅いっぱいに出す
            let weight = Face.fontWeight(p?.weight ?? 600)
            let probe = UIFont.monospacedDigitSystemFont(ofSize: 100, weight: weight)
            let probeWidth = (digits as NSString).size(withAttributes: [.font: probe]).width
            let size = min(100 * rect.width * 0.88 / max(probeWidth, 1), rect.height * 0.52)
            let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            let text = NSMutableAttributedString()
            for ch in digits {
                text.append(NSAttributedString(string: String(ch), attributes: [
                    .font: font, .foregroundColor: ch == ":" ? sepColor : digitColor,
                ]))
            }
            let ts = text.size()
            text.draw(at: CGPoint(x: (rect.width - ts.width) / 2, y: rect.height * 0.40 - ts.height / 2))

            // 同期の状態の1行。正常は補足の色だけ、手を出す必要があるときだけ形と色を付ける
            let lineColor: UIColor = switch mark {
            case .none: p?.sub ?? .gray
            case .warn: p?.warn ?? .systemYellow
            case .stop: p?.stop ?? .systemRed
            }
            let prefix = switch mark { case .none: ""; case .warn: "▲ "; case .stop: "■ " }
            let small = UIFont.systemFont(ofSize: rect.height * 0.12, weight: .medium)
            let line = NSAttributedString(string: prefix + status, attributes: [.font: small, .foregroundColor: lineColor])
            let ls = line.size()
            let x = max(8, (rect.width - ls.width) / 2)
            line.draw(in: CGRect(x: x, y: rect.height * 0.78 - ls.height / 2, width: rect.width - x * 2, height: ls.height))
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

        /// 日本時間（UTC+9、夏時間なし）の 時:分:秒（web/src/clock/format.ts の toJst・hms と同じ）
        static func hms(_ unixMs: Double) -> String {
            let s = Int((unixMs + 9 * 3_600_000) / 1000)
            let day = ((s % 86_400) + 86_400) % 86_400
            return String(format: "%02d:%02d:%02d", day / 3600, (day / 60) % 60, day % 60)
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
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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
