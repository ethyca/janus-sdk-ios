// swift-tools-version:5.5
import PackageDescription

let package = Package(
  name: "JanusSDK",
  platforms: [
    .iOS(.v15)
  ],
  products: [
    .library(
      name: "JanusSDK",
      targets: ["JanusSDK"])
  ],
  targets: [
    .binaryTarget(
      name: "JanusSDK",
      url: "https://raw.githubusercontent.com/ethyca/janus-sdk-ios/1.7.0/JanusSDK.xcframework.zip",
      checksum: "4c16f4a21b7aecb56e6373c90d85d2422d58ae328add4849857683d3b3c3c5cb")
  ]
) 