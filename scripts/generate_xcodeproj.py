#!/usr/bin/env python3
"""Generate QuickWalkieTalkie.xcodeproj.

The App Store archive is a universal iOS/iPadOS app named QuickWalkieTalkie
that embeds QuickWalkieTalkie Watch App. Shared Swift sources compile into both.
"""

from __future__ import annotations

import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WATCH = ROOT / "QuickWalkieTalkie"
IOS = ROOT / "iOS"
SHARED = ROOT / "Shared"
IOS_ONLY_SHARED = {"FirebasePhoneAuth.swift"}
FIREBASE_PACKAGE_URL = "https://github.com/firebase/firebase-ios-sdk"
FIREBASE_MIN_VERSION = "13.3.0"
PROJ = ROOT / "QuickWalkieTalkie.xcodeproj"


def xid(name: str) -> str:
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()


def collect_swift(folder: Path) -> list[Path]:
    return sorted(folder.rglob("*.swift"))


def scheme_xml(blueprint_id: str, buildable_name: str, blueprint_name: str) -> str:
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1500"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{blueprint_id}"
               BuildableName = "{buildable_name}"
               BlueprintName = "{blueprint_name}"
               ReferencedContainer = "container:QuickWalkieTalkie.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{blueprint_id}"
            BuildableName = "{buildable_name}"
            BlueprintName = "{blueprint_name}"
            ReferencedContainer = "container:QuickWalkieTalkie.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{blueprint_id}"
            BuildableName = "{buildable_name}"
            BlueprintName = "{blueprint_name}"
            ReferencedContainer = "container:QuickWalkieTalkie.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""


def file_type(path: Path) -> str:
    if path.suffix == ".swift":
        return "sourcecode.swift"
    if path.suffix == ".xcassets":
        return "folder.assetcatalog"
    if path.suffix == ".plist":
        return "text.plist.xml"
    if path.suffix == ".entitlements":
        return "text.plist.entitlements"
    if path.suffix == ".xcprivacy":
        return "text.xml"
    return "text"


def main() -> None:
    shared_sources = collect_swift(SHARED)
    # Firebase phone verification only runs on iPhone/iPad; FirebaseAuth is linked to the iOS target only.
    ios_only_shared = [path for path in shared_sources if path.name in IOS_ONLY_SHARED]
    watch_shared_sources = [path for path in shared_sources if path not in ios_only_shared]
    ios_sources = collect_swift(IOS)
    watch_sources = collect_swift(WATCH)
    ios_resources = [IOS / "Assets.xcassets", IOS / "PrivacyInfo.xcprivacy"]
    google_service = IOS / "GoogleService-Info.plist"
    if google_service.exists():
        # Firebase config for phone verification; bundled into the iPhone/iPad app only when present.
        ios_resources.append(google_service)
        extras.append(google_service)
    watch_resources = [WATCH / "Assets.xcassets", WATCH / "PrivacyInfo.xcprivacy"]
    extras = [
        IOS / "Info.plist",
        IOS / "QuickWalkieTalkie.entitlements",
        WATCH / "Info.plist",
        WATCH / "QuickWalkieTalkie.entitlements",
    ]

    all_files = shared_sources + ios_sources + watch_sources + ios_resources + watch_resources + extras
    file_refs: list[str] = []
    refs: dict[Path, str] = {}
    for path in all_files:
        rel = path.relative_to(ROOT).as_posix()
        ref = xid(f"ref:{rel}")
        refs[path] = ref
        file_refs.append(
            f'\t\t{ref} /* {path.name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type(path)}; path = {path.name}; sourceTree = "<group>"; }};'
        )

    watch_product_ref = xid("product:watch")
    ios_product_ref = xid("product:ios")
    file_refs.append(
        f'\t\t{watch_product_ref} /* QuickWalkieTalkie Watch App.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = "QuickWalkieTalkie Watch App.app"; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f"\t\t{ios_product_ref} /* QuickWalkieTalkie.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = QuickWalkieTalkie.app; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )

    build_files: list[str] = []

    def add_build(path: Path, target: str, phase: str) -> str:
        rel = path.relative_to(ROOT).as_posix()
        build = xid(f"build:{target}:{phase}:{rel}")
        build_files.append(
            f"\t\t{build} /* {path.name} in {phase} */ = {{isa = PBXBuildFile; fileRef = {refs[path]} /* {path.name} */; }};"
        )
        return build

    ios_source_builds = [add_build(path, "ios", "Sources") for path in ios_sources + shared_sources]
    watch_source_builds = [add_build(path, "watch", "Sources") for path in watch_sources + watch_shared_sources]
    ios_resource_builds = [add_build(path, "ios", "Resources") for path in ios_resources]
    watch_resource_builds = [add_build(path, "watch", "Resources") for path in watch_resources]

    firebase_pkg = xid("pkg:firebase")
    firebase_products = {name: xid(f"pkgproduct:firebase:{name}") for name in ("FirebaseAuth", "FirebaseCore")}
    firebase_product_builds = {name: xid(f"pkgbuild:firebase:{name}") for name in firebase_products}
    for name, build in firebase_product_builds.items():
        build_files.append(
            f"\t\t{build} /* {name} in Frameworks */ = {{isa = PBXBuildFile; productRef = {firebase_products[name]} /* {name} */; }};"
        )
    firebase_framework_lines = "\n".join(
        f"\t\t\t\t{build} /* {name} in Frameworks */," for name, build in firebase_product_builds.items()
    )
    firebase_dep_lines = "\n".join(f"\t\t\t\t{ref} /* {name} */," for name, ref in firebase_products.items())
    q = chr(34)
    product_blocks = "\n".join(
        "\n".join([
            f"\t\t{ref} /* {name} */ = {{",
            f"\t\t\tisa = XCSwiftPackageProductDependency;",
            f"\t\t\tpackage = {firebase_pkg} /* XCRemoteSwiftPackageReference {q}firebase-ios-sdk{q} */;",
            f"\t\t\tproductName = {name};",
            f"\t\t}};",
        ])
        for name, ref in firebase_products.items()
    )
    firebase_sections = "\n".join([
        "",
        "/* Begin XCRemoteSwiftPackageReference section */",
        f"\t\t{firebase_pkg} /* XCRemoteSwiftPackageReference {q}firebase-ios-sdk{q} */ = {{",
        f"\t\t\tisa = XCRemoteSwiftPackageReference;",
        f"\t\t\trepositoryURL = {q}{FIREBASE_PACKAGE_URL}{q};",
        f"\t\t\trequirement = {{",
        f"\t\t\t\tkind = upToNextMajorVersion;",
        f"\t\t\t\tminimumVersion = {FIREBASE_MIN_VERSION};",
        f"\t\t\t}};",
        f"\t\t}};",
        "/* End XCRemoteSwiftPackageReference section */",
        "",
        "/* Begin XCSwiftPackageProductDependency section */",
        product_blocks,
        "/* End XCSwiftPackageProductDependency section */",
        "",
    ])

    embed_build = xid("embed:watch")
    embed_build_line = (
        f"\t\t{embed_build} /* QuickWalkieTalkie Watch App.app in Embed Watch Content */ = "
        f"{{isa = PBXBuildFile; fileRef = {watch_product_ref} /* QuickWalkieTalkie Watch App.app */; "
        f"settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};"
    )

    def group_for(folder: Path, label: str) -> tuple[str, str]:
        children_paths = [path for path in all_files if folder in path.parents or path.parent == folder]
        # Build nested groups by relative parent
        groups: dict[str, list[str]] = {".": []}
        for path in children_paths:
            rel_parent = path.parent.relative_to(folder).as_posix()
            groups.setdefault(rel_parent, []).append(f"\t\t\t\t{refs[path]} /* {path.name} */,")
        objects = []
        subgroup_ids = {}
        for rel, lines in groups.items():
            if rel == ".":
                continue
            gid = xid(f"group:{label}:{rel}")
            subgroup_ids[rel] = gid
            objects.append(
                f"""\t\t{gid} /* {Path(rel).name} */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(lines)}
			);
			path = {Path(rel).name};
			sourceTree = "<group>";
		}};"""
            )
        root_id = xid(f"group:{label}")
        root_children = list(groups.get(".", []))
        for rel, gid in subgroup_ids.items():
            if "/" not in rel:
                root_children.append(f"\t\t\t\t{gid} /* {Path(rel).name} */,")
        root = f"""\t\t{root_id} /* {label} */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(root_children)}
			);
			path = {folder.name};
			sourceTree = "<group>";
		}};"""
        return root_id, "\n".join([root, *objects])

    shared_group, shared_objects = group_for(SHARED, "Shared")
    ios_group, ios_objects = group_for(IOS, "iOS")
    watch_group, watch_objects = group_for(WATCH, "QuickWalkieTalkie")

    products_group = xid("group:products")
    main_group = xid("group:main")
    watch_target = xid("target:watch")
    ios_target = xid("target:ios")
    project = xid("project")
    ios_sources_phase = xid("sources:ios")
    watch_sources_phase = xid("sources:watch")
    ios_resources_phase = xid("resources:ios")
    watch_resources_phase = xid("resources:watch")
    ios_frameworks_phase = xid("frameworks:ios")
    watch_frameworks_phase = xid("frameworks:watch")
    embed_phase = xid("embed:phase")
    target_dep = xid("dep:watch")
    container_proxy = xid("proxy:watch")
    config_list_proj = xid("cfglist:proj")
    config_list_watch = xid("cfglist:watch")
    config_list_ios = xid("cfglist:ios")
    debug_proj = xid("cfg:proj:debug")
    release_proj = xid("cfg:proj:release")
    debug_watch = xid("cfg:watch:debug")
    release_watch = xid("cfg:watch:release")
    debug_ios = xid("cfg:ios:debug")
    release_ios = xid("cfg:ios:release")

    def build_id_lines(ids: list[str], names: list[Path], phase: str) -> str:
        return "\n".join(f"\t\t\t\t{build} /* {path.name} in {phase} */," for build, path in zip(ids, names))

    pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
{embed_build_line}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		{container_proxy} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {project} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {watch_target};
			remoteInfo = "QuickWalkieTalkie Watch App";
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
		{embed_phase} /* Embed Watch Content */ = {{
			isa = PBXCopyFilesBuildPhase;
			buildActionMask = 2147483647;
			dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";
			dstSubfolderSpec = 16;
			files = (
				{embed_build} /* QuickWalkieTalkie Watch App.app in Embed Watch Content */,
			);
			name = "Embed Watch Content";
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{ios_frameworks_phase} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
{firebase_framework_lines}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{watch_frameworks_phase} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{main_group} = {{
			isa = PBXGroup;
			children = (
				{ios_group} /* iOS */,
				{watch_group} /* QuickWalkieTalkie */,
				{shared_group} /* Shared */,
				{products_group} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{products_group} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{ios_product_ref} /* QuickWalkieTalkie.app */,
				{watch_product_ref} /* QuickWalkieTalkie Watch App.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
{ios_objects}
{watch_objects}
{shared_objects}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{ios_target} /* QuickWalkieTalkie */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_ios} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie" */;
			buildPhases = (
				{ios_sources_phase} /* Sources */,
				{ios_frameworks_phase} /* Frameworks */,
				{ios_resources_phase} /* Resources */,
				{embed_phase} /* Embed Watch Content */,
			);
			buildRules = (
			);
			dependencies = (
				{target_dep} /* PBXTargetDependency */,
			);
			name = QuickWalkieTalkie;
			packageProductDependencies = (
{firebase_dep_lines}
			);
			productName = QuickWalkieTalkie;
			productReference = {ios_product_ref} /* QuickWalkieTalkie.app */;
			productType = "com.apple.product-type.application";
		}};
		{watch_target} /* QuickWalkieTalkie Watch App */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_watch} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie Watch App" */;
			buildPhases = (
				{watch_sources_phase} /* Sources */,
				{watch_frameworks_phase} /* Frameworks */,
				{watch_resources_phase} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = "QuickWalkieTalkie Watch App";
			productName = "QuickWalkieTalkie Watch App";
			productReference = {watch_product_ref} /* QuickWalkieTalkie Watch App.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{project} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1500;
				LastUpgradeCheck = 1500;
				TargetAttributes = {{
					{ios_target} = {{
						CreatedOnToolsVersion = 15.0;
					}};
					{watch_target} = {{
						CreatedOnToolsVersion = 15.0;
					}};
				}};
			}};
			buildConfigurationList = {config_list_proj} /* Build configuration list for PBXProject "QuickWalkieTalkie" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {main_group};
			packageReferences = (
				{firebase_pkg} /* XCRemoteSwiftPackageReference "firebase-ios-sdk" */,
			);
			productRefGroup = {products_group} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{ios_target} /* QuickWalkieTalkie */,
				{watch_target} /* QuickWalkieTalkie Watch App */,
			);
		}};
/* End PBXProject section */
{firebase_sections}
/* Begin PBXResourcesBuildPhase section */
		{ios_resources_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{build_id_lines(ios_resource_builds, ios_resources, "Resources")}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{watch_resources_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{build_id_lines(watch_resource_builds, watch_resources, "Resources")}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{ios_sources_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{build_id_lines(ios_source_builds, ios_sources + shared_sources, "Sources")}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{watch_sources_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{build_id_lines(watch_source_builds, watch_sources + watch_shared_sources, "Sources")}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		{target_dep} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {watch_target} /* QuickWalkieTalkie Watch App */;
			targetProxy = {container_proxy} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		{debug_proj} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_TESTABILITY = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 5.0;
				WATCHOS_DEPLOYMENT_TARGET = 10.0;
			}};
			name = Debug;
		}};
		{release_proj} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 5.0;
				WATCHOS_DEPLOYMENT_TARGET = 10.0;
			}};
			name = Release;
		}};
		{debug_ios} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_ENTITLEMENTS = iOS/QuickWalkieTalkie.entitlements;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 4;
				APS_ENVIRONMENT = development;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = iOS/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO;
				INFOPLIST_KEY_NSContactsUsageDescription = "Quick Walkie Talkie uses Contacts so you can pick someone to invite and send them a Messages invitation to download the app.";
				INFOPLIST_KEY_NSMicrophoneUsageDescription = "Quick Walkie Talkie uses the microphone so you can hold to talk and send a short voice message.";
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie;
				PRODUCT_NAME = QuickWalkieTalkie;
				SDKROOT = iphoneos;
				SKIP_INSTALL = NO;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Debug;
		}};
		{release_ios} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_ENTITLEMENTS = iOS/QuickWalkieTalkie.entitlements;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 4;
				APS_ENVIRONMENT = production;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = iOS/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO;
				INFOPLIST_KEY_NSContactsUsageDescription = "Quick Walkie Talkie uses Contacts so you can pick someone to invite and send them a Messages invitation to download the app.";
				INFOPLIST_KEY_NSMicrophoneUsageDescription = "Quick Walkie Talkie uses the microphone so you can hold to talk and send a short voice message.";
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie;
				PRODUCT_NAME = QuickWalkieTalkie;
				SDKROOT = iphoneos;
				SKIP_INSTALL = NO;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release;
		}};
		{debug_watch} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_ENTITLEMENTS = QuickWalkieTalkie/QuickWalkieTalkie.entitlements;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 4;
				APS_ENVIRONMENT = development;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = QuickWalkieTalkie/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie.watchkitapp;
				PRODUCT_NAME = "QuickWalkieTalkie Watch App";
				SDKROOT = watchos;
				SKIP_INSTALL = YES;
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = 4;
				WATCHOS_DEPLOYMENT_TARGET = 10.0;
			}};
			name = Debug;
		}};
		{release_watch} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_ENTITLEMENTS = QuickWalkieTalkie/QuickWalkieTalkie.entitlements;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 4;
				APS_ENVIRONMENT = production;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = QuickWalkieTalkie/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie.watchkitapp;
				PRODUCT_NAME = "QuickWalkieTalkie Watch App";
				SDKROOT = watchos;
				SKIP_INSTALL = YES;
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = 4;
				WATCHOS_DEPLOYMENT_TARGET = 10.0;
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{config_list_proj} /* Build configuration list for PBXProject "QuickWalkieTalkie" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{debug_proj} /* Debug */,
				{release_proj} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{config_list_ios} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{debug_ios} /* Debug */,
				{release_ios} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{config_list_watch} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie Watch App" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{debug_watch} /* Debug */,
				{release_watch} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {project} /* Project object */;
}}
"""

    PROJ.mkdir(parents=True, exist_ok=True)
    (PROJ / "project.pbxproj").write_text(pbx)
    workspace = PROJ / "project.xcworkspace"
    workspace.mkdir(parents=True, exist_ok=True)
    (workspace / "contents.xcworkspacedata").write_text(
        """<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
"""
    )
    scheme_dir = PROJ / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    (scheme_dir / "QuickWalkieTalkie.xcscheme").write_text(
        scheme_xml(ios_target, "QuickWalkieTalkie.app", "QuickWalkieTalkie")
    )
    (scheme_dir / "QuickWalkieTalkieAppStore.xcscheme").write_text(
        scheme_xml(ios_target, "QuickWalkieTalkie.app", "QuickWalkieTalkie")
    )
    (scheme_dir / "QuickWalkieTalkie Watch App.xcscheme").write_text(
        scheme_xml(watch_target, "QuickWalkieTalkie Watch App.app", "QuickWalkieTalkie Watch App")
    )
    print(f"Wrote {PROJ}")


if __name__ == "__main__":
    main()
