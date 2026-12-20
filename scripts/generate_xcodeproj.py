#!/usr/bin/env python3
"""Generate QuickWalkieTalkie.xcodeproj for the standalone watchOS app."""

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
    extra_refs = []
    extra_children = []
    for path, ftype in extras:
        rel = path.relative_to(ROOT).as_posix()
        ref = xid(f"ref:{rel}")
        file_refs.append(
            f'\t\t{ref} /* {path.name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {path.name}; sourceTree = "<group>"; }};'
        )
        extra_refs.append(ref)
        extra_children.append((path, ref))

    product_ref = xid("product")
    file_refs.append(
        f'\t\t{product_ref} /* Quick Walkie Talkie.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = "Quick Walkie Talkie.app"; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )

    # Groups by folder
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
    target = xid("target")
    project = xid("project")
    sources_phase = xid("sources")
    resources_phase = xid("resources")
    frameworks_phase = xid("frameworks")
    config_list_proj = xid("cfglist:proj")
    config_list_tgt = xid("cfglist:tgt")
    debug_proj = xid("cfg:proj:debug")
    release_proj = xid("cfg:proj:release")
    debug_tgt = xid("cfg:tgt:debug")
    release_tgt = xid("cfg:tgt:release")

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
/* End PBXBuildFile section */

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
				{product_ref} /* Quick Walkie Talkie.app */,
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
		{target} /* QuickWalkieTalkie */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_tgt} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie" */;
			buildPhases = (
				{sources_phase} /* Sources */,
				{frameworks_phase} /* Frameworks */,
				{resources_phase} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = QuickWalkieTalkie;
			productName = "Quick Walkie Talkie";
			productReference = {product_ref} /* Quick Walkie Talkie.app */;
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
					{target} = {{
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
				{target} /* QuickWalkieTalkie */,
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
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				SDKROOT = watchos;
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
				SDKROOT = watchos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 5.0;
				WATCHOS_DEPLOYMENT_TARGET = 10.0;
			}};
			name = Release;
		}};
		{debug_tgt} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_ENTITLEMENTS = QuickWalkieTalkie/QuickWalkieTalkie.entitlements;
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = QuickWalkieTalkie/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie;
				PRODUCT_NAME = "Quick Walkie Talkie";
				SDKROOT = watchos;
				SKIP_INSTALL = NO;
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = 4;
				WATCHOS_DEPLOYMENT_TARGET = 10.0;
			}};
			name = Debug;
		}};
		{release_tgt} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_ENTITLEMENTS = QuickWalkieTalkie/QuickWalkieTalkie.entitlements;
				APP_STORE_CONNECT_APPLE_ID = 6849696694;
				CODE_SIGN_IDENTITY = "Apple Development";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				DEVELOPMENT_TEAM = SG4YJW2K5Z;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = QuickWalkieTalkie/Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Quick Walkie Talkie";
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.rushilchopra.quickwalkietalkie;
				PRODUCT_NAME = "Quick Walkie Talkie";
				SDKROOT = watchos;
				SKIP_INSTALL = NO;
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
		{config_list_tgt} /* Build configuration list for PBXNativeTarget "QuickWalkieTalkie" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{debug_tgt} /* Debug */,
				{release_tgt} /* Release */,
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
        f"""<?xml version="1.0" encoding="UTF-8"?>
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
               BlueprintIdentifier = "{target}"
               BuildableName = "Quick Walkie Talkie.app"
               BlueprintName = "QuickWalkieTalkie"
               ReferencedContainer = "container:QuickWalkieTalkie.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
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
            BlueprintIdentifier = "{target}"
            BuildableName = "Quick Walkie Talkie.app"
            BlueprintName = "QuickWalkieTalkie"
            ReferencedContainer = "container:QuickWalkieTalkie.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
</Scheme>
"""
    )
    print(f"Wrote {PROJ}")


if __name__ == "__main__":
    main()
