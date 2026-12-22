// swift-tools-version:5.9
import PackageDescription

// Chỉ dùng để chạy `swift test` cho phần đọc dữ liệu. Ứng dụng được tạo từ project.yml.
let package = Package(
    name: "TNUTCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(name: "TNUTCore", path: "Shared"),
        .testTarget(name: "TNUTCoreTests", dependencies: ["TNUTCore"], path: "Tests"),
    ]
)
