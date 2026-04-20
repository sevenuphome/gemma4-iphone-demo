// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "LlamaCpp",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "LlamaCpp", targets: ["llama"])
    ],
    targets: [
        .binaryTarget(
            name: "llama",
            url: "https://github.com/ggml-org/llama.cpp/releases/download/b8777/llama-b8777-xcframework.zip",
            checksum: "a983728bb037535226f7d17a12ac0efcf75547a7084d0e23933caf0ec3bcfe5c"
        )
    ]
)
