"""Generate the checked-in Xcode project with Python 3, using only the standard library."""
from pathlib import Path
import hashlib
import json
import math
import plistlib
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
objects = {}

def uid(key):
    return hashlib.sha1(key.encode()).hexdigest()[:24].upper()

def add(key, isa, **fields):
    ident = uid(key)
    objects[ident] = {"isa": isa, **fields}
    return ident

def write_plist(path, value):
    dest = ROOT / path
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(plistlib.dumps(value))

write_plist("ios/Info.plist", {
    "CFBundleDevelopmentRegion": "$(DEVELOPMENT_LANGUAGE)",
    "CFBundleExecutable": "$(EXECUTABLE_NAME)", "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
    "CFBundleName": "$(PRODUCT_NAME)", "CFBundleDisplayName": "Auralis",
    "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1",
    "LSRequiresIPhoneOS": True, "UILaunchScreen": {},
    "UIApplicationSceneManifest": {"UIApplicationSupportsMultipleScenes": True},
    "UIBackgroundModes": ["audio"],
    "CFBundleURLTypes": [{"CFBundleURLSchemes": ["auralis"]}],
    "NSPhotoLibraryAddUsageDescription": "Save music sharing cards to your photo library.",
    "NSMotionUsageDescription": "Use compatible headphone motion to orient spatial playback.",
    "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"],
    "UISupportedInterfaceOrientations~ipad": ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]
})
write_plist("Widget/Info.plist", {
    "CFBundleExecutable": "$(EXECUTABLE_NAME)", "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
    "CFBundleName": "$(PRODUCT_NAME)", "CFBundlePackageType": "XPC!",
    "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1",
    "NSExtension": {"NSExtensionPointIdentifier": "com.apple.widgetkit-extension"}
})
write_plist("ios/Auralis.entitlements", {"com.apple.security.application-groups": ["group.com.aerfaaa.voxtrona"],
                                        "com.apple.developer.coremotion.head-pose": True})
write_plist("Widget/Auralis.entitlements", {"com.apple.security.application-groups": ["group.com.aerfaaa.voxtrona"]})

# Original, procedurally drawn waveform icon.
assets = ROOT / "ios/Resources/Assets.xcassets"
icon = assets / "AppIcon.appiconset"
icon.mkdir(parents=True, exist_ok=True)
(assets / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}', encoding="utf-8")
(icon / "Contents.json").write_text(json.dumps({"images": [
    {"filename": "Icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
], "info": {"author": "xcode", "version": 1}}), encoding="utf-8")
def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
rows = bytearray()
for y in range(1024):
    rows.append(0)
    for x in range(1024):
        dx = x - 512
        bar = round(dx / 80)
        height = 90 + 200 * (0.5 + 0.5 * math.cos(bar * 1.15)) if abs(bar) <= 4 else 0
        lit = abs(dx - bar * 80) < 17 and abs(y - 512) < height
        rows.extend((125, 245, 218) if lit else (int(20 + 28*x/1024), int(24 + 22*y/1024), int(66 + 45*x/1024)))
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1024, 1024, 8, 2, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b"")
(icon / "Icon.png").write_bytes(png)
for name, tint in [("Ember", (255, 145, 72)), ("Ocean", (85, 196, 255))]:
    alt = assets / (name + ".appiconset")
    alt.mkdir(exist_ok=True)
    altered = bytearray(rows)
    original = bytes((125, 245, 218))
    replacement = bytes(tint)
    for y in range(1024):
        start = y * 3073 + 1
        line = bytes(altered[start:start+3072])
        altered[start:start+3072] = line.replace(original, replacement)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1024, 1024, 8, 2, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(bytes(altered), 9)) + chunk(b"IEND", b"")
    (alt/"Icon.png").write_bytes(data)
    (alt/"Contents.json").write_text(json.dumps({"images": [
        {"filename": "Icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    ], "info": {"author": "xcode", "version": 1}}), encoding="utf-8")

def file_ref(path, kind):
    return add("file:" + path, "PBXFileReference", lastKnownFileType=kind, path=path, sourceTree="SOURCE_ROOT")

def build_file(key, ref, **extra):
    return add("build:" + key, "PBXBuildFile", fileRef=ref, **extra)

def phase(key, isa, files, **extra):
    return add("phase:" + key, isa, buildActionMask=2147483647, files=files,
               runOnlyForDeploymentPostprocessing=0, **extra)

specs = [
    ("VoxtronaIOS", "application", sorted(str(p.relative_to(ROOT)).replace("\\", "/") for p in (ROOT/"ios/Sources").rglob("*.swift"))),
    ("AuralisWidget", "app-extension", ["Widget/AuralisWidget.swift"]),
    ("VoxtronaIOSTests", "bundle.unit-test", ["Tests/PlayerTests.swift"]),
    ("VoxtronaIOSUITests", "bundle.ui-testing", ["UITests/LaunchTests.swift"])
]
products = {}
for name, kind, _ in specs:
    suffix = ".app" if kind == "application" else ".appex" if kind == "app-extension" else ".xctest"
    products[name] = add("product:"+name, "PBXFileReference", explicitFileType={
        ".app": "wrapper.application", ".appex": "wrapper.app-extension", ".xctest": "wrapper.cfbundle"
    }[suffix], includeInIndex=0, path=name+suffix, sourceTree="BUILT_PRODUCTS_DIR")

project_id = uid("project")
def dependency(owner, target):
    proxy = add("proxy:"+owner+":"+target, "PBXContainerItemProxy", containerPortal=project_id,
                proxyType=1, remoteGlobalIDString=uid("target:"+target), remoteInfo=target)
    return add("dep:"+owner+":"+target, "PBXTargetDependency", target=uid("target:"+target), targetProxy=proxy)

def configs(key, base):
    ids = []
    for mode in ["Debug", "Release"]:
        settings = dict(base)
        settings.update({"SWIFT_OPTIMIZATION_LEVEL": "-Onone" if mode == "Debug" else "-O",
                         "DEBUG_INFORMATION_FORMAT": "dwarf" if mode == "Debug" else "dwarf-with-dsym"})
        if mode == "Debug":
            settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = "DEBUG"
            settings["ENABLE_TESTABILITY"] = "YES"
        ids.append(add("config:"+key+mode, "XCBuildConfiguration", buildSettings=settings, name=mode))
    return add("configs:"+key, "XCConfigurationList", buildConfigurations=ids,
               defaultConfigurationIsVisible=0, defaultConfigurationName="Release")

all_refs = []
for name, kind, paths in specs:
    refs = [file_ref(path, "sourcecode.swift") for path in paths]
    all_refs.extend(refs)
    phases = [phase(name+"sources", "PBXSourcesBuildPhase", [build_file(name+":"+p, r) for p, r in zip(paths, refs)]),
              phase(name+"frameworks", "PBXFrameworksBuildPhase", [])]
    deps = []
    settings = {"PRODUCT_NAME": "$(TARGET_NAME)", "PRODUCT_BUNDLE_IDENTIFIER": "com.aerfaaa.voxtrona-ios",
                "SWIFT_VERSION": "5.0", "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
                "TARGETED_DEVICE_FAMILY": "1,2", "CODE_SIGN_STYLE": "Automatic",
                "GENERATE_INFOPLIST_FILE": "YES", "SDKROOT": "iphoneos"}
    if name == "VoxtronaIOS":
        asset = file_ref("ios/Resources/Assets.xcassets", "folder.assetcatalog")
        all_refs.append(asset)
        phases.append(phase("appresources", "PBXResourcesBuildPhase", [build_file("assets", asset)]))
        phases.append(phase("embedwidget", "PBXCopyFilesBuildPhase", [
            build_file("embedwidget", products["AuralisWidget"], settings={"ATTRIBUTES": ["RemoveHeadersOnCopy"]})
        ], dstPath="", dstSubfolderSpec=13, name="Embed App Extensions"))
        deps.append(dependency(name, "AuralisWidget"))
        settings.update({"GENERATE_INFOPLIST_FILE": "NO", "INFOPLIST_FILE": "ios/Info.plist",
                         "CODE_SIGN_ENTITLEMENTS": "ios/Auralis.entitlements",
                         "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
                         "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES": ["Ember", "Ocean"],
                         "ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS": "YES"})
    elif name == "AuralisWidget":
        settings.update({"PRODUCT_BUNDLE_IDENTIFIER": "com.aerfaaa.voxtrona-ios.widget",
                         "GENERATE_INFOPLIST_FILE": "NO", "INFOPLIST_FILE": "Widget/Info.plist",
                         "CODE_SIGN_ENTITLEMENTS": "Widget/Auralis.entitlements", "SKIP_INSTALL": "YES",
                         "APPLICATION_EXTENSION_API_ONLY": "YES"})
    else:
        settings["PRODUCT_BUNDLE_IDENTIFIER"] += "." + name.lower()
        deps.append(dependency(name, "VoxtronaIOS"))
        if kind == "bundle.unit-test":
            settings.update({"TEST_HOST": "$(BUILT_PRODUCTS_DIR)/VoxtronaIOS.app/VoxtronaIOS", "BUNDLE_LOADER": "$(TEST_HOST)"})
        else: settings["TEST_TARGET_NAME"] = "VoxtronaIOS"
    add("target:"+name, "PBXNativeTarget", buildConfigurationList=configs(name, settings),
        buildPhases=phases, buildRules=[], dependencies=deps, name=name, productName=name,
        productReference=products[name], productType="com.apple.product-type."+kind)

product_group = add("products", "PBXGroup", children=list(products.values()), name="Products", sourceTree="<group>")
main_group = add("main", "PBXGroup", children=all_refs+[product_group], sourceTree="<group>")
add("project", "PBXProject", attributes={"LastUpgradeCheck": "1600", "BuildIndependentTargetsInParallel": "YES"},
    buildConfigurationList=configs("project", {"SDKROOT": "iphoneos", "IPHONEOS_DEPLOYMENT_TARGET": "17.0"}),
    compatibilityVersion="Xcode 14.0", developmentRegion="en", hasScannedForEncodings=0,
    knownRegions=["en", "Base"], mainGroup=main_group, productRefGroup=product_group,
    projectDirPath="", projectRoot="", targets=[uid("target:"+s[0]) for s in specs])

def encode(value, level=0):
    indent = "\t" * level
    if isinstance(value, dict):
        return "{\n" + "".join("\t"*(level+1)+json.dumps(str(k))+" = "+encode(v, level+1)+";\n" for k,v in value.items()) + indent + "}"
    if isinstance(value, list):
        return "(\n" + "".join("\t"*(level+1)+encode(v, level+1)+",\n" for v in value) + indent + ")"
    return str(value) if isinstance(value, int) else json.dumps(value)

project = ROOT / "VoxtronaIOS.xcodeproj"
project.mkdir(exist_ok=True)
(project/"project.pbxproj").write_text("// !$*UTF8*$!\n"+encode({"archiveVersion": 1, "classes": {}, "objectVersion": 56,
    "objects": objects, "rootObject": project_id})+"\n", encoding="utf-8")
scheme_dir = project / "xcshareddata/xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)
def ref(name):
    ext = ".app" if name == "VoxtronaIOS" else ".xctest"
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("target:"+name)}" BuildableName="{name}{ext}" BlueprintName="{name}" ReferencedContainer="container:VoxtronaIOS.xcodeproj"/>'
app = ref("VoxtronaIOS")
tests = "".join(f'<TestableReference skipped="NO">{ref(n)}</TestableReference>' for n in ["VoxtronaIOSTests", "VoxtronaIOSUITests"])
(scheme_dir/"VoxtronaIOS.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app}</BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB"><Testables>{tests}</Testables></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0"><BuildableProductRunnable runnableDebuggingMode="0">{app}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release"><BuildableProductRunnable runnableDebuggingMode="0">{app}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''', encoding="utf-8")
print("Generated VoxtronaIOS.xcodeproj")
