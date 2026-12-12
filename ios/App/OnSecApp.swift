import SwiftUI

/// onsec（現場時計）の Web 版を、iPhone アプリの中で全画面に開く。
/// 画面（時刻合わせ・表示・見た目の設定）は Web と同じものをアプリに同梱して開く（BundledWebHandler）。時刻だけ時刻サーバーに問い合わせる。
/// アプリ側が足すのは「画面を消さない」「状態バーとホームバーを隠す」「開けないときの案内」「画面の向きの固定」「フロート表示（ClockPip）」だけ。
@main
struct OnSecApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ClockScreen()
        }
    }
}

struct ClockScreen: View {
    @State private var model = WebModel()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            // フロート表示の元になる層。小窓を開くには画面の中に置く必要がある（時計の画面の後ろに隠れている）
            PipHostView().ignoresSafeArea()
            ClockWebView(model: model)
                .ignoresSafeArea()
                .opacity(model.state == .loaded ? 1 : 0)
            switch model.state {
            case .loading:
                ProgressView()
                    .tint(.gray)
            case .failed(let message):
                FailedView(message: message) { model.reload() }
            case .loaded:
                EmptyView()
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear { OrientationLock.shared.apply() }
        .onChange(of: phase, initial: true) { _, now in
            // 時計を出している間は、画面が自動で消えないようにする
            UIApplication.shared.isIdleTimerDisabled = (now == .active)
        }
    }
}

struct FailedView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Rectangle()
                    .fill(Color(red: 0.898, green: 0.282, blue: 0.302))
                    .frame(width: 13, height: 13)
                    .accessibilityHidden(true)
                Text("時計の画面を開けませんでした")
                    .font(.headline)
            }
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("もう一度開く", action: retry)
                .buttonStyle(.bordered)
                .padding(.top, 4)
        }
        .foregroundStyle(Color(red: 0.91, green: 0.90, blue: 0.88))
        .padding(28)
        .frame(maxWidth: 520, alignment: .leading)
    }
}

struct PipHostView: UIViewRepresentable {
    final class Host: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            ClockPip.shared.displayLayer.frame = bounds
        }
    }

    func makeUIView(context: Context) -> Host {
        let v = Host()
        v.isUserInteractionEnabled = false
        v.layer.addSublayer(ClockPip.shared.displayLayer)
        ClockPip.shared.attach()
        return v
    }

    func updateUIView(_ uiView: Host, context: Context) {}
}
