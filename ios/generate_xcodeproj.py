#!/usr/bin/env python3
"""Generates a clean, reproducible Xcode project (Takal.xcodeproj) for iOS 18.0+ / Swift 6."""

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PROJ_DIR = ROOT / "Takal.xcodeproj"
SCHEMES_DIR = PROJ_DIR / "xcshareddata" / "xcschemes"


def make_id(seed: str) -> str:
    return hashlib.md5(seed.encode("utf-8")).hexdigest()[:24].upper()


def collect_swift_files(folder: Path) -> list[str]:
    files = []
    for path in sorted(folder.rglob("*.swift")):
        files.append(path.relative_to(ROOT).as_posix())
    return files


def build_pbxproj() -> str:
    app_sources = collect_swift_files(ROOT / "Takal")
    ext_sources = collect_swift_files(ROOT / "TakalShareExtension")
    unit_sources = collect_swift_files(ROOT / "TakalTests")
    ui_sources = collect_swift_files(ROOT / "TakalUITests")

    assets_path = "Takal/Resources/Assets.xcassets"
    app_plist = "Takal/Info.plist"
    app_entitlements = "Takal/Takal.entitlements"
    ext_plist = "TakalShareExtension/Info.plist"
    ext_entitlements = "TakalShareExtension/TakalShareExtension.entitlements"

    # Stable IDs
    project_id = make_id("project")
    main_group_id = make_id("main_group")
    products_group_id = make_id("products_group")
    proj_cfg_list_id = make_id("proj_cfg_list")
    proj_debug_id = make_id("proj_debug")
    proj_release_id = make_id("proj_release")

    # Targets
    app_target_id = make_id("target_Takal")
    ext_target_id = make_id("target_TakalShareExtension")
    unit_target_id = make_id("target_TakalTests")
    ui_target_id = make_id("target_TakalUITests")

    # Products
    app_product_id = make_id("product_Takal.app")
    ext_product_id = make_id("product_TakalShareExtension.appex")
    unit_product_id = make_id("product_TakalTests.xctest")
    ui_product_id = make_id("product_TakalUITests.xctest")

    # Target config lists
    app_cfg_list = make_id("cfg_list_app")
    app_debug = make_id("cfg_debug_app")
    app_release = make_id("cfg_release_app")

    ext_cfg_list = make_id("cfg_list_ext")
    ext_debug = make_id("cfg_debug_ext")
    ext_release = make_id("cfg_release_ext")

    unit_cfg_list = make_id("cfg_list_unit")
    unit_debug = make_id("cfg_debug_unit")
    unit_release = make_id("cfg_release_unit")

    ui_cfg_list = make_id("cfg_list_ui")
    ui_debug = make_id("cfg_debug_ui")
    ui_release = make_id("cfg_release_ui")

    # Phases
    app_sources_phase = make_id("phase_sources_app")
    app_frameworks_phase = make_id("phase_frameworks_app")
    app_resources_phase = make_id("phase_resources_app")
    app_embed_ext_phase = make_id("phase_embed_ext_app")

    ext_sources_phase = make_id("phase_sources_ext")
    ext_frameworks_phase = make_id("phase_frameworks_ext")
    ext_resources_phase = make_id("phase_resources_ext")

    unit_sources_phase = make_id("phase_sources_unit")
    unit_frameworks_phase = make_id("phase_frameworks_unit")
    unit_resources_phase = make_id("phase_resources_unit")

    ui_sources_phase = make_id("phase_sources_ui")
    ui_frameworks_phase = make_id("phase_frameworks_ui")
    ui_resources_phase = make_id("phase_resources_ui")

    # Dependencies & Proxies
    dep_app_on_ext = make_id("dep_app_on_ext")
    proxy_ext_for_app = make_id("proxy_ext_for_app")

    dep_unit_on_app = make_id("dep_unit_on_app")
    proxy_app_for_unit = make_id("proxy_app_for_unit")

    dep_ui_on_app = make_id("dep_ui_on_app")
    proxy_app_for_ui = make_id("proxy_app_for_ui")

    # File references & Build files
    file_refs: list[str] = []
    build_files: list[str] = []

    def add_file_ref(rel_path: str, file_type: str) -> str:
        fid = make_id(f"fileref_{rel_path}")
        name = os.path.basename(rel_path)
        file_refs.append(
            f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type}; name = "{name}"; path = "{rel_path}"; sourceTree = "<group>"; }};'
        )
        return fid

    def add_build_file(fid: str, rel_path: str, tag: str, extra: str = "") -> str:
        bid = make_id(f"buildfile_{tag}_{rel_path}")
        name = os.path.basename(rel_path)
        settings = f" settings = {{ {extra} }};" if extra else ""
        build_files.append(
            f"\t\t{bid} /* {name} in {tag} */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */;{settings} }};"
        )
        return bid

    # Product file refs
    file_refs.append(
        f'\t\t{app_product_id} /* Takal.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Takal.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f'\t\t{ext_product_id} /* TakalShareExtension.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = TakalShareExtension.appex; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f'\t\t{unit_product_id} /* TakalTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = TakalTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    file_refs.append(
        f'\t\t{ui_product_id} /* TakalUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = TakalUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )

    # Register files
    app_src_refs = []
    app_src_builds = []
    for rel in app_sources:
        fid = add_file_ref(rel, "sourcecode.swift")
        app_src_refs.append((fid, os.path.basename(rel)))
        app_src_builds.append((add_build_file(fid, rel, "Sources"), os.path.basename(rel)))

    assets_fid = add_file_ref(assets_path, "folder.assetcatalog")
    assets_bid = add_build_file(assets_fid, assets_path, "Resources")
    app_plist_fid = add_file_ref(app_plist, "text.plist.xml")
    app_ent_fid = add_file_ref(app_entitlements, "text.plist.entitlements")

    ext_src_refs = []
    ext_src_builds = []
    for rel in ext_sources:
        fid = add_file_ref(rel, "sourcecode.swift")
        ext_src_refs.append((fid, os.path.basename(rel)))
        ext_src_builds.append((add_build_file(fid, rel, "Sources"), os.path.basename(rel)))

    ext_plist_fid = add_file_ref(ext_plist, "text.plist.xml")
    ext_ent_fid = add_file_ref(ext_entitlements, "text.plist.entitlements")

    # Embed extension build file
    embed_ext_bid = make_id("buildfile_embed_ext")
    build_files.append(
        f"\t\t{embed_ext_bid} /* TakalShareExtension.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {ext_product_id} /* TakalShareExtension.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};"
    )

    unit_src_refs = []
    unit_src_builds = []
    for rel in unit_sources:
        fid = add_file_ref(rel, "sourcecode.swift")
        unit_src_refs.append((fid, os.path.basename(rel)))
        unit_src_builds.append((add_build_file(fid, rel, "Sources"), os.path.basename(rel)))

    ui_src_refs = []
    ui_src_builds = []
    for rel in ui_sources:
        fid = add_file_ref(rel, "sourcecode.swift")
        ui_src_refs.append((fid, os.path.basename(rel)))
        ui_src_builds.append((add_build_file(fid, rel, "Sources"), os.path.basename(rel)))

    app_group_id = make_id("group_Takal")
    ext_group_id = make_id("group_TakalShareExtension")
    unit_group_id = make_id("group_TakalTests")
    ui_group_id = make_id("group_TakalUITests")

    def fmt_list(items: list[tuple[str, str]]) -> str:
        return "\n".join(f"\t\t\t\t{i} /* {n} */," for i, n in items)

    app_group_children = app_src_refs + [
        (assets_fid, "Assets.xcassets"),
        (app_plist_fid, "Info.plist"),
        (app_ent_fid, "Takal.entitlements"),
    ]
    ext_group_children = ext_src_refs + [
        (ext_plist_fid, "Info.plist"),
        (ext_ent_fid, "TakalShareExtension.entitlements"),
    ]

    pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		{proxy_ext_for_app} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {project_id} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {ext_target_id};
			remoteInfo = TakalShareExtension;
		}};
		{proxy_app_for_unit} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {project_id} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {app_target_id};
			remoteInfo = Takal;
		}};
		{proxy_app_for_ui} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {project_id} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {app_target_id};
			remoteInfo = Takal;
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
		{app_embed_ext_phase} /* Embed Foundation Extensions */ = {{
			isa = PBXCopyFilesBuildPhase;
			buildActionMask = 2147483647;
			dstPath = "";
			dstSubfolderSpec = 13;
			files = (
				{embed_ext_bid} /* TakalShareExtension.appex in Embed Foundation Extensions */,
			);
			name = "Embed Foundation Extensions";
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{app_frameworks_phase} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ext_frameworks_phase} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{unit_frameworks_phase} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ui_frameworks_phase} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{main_group_id} = {{
			isa = PBXGroup;
			children = (
				{app_group_id} /* Takal */,
				{ext_group_id} /* TakalShareExtension */,
				{unit_group_id} /* TakalTests */,
				{ui_group_id} /* TakalUITests */,
				{products_group_id} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{products_group_id} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{app_product_id} /* Takal.app */,
				{ext_product_id} /* TakalShareExtension.appex */,
				{unit_product_id} /* TakalTests.xctest */,
				{ui_product_id} /* TakalUITests.xctest */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
		{app_group_id} /* Takal */ = {{
			isa = PBXGroup;
			children = (
{fmt_list(app_group_children)}
			);
			name = Takal;
			sourceTree = "<group>";
		}};
		{ext_group_id} /* TakalShareExtension */ = {{
			isa = PBXGroup;
			children = (
{fmt_list(ext_group_children)}
			);
			name = TakalShareExtension;
			sourceTree = "<group>";
		}};
		{unit_group_id} /* TakalTests */ = {{
			isa = PBXGroup;
			children = (
{fmt_list(unit_src_refs)}
			);
			name = TakalTests;
			sourceTree = "<group>";
		}};
		{ui_group_id} /* TakalUITests */ = {{
			isa = PBXGroup;
			children = (
{fmt_list(ui_src_refs)}
			);
			name = TakalUITests;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{app_target_id} /* Takal */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {app_cfg_list} /* Build configuration list for PBXNativeTarget "Takal" */;
			buildPhases = (
				{app_sources_phase} /* Sources */,
				{app_frameworks_phase} /* Frameworks */,
				{app_resources_phase} /* Resources */,
				{app_embed_ext_phase} /* Embed Foundation Extensions */,
			);
			buildRules = (
			);
			dependencies = (
				{dep_app_on_ext} /* PBXTargetDependency */,
			);
			name = Takal;
			productName = Takal;
			productReference = {app_product_id} /* Takal.app */;
			productType = "com.apple.product-type.application";
		}};
		{ext_target_id} /* TakalShareExtension */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {ext_cfg_list} /* Build configuration list for PBXNativeTarget "TakalShareExtension" */;
			buildPhases = (
				{ext_sources_phase} /* Sources */,
				{ext_frameworks_phase} /* Frameworks */,
				{ext_resources_phase} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = TakalShareExtension;
			productName = TakalShareExtension;
			productReference = {ext_product_id} /* TakalShareExtension.appex */;
			productType = "com.apple.product-type.app-extension";
		}};
		{unit_target_id} /* TakalTests */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {unit_cfg_list} /* Build configuration list for PBXNativeTarget "TakalTests" */;
			buildPhases = (
				{unit_sources_phase} /* Sources */,
				{unit_frameworks_phase} /* Frameworks */,
				{unit_resources_phase} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{dep_unit_on_app} /* PBXTargetDependency */,
			);
			name = TakalTests;
			productName = TakalTests;
			productReference = {unit_product_id} /* TakalTests.xctest */;
			productType = "com.apple.product-type.bundle.unit-test";
		}};
		{ui_target_id} /* TakalUITests */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {ui_cfg_list} /* Build configuration list for PBXNativeTarget "TakalUITests" */;
			buildPhases = (
				{ui_sources_phase} /* Sources */,
				{ui_frameworks_phase} /* Frameworks */,
				{ui_resources_phase} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{dep_ui_on_app} /* PBXTargetDependency */,
			);
			name = TakalUITests;
			productName = TakalUITests;
			productReference = {ui_product_id} /* TakalUITests.xctest */;
			productType = "com.apple.product-type.bundle.ui-testing";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{project_id} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1600;
				LastUpgradeCheck = 1600;
				TargetAttributes = {{
					{unit_target_id} = {{
						TestTargetID = {app_target_id};
					}};
					{ui_target_id} = {{
						TestTargetID = {app_target_id};
					}};
				}};
			}};
			buildConfigurationList = {proj_cfg_list_id} /* Build configuration list for PBXProject "Takal" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {main_group_id};
			productRefGroup = {products_group_id} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{app_target_id} /* Takal */,
				{ext_target_id} /* TakalShareExtension */,
				{unit_target_id} /* TakalTests */,
				{ui_target_id} /* TakalUITests */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{app_resources_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{assets_bid} /* Assets.xcassets in Resources */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ext_resources_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{unit_resources_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ui_resources_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{app_sources_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_list(app_src_builds)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ext_sources_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_list(ext_src_builds)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{unit_sources_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_list(unit_src_builds)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ui_sources_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_list(ui_src_builds)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		{dep_app_on_ext} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {ext_target_id} /* TakalShareExtension */;
			targetProxy = {proxy_ext_for_app} /* PBXContainerItemProxy */;
		}};
		{dep_unit_on_app} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {app_target_id} /* Takal */;
			targetProxy = {proxy_app_for_unit} /* PBXContainerItemProxy */;
		}};
		{dep_ui_on_app} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {app_target_id} /* Takal */;
			targetProxy = {proxy_app_for_ui} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		{proj_debug_id} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				ENABLE_TESTABILITY = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				IPHONEOS_DEPLOYMENT_TARGET = 18.0;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Debug;
		}};
		{proj_release_id} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 18.0;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release;
		}};
		{app_debug} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_ACCENT_COLOR_NAME = AccentColor;
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_ENTITLEMENTS = Takal/Takal.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Takal/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 6.0;
			}};
			name = Debug;
		}};
		{app_release} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_ACCENT_COLOR_NAME = AccentColor;
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_ENTITLEMENTS = Takal/Takal.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Takal/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 6.0;
			}};
			name = Release;
		}};
		{ext_debug} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				APPLICATION_EXTENSION_API_ONLY = YES;
				CODE_SIGN_ENTITLEMENTS = TakalShareExtension/TakalShareExtension.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = TakalShareExtension/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
					"@executable_path/../../Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app.ShareExtension;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
				SWIFT_VERSION = 6.0;
			}};
			name = Debug;
		}};
		{ext_release} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				APPLICATION_EXTENSION_API_ONLY = YES;
				CODE_SIGN_ENTITLEMENTS = TakalShareExtension/TakalShareExtension.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = TakalShareExtension/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
					"@executable_path/../../Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app.ShareExtension;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
				SWIFT_VERSION = 6.0;
			}};
			name = Release;
		}};
		{unit_debug} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app.Tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Takal.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Takal";
			}};
			name = Debug;
		}};
		{unit_release} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app.Tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Takal.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Takal";
			}};
			name = Release;
		}};
		{ui_debug} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app.UITests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TEST_TARGET_NAME = Takal;
			}};
			name = Debug;
		}};
		{ui_release} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.takal.app.UITests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 6.0;
				TEST_TARGET_NAME = Takal;
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{proj_cfg_list_id} /* Build configuration list for PBXProject "Takal" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{proj_debug_id} /* Debug */,
				{proj_release_id} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{app_cfg_list} /* Build configuration list for PBXNativeTarget "Takal" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{app_debug} /* Debug */,
				{app_release} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{ext_cfg_list} /* Build configuration list for PBXNativeTarget "TakalShareExtension" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ext_debug} /* Debug */,
				{ext_release} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{unit_cfg_list} /* Build configuration list for PBXNativeTarget "TakalTests" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{unit_debug} /* Debug */,
				{unit_release} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{ui_cfg_list} /* Build configuration list for PBXNativeTarget "TakalUITests" */ = {{
			isa = XCBuildConfiguration;
			isa = XCConfigurationList;
			buildConfigurations = (
				{ui_debug} /* Debug */,
				{ui_release} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {project_id} /* Project object */;
}}
"""
    return pbx, app_target_id, ext_target_id, unit_target_id, ui_target_id


def build_scheme(app_id: str, ext_id: str, unit_id: str, ui_id: str) -> str:
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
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
               BlueprintIdentifier = "{app_id}"
               BuildableName = "Takal.app"
               BlueprintName = "Takal"
               ReferencedContainer = "container:Takal.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ext_id}"
               BuildableName = "TakalShareExtension.appex"
               BlueprintName = "TakalShareExtension"
               ReferencedContainer = "container:Takal.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{unit_id}"
               BuildableName = "TakalTests.xctest"
               BlueprintName = "TakalTests"
               ReferencedContainer = "container:Takal.xcodeproj">
            </BuildableReference>
         </TestableReference>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ui_id}"
               BuildableName = "TakalUITests.xctest"
               BlueprintName = "TakalUITests"
               ReferencedContainer = "container:Takal.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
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
            BlueprintIdentifier = "{app_id}"
            BuildableName = "Takal.app"
            BlueprintName = "Takal"
            ReferencedContainer = "container:Takal.xcodeproj">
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
            BlueprintIdentifier = "{app_id}"
            BuildableName = "Takal.app"
            BlueprintName = "Takal"
            ReferencedContainer = "container:Takal.xcodeproj">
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
    PROJ_DIR.mkdir(parents=True, exist_ok=True)
    SCHEMES_DIR.mkdir(parents=True, exist_ok=True)
    pbx, app_id, ext_id, unit_id, ui_id = build_pbxproj()
    # Fix duplicate isa line if present
    pbx = pbx.replace("\t\t\tisa = XCBuildConfiguration;\n\t\t\tisa = XCConfigurationList;", "\t\t\tisa = XCConfigurationList;")
    (PROJ_DIR / "project.pbxproj").write_text(pbx, encoding="utf-8")
    (SCHEMES_DIR / "Takal.xcscheme").write_text(build_scheme(app_id, ext_id, unit_id, ui_id), encoding="utf-8")
    print(f"Generated {PROJ_DIR}")


if __name__ == "__main__":
    main()
