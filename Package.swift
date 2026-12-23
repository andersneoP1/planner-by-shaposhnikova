// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PlannerCore",
    platforms: [.macOS(.v14), .iOS("26.0")],
    products: [.library(name: "PlannerCore", targets: ["PlannerCore"])],
    targets: [.target(name: "PlannerCore"), .testTarget(name: "PlannerCoreTests", dependencies: ["PlannerCore"])]
)
