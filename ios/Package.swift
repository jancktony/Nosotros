// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "NativeContracts", products: [.library(name:"NativeContracts",targets:["NativeContracts"])], targets: [.target(name:"NativeContracts",path:"Nosotros",exclude:["NosotrosApp.swift","NativeStore.swift","NativeLocation.swift","NativeVoice.swift","NativeViews.swift","NativeMap.swift","NativeSettings.swift","NativeDock.swift","AMRBridge.h","AMRBridge.mm","Info.plist","Assets.xcassets"],sources:["Contracts.swift"]),.testTarget(name:"ContractsTests",dependencies:["NativeContracts"],path:"Tests/ContractsTests")])
