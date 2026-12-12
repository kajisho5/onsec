import SwiftUI

/// onsec（現場時計）の Web 版を、iPhone アプリの中で全画面に開く。
/// 時刻合わせ・表示・見た目の設定はすべて Web 側（https://onsec.kajisho5.workers.dev）にある。
/// アプリ側が足すのは「画面を消さない」「状態バーとホームバーを隠す」「開けないときの案内」「画面の向きの固定」だけ。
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
            Text("はじめて開くときはインターネットにつながっている必要があります。一度開けば、次からは電波がなくても開けます（時刻合わせはつながったときに行います）。")
                .font(.footnote)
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
