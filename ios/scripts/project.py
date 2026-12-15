from pathlib import Path
import hashlib,json
root=Path(__file__).resolve().parents[1]
def ident(s):return hashlib.sha1(s.encode()).hexdigest()[:24].upper()
def q(s):return json.dumps(s)
items=[]
def obj(name,body):items.append(f'{ident(name)} = {{ {body} }};');return ident(name)
source_ids=[];file_ids=[]
for path in sorted((root/'Nosotros').glob('*')):
 if path.suffix not in ['.swift','.mm','.h','.plist']:continue
 kind={'.swift':'sourcecode.swift','.mm':'sourcecode.cpp.objcpp','.h':'sourcecode.c.h','.plist':'text.plist.xml'}[path.suffix]
 ref=obj(path.name,f'isa = PBXFileReference; lastKnownFileType = {kind}; path = {q(path.name)}; sourceTree = "<group>";');file_ids.append(ref)
 if path.suffix in ['.swift','.mm']:source_ids.append(obj('build-'+path.name,f'isa = PBXBuildFile; fileRef = {ref};'))
products=[];package_refs=[];frameworks=[]
testproduct=obj('testproduct','isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = NativeUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
testfile=obj('testfile','isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = UITests/NativeSmokeTests.swift; sourceTree = "<group>";')
testbuild=obj('testbuild',f'isa = PBXBuildFile; fileRef = {testfile};')
testsources=obj('testsources',f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({testbuild}); runOnlyForDeploymentPostprocessing = 0;')
testframeworks=obj('testframeworks','isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
testresources=obj('testresources','isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
for name,url,version in [('firebase','https://github.com/firebase/firebase-ios-sdk.git','11.6.0'),('webrtc','https://github.com/stasel/WebRTC.git','125.0.0')]:
 ref=obj(name,f'isa = XCRemoteSwiftPackageReference; repositoryURL = {q(url)}; requirement = {{kind = exactVersion; version = {version}; }};');package_refs.append(ref)
 for product in (['FirebaseCore','FirebaseAuth','FirebaseFirestore'] if name=='firebase' else ['WebRTC']):
  p=obj(product,f'isa = XCSwiftPackageProductDependency; package = {ref}; productName = {product};');products.append(p)
  frameworks.append(obj('link-'+product,f'isa = PBXBuildFile; productRef = {p};'))
resources=[]
for name,path in [('GoogleService-Info.plist','GoogleService-Info.plist'),('Licencias','Vendor/licenses'),('Assets','Nosotros/Assets.xcassets')]:
 ref=obj(name,f'isa = PBXFileReference; lastKnownFileType = {"folder" if name=="Licencias" else "folder.assetcatalog" if name=="Assets" else "text.plist.xml"}; path = {q(path)}; sourceTree = "<group>";')
 resources.append(obj('resource-'+name,f'isa = PBXBuildFile; fileRef = {ref};'))
app=obj('app','isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Nosotros.app; sourceTree = BUILT_PRODUCTS_DIR;')
appgroup=obj('appgroup',f'isa = PBXGroup; children = ({",".join(file_ids)}); path = Nosotros; sourceTree = "<group>";')
productgroup=obj('products',f'isa = PBXGroup; children = ({app},{testproduct}); name = Products; sourceTree = "<group>";')
main=obj('main',f'isa = PBXGroup; children = ({appgroup},{testfile},{ident("GoogleService-Info.plist")},{ident("Licencias")},{ident("Assets")},{productgroup}); sourceTree = "<group>";')
sources=obj('sources',f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({",".join(source_ids)}); runOnlyForDeploymentPostprocessing = 0;')
framework=obj('frameworks',f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({",".join(frameworks)}); runOnlyForDeploymentPostprocessing = 0;')
embedwebrtc=obj('embed-webrtc', 'isa = PBXShellScriptBuildPhase; buildActionMask = 2147483647; files = (); inputPaths = (); name = "Embed WebRTC framework"; outputPaths = ("$(TARGET_BUILD_DIR)/$(FRAMEWORKS_FOLDER_PATH)/WebRTC.framework/WebRTC",); runOnlyForDeploymentPostprocessing = 0; shellPath = /bin/sh; shellScript = "set -eu\\nartifact=\\\"$(find \\\"$PROJECT_DIR/build/SourcePackages/artifacts\\\" -path \\\"*/WebRTC.xcframework/ios-arm64/WebRTC.framework\\\" -type d -print -quit)\\\"\\nif [ -z \\\"$artifact\\\" ]; then echo \\\"error: no se encontró WebRTC.xcframework para iOS\\\"; exit 1; fi\\nmkdir -p \\\"$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH\\\"\\nditto \\\"$artifact\\\" \\\"$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH/WebRTC.framework\\\"\\n";')
resource=obj('resources',f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({",".join(resources)}); runOnlyForDeploymentPostprocessing = 0;')
configs=[];projectconfigs=[]
for mode in ['Debug','Release']:
 settings={'PRODUCT_BUNDLE_IDENTIFIER':'com.jancktony.nosotros.ios','PRODUCT_NAME':'$(TARGET_NAME)','INFOPLIST_FILE':'Nosotros/Info.plist','IPHONEOS_DEPLOYMENT_TARGET':'16.0','SWIFT_VERSION':'5.0','SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG' if mode=='Debug' else '','TARGETED_DEVICE_FAMILY':'1,2','CODE_SIGN_STYLE':'Manual','SWIFT_OBJC_BRIDGING_HEADER':'Nosotros/AMRBridge.h','HEADER_SEARCH_PATHS':'$(PROJECT_DIR)/Vendor/include','LIBRARY_SEARCH_PATHS':'$(PROJECT_DIR)/Vendor/lib/$(PLATFORM_NAME)','OTHER_LDFLAGS':'$(inherited) -lopencore-amrnb -lc++','LD_RUNPATH_SEARCH_PATHS':'$(inherited) @executable_path/Frameworks @loader_path/Frameworks','SWIFT_OPTIMIZATION_LEVEL':'-Onone' if mode=='Debug' else '-O','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','ENABLE_BITCODE':'NO','CLANG_CXX_LANGUAGE_STANDARD':'c++17'}
 configs.append(obj('target-'+mode,f'isa = XCBuildConfiguration; name = {mode}; buildSettings = {{'+''.join(f'{k} = {q(v)};' for k,v in settings.items())+'};'))
 projectconfigs.append(obj('project-'+mode,f'isa = XCBuildConfiguration; name = {mode}; buildSettings = {{SDKROOT = iphoneos; CLANG_ENABLE_MODULES = YES; CLANG_ENABLE_OBJC_ARC = YES; IPHONEOS_DEPLOYMENT_TARGET = 16.0; }};'))
targetconfigs=obj('targetconfigs',f'isa = XCConfigurationList; buildConfigurations = ({",".join(configs)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
projconfigs=obj('projectconfigs',f'isa = XCConfigurationList; buildConfigurations = ({",".join(projectconfigs)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
testconfigids=[]
for mode in ['Debug','Release']:
 settings={'PRODUCT_BUNDLE_IDENTIFIER':'com.jancktony.nosotros.ios.uitests','PRODUCT_NAME':'$(TARGET_NAME)','GENERATE_INFOPLIST_FILE':'YES','IPHONEOS_DEPLOYMENT_TARGET':'16.0','SWIFT_VERSION':'5.0','TEST_TARGET_NAME':'Nosotros','TARGETED_DEVICE_FAMILY':'1,2'}
 testconfigids.append(obj('testconfig-'+mode,f'isa = XCBuildConfiguration; name = {mode}; buildSettings = {{'+''.join(f'{k} = {q(v)};' for k,v in settings.items())+'};'))
testconfigs=obj('testconfigs',f'isa = XCConfigurationList; buildConfigurations = ({",".join(testconfigids)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug;')
proxy=obj('proxy',f'isa = PBXContainerItemProxy; containerPortal = {ident("project")}; proxyType = 1; remoteGlobalIDString = 000000000000000000000041; remoteInfo = Nosotros;')
dependency=obj('testdependency',f'isa = PBXTargetDependency; target = 000000000000000000000041; targetProxy = {proxy};')
testtarget=obj('testtarget',f'isa = PBXNativeTarget; buildConfigurationList = {testconfigs}; buildPhases = ({testsources},{testframeworks},{testresources}); buildRules = (); dependencies = ({dependency}); name = NativeUITests; productName = NativeUITests; productReference = {testproduct}; productType = "com.apple.product-type.bundle.ui-testing";')
# Retain the original target identifier used by the shared scheme.
target='000000000000000000000041'
items.append(f'{target} = {{isa = PBXNativeTarget; buildConfigurationList = {targetconfigs}; buildPhases = ({sources},{framework},{embedwebrtc},{resource}); buildRules = (); dependencies = (); name = Nosotros; productName = Nosotros; productReference = {app}; productType = "com.apple.product-type.application"; packageProductDependencies = ({",".join(products)}); }};')
project=obj('project',f'isa = PBXProject; attributes = {{ LastSwiftUpdateCheck = 1600; LastUpgradeCheck = 1600; }}; buildConfigurationList = {projconfigs}; compatibilityVersion = "Xcode 14.0"; developmentRegion = es; hasScannedForEncodings = 0; knownRegions = (es,Base); mainGroup = {main}; productRefGroup = {productgroup}; projectDirPath = ""; projectRoot = ""; targets = ({target},{testtarget}); packageReferences = ({",".join(package_refs)});')
(root/'Nosotros.xcodeproj/project.pbxproj').write_text('// !$*UTF8*$!\n{archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+'\n'.join(items)+f'\n}}; rootObject = {project};}}\n')

(root/'Nosotros.xcodeproj/xcshareddata/xcschemes/NativeSmoke.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
<BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="Nosotros.app" BlueprintName="Nosotros" ReferencedContainer="container:Nosotros.xcodeproj"/></BuildActionEntry>
<BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{testtarget}" BuildableName="NativeUITests.xctest" BlueprintName="NativeUITests" ReferencedContainer="container:Nosotros.xcodeproj"/></BuildActionEntry>
</BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{testtarget}" BuildableName="NativeUITests.xctest" BlueprintName="NativeUITests" ReferencedContainer="container:Nosotros.xcodeproj"/></TestableReference></Testables></TestAction>
</Scheme>''')
