// swift-tools-version: 6.0
// 画面を持たない中身（時刻合わせの計算、時刻の書き方、見た目の設定、書体の一覧）。
// UIKit を使わないので、Mac の上でも `swift test` で確かめられる（シミュレーターがいらない）。
import PackageDescription

let package = Package(
    name: "OnSecCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "OnSecCore", targets: ["OnSecCore"])],
    targets: [
        .target(name: "OnSecCore"),
        .testTarget(name: "OnSecCoreTests", dependencies: ["OnSecCore"]),
    ]
)
