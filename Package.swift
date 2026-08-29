// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CalendarBar",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "CalendarBar", targets: ["CalendarBar"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/sparkle-project/Sparkle.git",
            exact: "2.9.6"
        )
    ],
    targets: [
        .executableTarget(
            name: "CalendarBar",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/CalendarBar",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .unsafeFlags(["-Osize", "-gnone"], .when(configuration: .release))
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-rpath",
                    "-Xlinker", "@executable_path/../Frameworks",
                    "-Xlinker", "-rpath",
                    "-Xlinker", "@loader_path/../../../"
                ]),
                .unsafeFlags(["-Xlinker", "-dead_strip"], .when(configuration: .release))
            ]
        ),
        .testTarget(
            name: "CalendarBarTests",
            dependencies: ["CalendarBar"],
            path: "Tests/CalendarBarTests"
        )
    ]
)
