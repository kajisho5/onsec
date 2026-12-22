import MetalKit
import OnSecCore
import SwiftUI
import UIKit

// 背景エフェクトを描く面（Web の web/src/effects/renderer.ts と host.ts の役目）。
// 透明な Metal の面を背景の上、時計の下に置く。描き方は Effects.metal。
// 重すぎるとき（描く間隔が 22ms を超える状態が3秒続く）は、粒子を減らすか解像度を下げて知らせる。

/// この端末で背景エフェクトを描けるか（Metal が使えるか）
@MainActor
enum EffectSupport {
    static let available: Bool = MTLCreateSystemDefaultDevice() != nil
}

struct EffectView: UIViewRepresentable {
    let settings: EffectSettings
    /// 色（"数字と同じ" のときは数字の色）
    let colorHex: String
    /// 正しい時刻（UNIX ms）
    let now: () -> Double
    /// 重いので軽くしたときの知らせ
    let onReduce: (String) -> Void

    func makeCoordinator() -> EffectRenderer { EffectRenderer() }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.isUserInteractionEnabled = false
        view.delegate = context.coordinator
        context.coordinator.attach(view)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        let c = context.coordinator
        c.now = now
        c.onReduce = onReduce
        c.set(settings, color: Contrast.rgb(colorHex))
    }

    static func dismantleUIView(_ view: MTKView, coordinator: EffectRenderer) {
        coordinator.detach()
    }
}

@MainActor
final class EffectRenderer: NSObject, @preconcurrency MTKViewDelegate {
    let device = MTLCreateSystemDefaultDevice()
    private var queue: MTLCommandQueue?
    private var fieldPipeline: MTLRenderPipelineState?
    private var pointsPipeline: MTLRenderPipelineState?
    private weak var view: MTKView?
    private var observers: [NSObjectProtocol] = []

    var now: () -> Double = { Date().timeIntervalSince1970 * 1000 }
    var onReduce: (String) -> Void = { _ in }

    private var settings = EffectSettings.default
    private var color: (Double, Double, Double) = (1, 1, 1)
    /// 重いので減らした粒子の数（設定は変えない。エフェクトを変えると元に戻す）
    private var particleOverride: Int?
    private var key = ""
    private var t: Double = 0
    private var lastNow: CFTimeInterval?
    /// 解像度の倍率（端末の画素の倍率。上限 2。重いときは 1 に下げる）
    private var scale: CGFloat = min(2, UIScreen.main.scale)
    private var reducedScale = false
    // 重さの測り方（Web の FrameLoop と同じ）
    private var sumInterval: Double = 0
    private var count = 0
    private var windowStart: CFTimeInterval = 0
    private var quietUntil: CFTimeInterval = 0
    private var failed = false
    private var toldFailure = false

    override init() {
        super.init()
        guard let device else {
            failed = true
            return
        }
        queue = device.makeCommandQueue()
        do {
            guard let lib = device.makeDefaultLibrary() else { throw EffectError.noLibrary }
            fieldPipeline = try Self.pipeline(device, lib, vertex: "fx_full_vertex", fragment: "fx_field", blend: false)
            pointsPipeline = try Self.pipeline(device, lib, vertex: "fx_points_vertex", fragment: "fx_points_fragment", blend: true)
        } catch {
            failed = true
            print("onsec: 背景エフェクトの準備に失敗しました: \(error)")
        }
    }

    private enum EffectError: Error { case noLibrary }

    private static func pipeline(_ device: MTLDevice, _ lib: MTLLibrary, vertex: String, fragment: String, blend: Bool) throws -> MTLRenderPipelineState {
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: vertex)
        d.fragmentFunction = lib.makeFunction(name: fragment)
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        if blend {
            // 色は「濃さを掛けた後」の値（Web の blendFunc(ONE, ONE_MINUS_SRC_ALPHA) と同じ）
            let c = d.colorAttachments[0]!
            c.isBlendingEnabled = true
            c.rgbBlendOperation = .add
            c.alphaBlendOperation = .add
            c.sourceRGBBlendFactor = .one
            c.sourceAlphaBlendFactor = .one
            c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        return try device.makeRenderPipelineState(descriptor: d)
    }

    func attach(_ v: MTKView) {
        view = v
        v.contentScaleFactor = scale
        let nc = NotificationCenter.default
        observers = [
            nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateRunning() }
            },
            nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateRunning() }
            },
            // 表に戻る知らせの時点では、まだ「裏にいる」と読めることがある。表に出きった所でも確かめる
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateRunning() }
            },
            // 端末の「視差効果を減らす」を切り替えたら、すぐに従う
            nc.addObserver(forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateRunning() }
            },
            // 端末が熱くなったら背景を軽くし、冷めたら戻す
            nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.resetMeasure(quiet: 2)
                    self?.updateRunning()
                }
            },
        ]
        updateRunning()
    }

    func detach() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        view?.isPaused = true
    }

    func set(_ s: EffectSettings, color c: (Double, Double, Double)) {
        let newKey = "\(s.id)|\(s.particles)"
        if newKey != key {
            key = newKey
            particleOverride = nil
            resetMeasure(quiet: 2)
        }
        if s.lowPower != settings.lowPower { resetMeasure(quiet: 2) }
        settings = s
        color = (c.0 / 255, c.1 / 255, c.2 / 255)
        updateRunning()
    }

    /// 何も描かないときと、アプリが裏にいるときは止める。
    /// 端末の「視差効果を減らす」が入っているときは、動かさずに止まった絵を1枚だけ出す
    private func updateRunning() {
        guard let view else { return }
        let background = UIApplication.shared.applicationState == .background
        if failed, settings.id != "none", !toldFailure {
            toldFailure = true
            onReduce(L("背景エフェクトを停止しました（描画エラー）", "Background effect stopped (this device could not draw it)"))
        }
        let still = UIAccessibility.isReduceMotionEnabled
        let on = !failed && settings.id != "none" && settings.strength > 0 && !background && !still
        // 止まった絵が、動き出す前の何もない絵にならないようにする
        if still, t == 0 { t = 20 }
        // 省電力のときと、端末が熱いときは 30（slow）。ふだんは画面のいちばん速い描き替え（ProMotion なら 120）。
        // 熱いまま描き続けると、端末が画面全体の描き替えを遅くして、時計の数字まで飛び飛びになる
        view.preferredFramesPerSecond = slow ? 30 : ScreenRate.max
        if on {
            if view.isPaused { lastNow = nil; resetMeasure(quiet: 2) }
            view.isPaused = false
        } else {
            view.isPaused = true
            // 前の絵を消す（動きを減らしているときは、止まった絵を描き直す）
            lastNow = nil
            view.draw()
        }
    }

    /// 30 fps に落として描くか
    private var slow: Bool {
        settings.lowPower || [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
    }

    private func resetMeasure(quiet: Double) {
        let n = CACurrentMediaTime()
        sumInterval = 0
        count = 0
        windowStart = n
        quietUntil = n + quiet
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // 止めている間は自動で描き直されない。画面の大きさ（向き）が変わったら、止まった絵を描き直す
        guard view.isPaused else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let view = self.view, view.isPaused else { return }
                self.lastNow = nil
                view.draw()
            }
        }
    }

    func draw(in view: MTKView) {
        let nowSys = CACurrentMediaTime()
        let dt = lastNow.map { min(0.1, nowSys - $0) } ?? 0
        if let last = lastNow, nowSys >= quietUntil {
            sumInterval += (nowSys - last) * 1000
            count += 1
        }
        lastNow = nowSys
        guard let queue, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer()
        else { return }
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let enc = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        defer {
            enc.endEncoding()
            buffer.present(drawable)
            buffer.commit()
        }
        let s = settings
        guard s.id != "none", s.strength > 0, let def = EffectDef.find(s.id) else { return }
        t += dt * s.speed
        let particles = particleOverride ?? s.particles
        let sm = EffectClock.secMin(epochMs: now(), t: t, syncToSecond: s.syncToSecond)
        let size = view.drawableSize
        var u = FxUniforms(
            a: SIMD4(Float(size.width), Float(size.height), Float(t), Float(sm.sec)),
            b: SIMD4(Float(sm.min), Float(particles), Float(s.strength), Float(def.index)),
            fg: SIMD4(Float(color.0), Float(color.1), Float(color.2), 0)
        )
        if def.points {
            guard let p = pointsPipeline else { return }
            enc.setRenderPipelineState(p)
            enc.setVertexBytes(&u, length: MemoryLayout<FxUniforms>.stride, index: 0)
            enc.setFragmentBytes(&u, length: MemoryLayout<FxUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particles)
        } else {
            guard let p = fieldPipeline else { return }
            enc.setRenderPipelineState(p)
            enc.setFragmentBytes(&u, length: MemoryLayout<FxUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        checkLoad(nowSys, def: def, particles: particles)
    }

    /// 重いときの自動の軽量化（Web の FrameLoop.checkLoad と同じ決まり）
    private func checkLoad(_ n: CFTimeInterval, def: EffectDef, particles: Int) {
        guard (n - windowStart) * 1000 >= 3000, count >= 10 else { return }
        let avg = sumInterval / Double(count)
        if avg > EffectClock.slowLimitMs(lowPower: slow) {
            if def.points, let to = EffectClock.reducedParticles(particles) {
                particleOverride = to
                onReduce(L("負荷軽減：パーティクル数を \(Self.count(particles)) → \(Self.count(to)) に変更しました", "Running slowly, so particles were reduced from \(Self.count(particles)) to \(Self.count(to))"))
            } else if !reducedScale, scale > 1 {
                reducedScale = true
                scale = 1
                view?.contentScaleFactor = 1
                onReduce(L("負荷軽減：背景の解像度を下げました", "Running slowly, so effect detail was lowered"))
            }
        }
        resetMeasure(quiet: 1)
    }

    private static func count(_ n: Int) -> String {
        Lang.ja ? (n >= 10000 ? "\(n / 10000)万" : "\(n / 1000)千") : "\(n / 1000)k"
    }
}

/// Effects.metal の FxUniforms と同じ並び（16 バイトずつ）
struct FxUniforms {
    var a: SIMD4<Float>
    var b: SIMD4<Float>
    var fg: SIMD4<Float>
}
