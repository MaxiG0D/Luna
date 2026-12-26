// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "LunaKit",
  platforms: [
    .iOS(.v26),
    .macOS(.v26),
    .watchOS(.v26),
  ],
  products: [
    .library(name: "LunaCore", targets: ["LunaCore"]),
    .library(name: "LunaStorage", targets: ["LunaStorage"]),
  ],
  dependencies: [
    .package(url: "https://github.com/pointfreeco/sqlite-data", from: "1.13.0"),
  ],
  targets: [
    .target(
      name: "LunaCore",
      dependencies: []
    ),
    .target(
      name: "LunaStorage",
      dependencies: [
        "LunaCore",
        .product(name: "SQLiteData", package: "sqlite-data"),
      ]
    ),
    .testTarget(
      name: "LunaCoreTests",
      dependencies: [
        "LunaCore",
        "LunaStorage",
      ]
    ),
  ]
)
