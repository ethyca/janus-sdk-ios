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
      url: "https://raw.githubusercontent.com/ethyca/janus-sdk-ios/1.6.0/JanusSDK.xcframework.zip",
      checksum: "0854f206e84bfcc0afe1e5a7ddc708f226d2794b650b9e3ed9044a8fa3b76d94")
  ]
) 