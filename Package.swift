// swift-tools-version:5.9
import PackageDescription

let package: Package
if Context.environment["MUSICHART_IOS_BUILD"] == "1" {
    package = Package(
        name: "Musichart",
        platforms: [.iOS("26.1")],
        products: [.library(name: "Musichart", targets: ["Musichart"])],
        dependencies: [
            .package(url: "https://github.com/alexeichhorn/YouTubeKit", exact: "0.4.12"),
            .package(url: "https://github.com/Phisto/swift-lame.git", exact: "3.100.0"),
        ],
        targets: [
            .target(
                name: "Musichart",
                dependencies: [
                    .product(name: "YouTubeKit", package: "YouTubeKit"),
                    .product(name: "lame", package: "swift-lame"),
                ],
                path: "Musichart",
                exclude: ["Assets.xcassets"],
                resources: [.process("Resources")]
            ),
        ]
    )
} else {
    package = Package(
        name: "MusichartCore",
        platforms: [.macOS(.v13), .iOS(.v16)],
        targets: [
            .target(name: "MusichartCore", path: "Musichart/Core"),
            .testTarget(name: "MusichartCoreTests", dependencies: ["MusichartCore"], path: "Tests"),
        ]
    )
}
