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
      url: "https://raw.githubusercontent.com/ethyca/janus-sdk-ios/1.5.0/JanusSDK.xcframework.zip",
      checksum: "b9ffbb822ab29d8fb87ac0d507fa1c43c859c2db916df23fd09f20f366d80ff1")
  ]
) 