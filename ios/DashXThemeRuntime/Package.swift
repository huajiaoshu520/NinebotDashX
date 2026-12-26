// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DashXThemeRuntime",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "DashXThemeRuntime", targets: ["DashXThemeRuntime"])],
    targets: [.target(name: "DashXThemeRuntime")]
)
