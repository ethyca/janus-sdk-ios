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
      url: "https://raw.githubusercontent.com/ethyca/janus-sdk-ios/1.6.1/JanusSDK.xcframework.zip",
      checksum: "641cd424461dcbb9c483a531d952bb4eb2400bde3b29af8ad1ee4528faa8bb33")
  ]
) 