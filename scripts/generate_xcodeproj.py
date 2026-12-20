#!/usr/bin/env python3
"""Generate QuickWalkieTalkie.xcodeproj.

The App Store archive is an iOS watchapp2-container named QuickWalkieTalkie.
The watchOS app target is QuickWalkieTalkie Watch App and is embedded in Watch/.
"""

from __future__ import annotations

import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "QuickWalkieTalkie"
PROJ = ROOT / "QuickWalkieTalkie.xcodeproj"


def xid(name: str) -> str:
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()


def collect_sources() -> list[Path]:
    return sorted(APP.rglob("*.swift"))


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


def main() -> None:
    sources = collect_sources()
    resources = [
        APP / "Assets.xcassets",
        APP / "PrivacyInfo.xcprivacy",
    ]

    file_refs = []
    build_files_src = []
    build_files_res = []
    source_children = []
    resource_children = []

    for path in sources:
        rel = path.relative_to(ROOT).as_posix()
        ref = xid(f"ref:{rel}")
        build = xid(f"build:{rel}")
        file_refs.append(
            f'\t\t{ref} /* {path.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {path.name}; sourceTree = "<group>"; }};'
        )
        build_files_src.append(f"\t\t{build} /* {path.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {path.name} */; }};")
        source_children.append((path, ref))

    for path in resources:
        rel = path.relative_to(ROOT).as_posix()
        ref = xid(f"ref:{rel}")
        build = xid(f"build:{rel}")
        ftype = "folder.assetcatalog" if path.suffix == ".xcassets" else "text.xml"
        file_refs.append(
            f'\t\t{ref} /* {path.name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {path.name}; sourceTree = "<group>"; }};'
        )
        build_files_res.append(f"\t\t{build} /* {path.name} in Resources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {path.name} */; }};")
        resource_children.append((path, ref))

    extras = [
        (APP / "Info.plist", "text.plist.xml"),
        (APP / "QuickWalkieTalkie.entitlements", "text.plist.entitlements"),
    ]
    extra_children = []
    for path, ftype in extras:
        rel = path.relative_to(ROOT).as_posix()
        ref = xid(f"ref:{rel}")
        file_refs.append(
            f'\t\t{ref} /* {path.name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {path.name}; sourceTree = "<group>"; }};'
        )
        extra_children.append((path, ref))

    watch_product_ref = xid("product:watch")
    container_product_ref = xid("product:container")
    file_refs.append(
        f'\t\t{watch_product_ref} /* QuickWalkieTalkie Watch App.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = "QuickWalkieTalkie Watch App.app"; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f"\t\t{container_product_ref} /* QuickWalkieTalkie.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = QuickWalkieTalkie.app; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    embed_build = xid("embed:watch")
    embed_build_line = (
        f"\t\t{embed_build} /* QuickWalkieTalkie Watch App.app in Embed Watch Content */ = "
        f"{{isa = PBXBuildFile; fileRef = {watch_product_ref} /* QuickWalkieTalkie Watch App.app */; "
        f"settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};"
    )

    groups: dict[str, list[str]] = {".": []}
    for path, ref in source_children + resource_children + extra_children:
        folder = path.parent.relative_to(APP).as_posix()
        groups.setdefault(folder, []).append(f"\t\t\t\t{ref} /* {path.name} */,")

    group_objects = []
    subgroup_ids = {}
    for folder in sorted(groups):
        if folder == ".":
            continue
        gid = xid(f"group:{folder}")
        subgroup_ids[folder] = gid
        children = "\n".join(groups[folder])
        group_objects.append(
            f"""\t\t{gid} /* {Path(folder).name} */ = {{
			isa = PBXGroup;
			children = (
{children}
			);
			path = {Path(folder).name};
			sourceTree = "<group>";
		}};"""
        )

    root_children = [f"\t\t\t\t{ref} /* {path.name} */," for path, ref in source_children + resource_children + extra_children if path.parent == APP]
    for folder, gid in subgroup_ids.items():
        if "/" not in folder:
            root_children.append(f"\t\t\t\t{gid} /* {Path(folder).name} */,")

    app_group = xid("group:app")
    products_group = xid("group:products")
    main_group = xid("group:main")
    watch_target = xid("target")
    container_target = xid("target:container")
    project = xid("project")
    sources_phase = xid("sources")
    resources_phase = xid("resources")
    frameworks_phase = xid("frameworks")
    embed_phase = xid("embed:phase")
    target_dep = xid("dep:watch")
    container_proxy = xid("proxy:watch")
    config_list_proj = xid("cfglist:proj")
    config_list_watch = xid("cfglist:tgt")
    config_list_container = xid("cfglist:container")
    debug_proj = xid("cfg:proj:debug")
    release_proj = xid("cfg:proj:release")
    debug_watch = xid("cfg:tgt:debug")
    release_watch = xid("cfg:tgt:release")
    debug_container = xid("cfg:container:debug")
    release_container = xid("cfg:container:release")

    source_build_ids = "\n".join(
        f"\t\t\t\t{xid(f'build:{path.relative_to(ROOT).as_posix()}')} /* {path.name} in Sources */," for path in sources
    )
    resource_build_ids = "\n".join(
        f"\t\t\t\t{xid(f'build:{path.relative_to(ROOT).as_posix()}')} /* {path.name} in Resources */," for path in resources
    )

    pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files_src + build_files_res)}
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
		{frameworks_phase} /* Frameworks */ = {{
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
				{app_group} /* QuickWalkieTalkie */,
				{products_group} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{products_group} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{container_product_ref} /* QuickWalkieTalkie.app */,
				{watch_product_ref} /* QuickWalkieTalkie Watch App.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
		{app_group} /* QuickWalkieTalkie */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(root_children)}
			);
			path = QuickWalkieTalkie;
			sourceTree = "<group>";
		}};
{chr(10).join(group_objects)}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{container_target} /* QuickWalkieTalkie */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_container} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie" */;
			buildPhases = (
				{embed_phase} /* Embed Watch Content */,
			);
			buildRules = (
			);
			dependencies = (
				{target_dep} /* PBXTargetDependency */,
			);
			name = QuickWalkieTalkie;
			productName = QuickWalkieTalkie;
			productReference = {container_product_ref} /* QuickWalkieTalkie.app */;
			productType = "com.apple.product-type.application.watchapp2-container";
		}};
		{watch_target} /* QuickWalkieTalkie Watch App */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_watch} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie Watch App" */;
			buildPhases = (
				{sources_phase} /* Sources */,
				{frameworks_phase} /* Frameworks */,
				{resources_phase} /* Resources */,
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
					{container_target} = {{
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
			productRefGroup = {products_group} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{container_target} /* QuickWalkieTalkie */,
				{watch_target} /* QuickWalkieTalkie Watch App */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{resources_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{resource_build_ids}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{sources_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{source_build_ids}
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
		{debug_container} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 2;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO;
				INFOPLIST_KEY_NSContactsUsageDescription = "Quick Walkie Talkie can optionally look up friends from your contacts so you can invite them by phone number.";
				INFOPLIST_KEY_NSMicrophoneUsageDescription = "Quick Walkie Talkie uses the microphone so you can hold to talk and send a short voice message.";
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie;
				PRODUCT_NAME = QuickWalkieTalkie;
				SDKROOT = iphoneos;
				SKIP_INSTALL = NO;
				TARGETED_DEVICE_FAMILY = 1;
			}};
			name = Debug;
		}};
		{release_container} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 2;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO;
				INFOPLIST_KEY_NSContactsUsageDescription = "Quick Walkie Talkie can optionally look up friends from your contacts so you can invite them by phone number.";
				INFOPLIST_KEY_NSMicrophoneUsageDescription = "Quick Walkie Talkie uses the microphone so you can hold to talk and send a short voice message.";
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie;
				PRODUCT_NAME = QuickWalkieTalkie;
				SDKROOT = iphoneos;
				SKIP_INSTALL = NO;
				TARGETED_DEVICE_FAMILY = 1;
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
				CURRENT_PROJECT_VERSION = 2;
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
				CURRENT_PROJECT_VERSION = 2;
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
		{config_list_container} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{debug_container} /* Debug */,
				{release_container} /* Release */,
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
    old_scheme = scheme_dir / "QuickWalkieTalkie.xcscheme"
    if old_scheme.exists():
        old_scheme.unlink()
    (scheme_dir / "QuickWalkieTalkieAppStore.xcscheme").write_text(
        scheme_xml(container_target, "QuickWalkieTalkie.app", "QuickWalkieTalkie")
    )
    (scheme_dir / "QuickWalkieTalkie Watch App.xcscheme").write_text(
        scheme_xml(watch_target, "QuickWalkieTalkie Watch App.app", "QuickWalkieTalkie Watch App")
    )
    print(f"Wrote {PROJ}")


if __name__ == "__main__":
    main()
