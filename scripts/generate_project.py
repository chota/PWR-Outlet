#!/usr/bin/env python3
"""Generate PWROutlet.xcodeproj from the checked-in sources. Do not hand-edit the project."""

from __future__ import annotations

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "PWROutlet.xcodeproj"
PBX = PROJECT / "project.pbxproj"
SCHEME = PROJECT / "xcshareddata" / "xcschemes" / "PWROutlet.xcscheme"

PACKAGE_PRODUCT = "OutletCore"
APP_SOURCES = sorted(
    str(path.relative_to(ROOT))
    for path in (ROOT / "App/PWROutlet").glob("*.swift")
)
APP_RESOURCES: list[str] = []
TEST_SOURCES = sorted(
    str(path.relative_to(ROOT))
    for path in (ROOT / "Tests/PWROutletAppTests").glob("*.swift")
)
TEST_RESOURCES = sorted(
    str(path.relative_to(ROOT))
    for path in (ROOT / "Tests/PWROutletAppTests/Fixtures").glob("*.html")
)
UI_TEST_SOURCES = sorted(
    str(path.relative_to(ROOT))
    for path in (ROOT / "Tests/PWROutletUITests").glob("*.swift")
)


def uid(name: str) -> str:
    return hashlib.sha1(name.encode("utf-8")).hexdigest()[:24].upper()


def main() -> None:
    for path in APP_SOURCES + APP_RESOURCES + TEST_SOURCES + TEST_RESOURCES + UI_TEST_SOURCES + ["App/PWROutlet/Info.plist", "Package.swift", "scripts/write_build_stamp.sh"]:
        if not (ROOT / path).is_file():
            raise SystemExit(f"missing {path}")
    if not UI_TEST_SOURCES:
        raise SystemExit("missing Tests/PWROutletUITests/*.swift")

    file_refs: dict[str, tuple[str, str]] = {}
    build_files: dict[str, str] = {}

    def add_file(path: str, kind: str) -> None:
        file_refs[path] = (uid("ref:" + path), kind)
        build_files[path] = uid("build:" + path)

    for path in APP_SOURCES:
        add_file(path, "sourcecode.swift")
    add_file("App/PWROutlet/Info.plist", "text.plist.xml")
    for path in APP_RESOURCES:
        add_file(path, "text.json")
    for path in TEST_SOURCES:
        add_file(path, "sourcecode.swift")
    for path in TEST_RESOURCES:
        add_file(path, "text.html")
    for path in UI_TEST_SOURCES:
        add_file(path, "sourcecode.swift")

    target_id = uid("target:PWROutlet")
    project_id = uid("project:PWROutlet")
    sources_phase = uid("phase:sources")
    resources_phase = uid("phase:resources")
    frameworks_phase = uid("phase:frameworks")
    stamp_phase = uid("phase:build-stamp")
    stamp_copy_phase = uid("phase:build-stamp-copy")
    config_list_proj = uid("cfglist:project")
    config_list_tgt = uid("cfglist:target")
    debug_proj = uid("cfg:project:debug")
    release_proj = uid("cfg:project:release")
    debug_tgt = uid("cfg:target:debug")
    release_tgt = uid("cfg:target:release")
    product_ref = uid("product:PWROutlet.app")
    main_group = uid("group:main")
    products_group = uid("group:products")
    app_group = uid("group:app")
    package_ref = uid("package:local")
    package_product = uid("package:product:OutletCore")
    package_build = uid("package:build:OutletCore")
    test_target_id = uid("target:PWROutletAppTests")
    test_sources_phase = uid("phase:test-sources")
    test_resources_phase = uid("phase:test-resources")
    test_frameworks_phase = uid("phase:test-frameworks")
    test_config_list = uid("cfglist:tests")
    test_debug = uid("cfg:tests:debug")
    test_release = uid("cfg:tests:release")
    test_product_ref = uid("product:PWROutletAppTests.xctest")
    test_package_build = uid("package:build:tests:OutletCore")
    test_dependency = uid("dependency:tests:app")
    test_container = uid("container:tests:app")
    ui_target_id = uid("target:PWROutletUITests")
    ui_sources_phase = uid("phase:ui-test-sources")
    ui_frameworks_phase = uid("phase:ui-test-frameworks")
    ui_config_list = uid("cfglist:ui-tests")
    ui_debug = uid("cfg:ui-tests:debug")
    ui_release = uid("cfg:ui-tests:release")
    ui_product_ref = uid("product:PWROutletUITests.xctest")
    ui_dependency = uid("dependency:ui-tests:app")
    ui_container = uid("container:ui-tests:app")

    lines: list[str] = []
    lines.append("// !$*UTF8*$!")
    lines.append("{")
    lines.append("	archiveVersion = 1;")
    lines.append("	classes = {")
    lines.append("	};")
    lines.append("	objectVersion = 56;")
    lines.append("	objects = {")
    lines.append("")
    lines.append("/* Begin PBXBuildFile section */")
    for path in APP_SOURCES:
        ref_id, _ = file_refs[path]
        lines.append(
            f"		{build_files[path]} /* {Path(path).name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {Path(path).name} */; }};"
        )
    for path in APP_RESOURCES:
        ref_id, _ = file_refs[path]
        lines.append(
            f"		{build_files[path]} /* {Path(path).name} in Resources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {Path(path).name} */; }};"
        )
    lines.append(
        f"		{package_build} /* {PACKAGE_PRODUCT} in Frameworks */ = {{isa = PBXBuildFile; productRef = {package_product} /* {PACKAGE_PRODUCT} */; }};"
    )
    for path in TEST_SOURCES:
        ref_id, _ = file_refs[path]
        lines.append(
            f"		{build_files[path]} /* {Path(path).name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {Path(path).name} */; }};"
        )
    for path in TEST_RESOURCES:
        ref_id, _ = file_refs[path]
        lines.append(
            f"		{build_files[path]} /* {Path(path).name} in Resources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {Path(path).name} */; }};"
        )
    lines.append(
        f"		{test_package_build} /* {PACKAGE_PRODUCT} in Frameworks */ = {{isa = PBXBuildFile; productRef = {package_product} /* {PACKAGE_PRODUCT} */; }};"
    )
    for path in UI_TEST_SOURCES:
        ref_id, _ = file_refs[path]
        lines.append(
            f"		{build_files[path]} /* {Path(path).name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {Path(path).name} */; }};"
        )
    lines.append("/* End PBXBuildFile section */")
    lines.append("")
    lines.append("/* Begin PBXFileReference section */")
    lines.append(
        f"		{product_ref} /* PWROutlet.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = PWROutlet.app; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    lines.append(
        f"		{test_product_ref} /* PWROutletAppTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = PWROutletAppTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    lines.append(
        f"		{ui_product_ref} /* PWROutletUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = PWROutletUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    for path, (ref_id, kind) in file_refs.items():
        lines.append(
            f"		{ref_id} /* {Path(path).name} */ = {{isa = PBXFileReference; lastKnownFileType = {kind}; name = \"{Path(path).name}\"; path = \"{path}\"; sourceTree = SOURCE_ROOT; }};"
        )
    lines.append("/* End PBXFileReference section */")
    lines.append("")
    lines.append("/* Begin PBXFrameworksBuildPhase section */")
    lines.append(f"		{frameworks_phase} /* Frameworks */ = {{")
    lines.append("			isa = PBXFrameworksBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    lines.append(f"				{package_build} /* {PACKAGE_PRODUCT} in Frameworks */,")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append(f"		{test_frameworks_phase} /* Frameworks */ = {{")
    lines.append("			isa = PBXFrameworksBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    lines.append(f"				{test_package_build} /* {PACKAGE_PRODUCT} in Frameworks */,")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append(f"		{ui_frameworks_phase} /* Frameworks */ = {{")
    lines.append("			isa = PBXFrameworksBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append("/* End PBXFrameworksBuildPhase section */")
    lines.append("")
    lines.append("/* Begin PBXGroup section */")
    lines.append(f"		{main_group} = {{")
    lines.append("			isa = PBXGroup;")
    lines.append("			children = (")
    lines.append(f"				{app_group} /* App */,")
    lines.append(f"				{products_group} /* Products */,")
    lines.append("			);")
    lines.append("			sourceTree = \"<group>\";")
    lines.append("		};")
    lines.append(f"		{products_group} /* Products */ = {{")
    lines.append("			isa = PBXGroup;")
    lines.append("			children = (")
    lines.append(f"				{product_ref} /* PWROutlet.app */,")
    lines.append(f"				{test_product_ref} /* PWROutletAppTests.xctest */,")
    lines.append(f"				{ui_product_ref} /* PWROutletUITests.xctest */,")
    lines.append("			);")
    lines.append("			name = Products;")
    lines.append("			sourceTree = \"<group>\";")
    lines.append("		};")
    lines.append(f"		{app_group} /* App */ = {{")
    lines.append("			isa = PBXGroup;")
    lines.append("			children = (")
    for path, (ref_id, _) in file_refs.items():
        lines.append(f"				{ref_id} /* {Path(path).name} */,")
    lines.append("			);")
    lines.append("			name = App;")
    lines.append("			sourceTree = \"<group>\";")
    lines.append("		};")
    lines.append("/* End PBXGroup section */")
    lines.append("")
    lines.append("/* Begin PBXNativeTarget section */")
    lines.append(f"		{target_id} /* PWROutlet */ = {{")
    lines.append("			isa = PBXNativeTarget;")
    lines.append(f"			buildConfigurationList = {config_list_tgt} /* Build configuration list for PBXNativeTarget \"PWROutlet\" */;")
    lines.append("			buildPhases = (")
    lines.append(f"				{stamp_phase} /* Write build stamp */,")
    lines.append(f"				{sources_phase} /* Sources */,")
    lines.append(f"				{frameworks_phase} /* Frameworks */,")
    lines.append(f"				{resources_phase} /* Resources */,")
    lines.append(f"				{stamp_copy_phase} /* Copy build stamp */,")
    lines.append("			);")
    lines.append("			buildRules = (")
    lines.append("			);")
    lines.append("			dependencies = (")
    lines.append("			);")
    lines.append("			name = PWROutlet;")
    lines.append("			packageProductDependencies = (")
    lines.append(f"				{package_product} /* {PACKAGE_PRODUCT} */,")
    lines.append("			);")
    lines.append("			productName = PWROutlet;")
    lines.append(f"			productReference = {product_ref} /* PWROutlet.app */;")
    lines.append("			productType = \"com.apple.product-type.application\";")
    lines.append("		};")
    lines.append(f"		{test_target_id} /* PWROutletAppTests */ = {{")
    lines.append("			isa = PBXNativeTarget;")
    lines.append(f"			buildConfigurationList = {test_config_list} /* Build configuration list for PBXNativeTarget \"PWROutletAppTests\" */;")
    lines.append("			buildPhases = (")
    lines.append(f"				{test_sources_phase} /* Sources */,")
    lines.append(f"				{test_frameworks_phase} /* Frameworks */,")
    lines.append(f"				{test_resources_phase} /* Resources */,")
    lines.append("			);")
    lines.append("			buildRules = (")
    lines.append("			);")
    lines.append("			dependencies = (")
    lines.append(f"				{test_dependency} /* PBXTargetDependency */,")
    lines.append("			);")
    lines.append("			name = PWROutletAppTests;")
    lines.append("			packageProductDependencies = (")
    lines.append(f"				{package_product} /* {PACKAGE_PRODUCT} */,")
    lines.append("			);")
    lines.append("			productName = PWROutletAppTests;")
    lines.append(f"			productReference = {test_product_ref} /* PWROutletAppTests.xctest */;")
    lines.append("			productType = \"com.apple.product-type.bundle.unit-test\";")
    lines.append("		};")
    lines.append(f"		{ui_target_id} /* PWROutletUITests */ = {{")
    lines.append("			isa = PBXNativeTarget;")
    lines.append(f"			buildConfigurationList = {ui_config_list} /* Build configuration list for PBXNativeTarget \"PWROutletUITests\" */;")
    lines.append("			buildPhases = (")
    lines.append(f"				{ui_sources_phase} /* Sources */,")
    lines.append(f"				{ui_frameworks_phase} /* Frameworks */,")
    lines.append("			);")
    lines.append("			buildRules = (")
    lines.append("			);")
    lines.append("			dependencies = (")
    lines.append(f"				{ui_dependency} /* PBXTargetDependency */,")
    lines.append("			);")
    lines.append("			name = PWROutletUITests;")
    lines.append("			productName = PWROutletUITests;")
    lines.append(f"			productReference = {ui_product_ref} /* PWROutletUITests.xctest */;")
    lines.append("			productType = \"com.apple.product-type.bundle.ui-testing\";")
    lines.append("		};")
    lines.append("/* End PBXNativeTarget section */")
    lines.append("")
    lines.append("/* Begin PBXContainerItemProxy section */")
    lines.append(f"		{test_container} /* PBXContainerItemProxy */ = {{")
    lines.append("			isa = PBXContainerItemProxy;")
    lines.append(f"			containerPortal = {project_id} /* Project object */;")
    lines.append("			proxyType = 1;")
    lines.append(f"			remoteGlobalIDString = {target_id};")
    lines.append("			remoteInfo = PWROutlet;")
    lines.append("		};")
    lines.append(f"		{ui_container} /* PBXContainerItemProxy */ = {{")
    lines.append("			isa = PBXContainerItemProxy;")
    lines.append(f"			containerPortal = {project_id} /* Project object */;")
    lines.append("			proxyType = 1;")
    lines.append(f"			remoteGlobalIDString = {target_id};")
    lines.append("			remoteInfo = PWROutlet;")
    lines.append("		};")
    lines.append("/* End PBXContainerItemProxy section */")
    lines.append("")
    lines.append("/* Begin PBXTargetDependency section */")
    lines.append(f"		{test_dependency} /* PBXTargetDependency */ = {{")
    lines.append("			isa = PBXTargetDependency;")
    lines.append(f"			target = {target_id} /* PWROutlet */;")
    lines.append(f"			targetProxy = {test_container} /* PBXContainerItemProxy */;")
    lines.append("		};")
    lines.append(f"		{ui_dependency} /* PBXTargetDependency */ = {{")
    lines.append("			isa = PBXTargetDependency;")
    lines.append(f"			target = {target_id} /* PWROutlet */;")
    lines.append(f"			targetProxy = {ui_container} /* PBXContainerItemProxy */;")
    lines.append("		};")
    lines.append("/* End PBXTargetDependency section */")
    lines.append("")
    lines.append("/* Begin PBXProject section */")
    lines.append(f"		{project_id} /* Project object */ = {{")
    lines.append("			isa = PBXProject;")
    lines.append("			attributes = {")
    lines.append("				BuildIndependentTargetsInParallel = 1;")
    lines.append("				LastSwiftUpdateCheck = 1500;")
    lines.append("				LastUpgradeCheck = 1500;")
    lines.append("			};")
    lines.append(f"			buildConfigurationList = {config_list_proj} /* Build configuration list for PBXProject \"PWROutlet\" */;")
    lines.append("			compatibilityVersion = \"Xcode 14.0\";")
    lines.append("			developmentRegion = en;")
    lines.append("			hasScannedForEncodings = 0;")
    lines.append("			knownRegions = (")
    lines.append("				en,")
    lines.append("				Base,")
    lines.append("			);")
    lines.append(f"			mainGroup = {main_group};")
    lines.append("			packageReferences = (")
    lines.append(f"				{package_ref} /* XCLocalSwiftPackageReference \".\" */,")
    lines.append("			);")
    lines.append(f"			productRefGroup = {products_group} /* Products */;")
    lines.append("			projectDirPath = \"\";")
    lines.append("			projectRoot = \"\";")
    lines.append("			targets = (")
    lines.append(f"				{target_id} /* PWROutlet */,")
    lines.append(f"				{test_target_id} /* PWROutletAppTests */,")
    lines.append(f"				{ui_target_id} /* PWROutletUITests */,")
    lines.append("			);")
    lines.append("		};")
    lines.append("/* End PBXProject section */")
    lines.append("")
    lines.append("/* Begin PBXResourcesBuildPhase section */")
    lines.append(f"		{resources_phase} /* Resources */ = {{")
    lines.append("			isa = PBXResourcesBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    for path in APP_RESOURCES:
        lines.append(f"				{build_files[path]} /* {Path(path).name} in Resources */,")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append(f"		{test_resources_phase} /* Resources */ = {{")
    lines.append("			isa = PBXResourcesBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    for path in TEST_RESOURCES:
        lines.append(f"				{build_files[path]} /* {Path(path).name} in Resources */,")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append("/* End PBXResourcesBuildPhase section */")
    lines.append("")
    lines.append("/* Begin PBXSourcesBuildPhase section */")
    lines.append(f"		{sources_phase} /* Sources */ = {{")
    lines.append("			isa = PBXSourcesBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    for path in APP_SOURCES:
        lines.append(f"				{build_files[path]} /* {Path(path).name} in Sources */,")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append(f"		{test_sources_phase} /* Sources */ = {{")
    lines.append("			isa = PBXSourcesBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    for path in TEST_SOURCES:
        lines.append(f"				{build_files[path]} /* {Path(path).name} in Sources */,")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append(f"		{ui_sources_phase} /* Sources */ = {{")
    lines.append("			isa = PBXSourcesBuildPhase;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    for path in UI_TEST_SOURCES:
        lines.append(f"				{build_files[path]} /* {Path(path).name} in Sources */,")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("		};")
    lines.append("/* End PBXSourcesBuildPhase section */")
    lines.append("")
    lines.append("/* Begin PBXShellScriptBuildPhase section */")
    stamp_script = (
        "\\\"${SRCROOT}/scripts/write_build_stamp.sh\\\""
    )
    lines.append(f"		{stamp_phase} /* Write build stamp */ = {{")
    lines.append("			isa = PBXShellScriptBuildPhase;")
    lines.append("			alwaysOutOfDate = 1;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    lines.append("			);")
    lines.append("			inputFileListPaths = (")
    lines.append("			);")
    lines.append("			inputPaths = (")
    lines.append("				\"$(SRCROOT)/scripts/write_build_stamp.sh\",")
    lines.append("				\"$(SRCROOT)/.git\",")
    lines.append("			);")
    lines.append("			name = \"Write build stamp\";")
    lines.append("			outputFileListPaths = (")
    lines.append("			);")
    lines.append("			outputPaths = (")
    lines.append("				\"$(DERIVED_FILE_DIR)/OutletCommit.txt\",")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("			shellPath = /bin/sh;")
    lines.append(f"			shellScript = \"{stamp_script}\\n\";")
    lines.append("			showEnvVarsInLog = 0;")
    lines.append("		};")
    lines.append(f"		{stamp_copy_phase} /* Copy build stamp */ = {{")
    lines.append("			isa = PBXShellScriptBuildPhase;")
    lines.append("			alwaysOutOfDate = 1;")
    lines.append("			buildActionMask = 2147483647;")
    lines.append("			files = (")
    lines.append("			);")
    lines.append("			inputFileListPaths = (")
    lines.append("			);")
    lines.append("			inputPaths = (")
    lines.append("				\"$(DERIVED_FILE_DIR)/OutletCommit.txt\",")
    lines.append("				\"$(SRCROOT)/scripts/write_build_stamp.sh\",")
    lines.append("			);")
    lines.append("			name = \"Copy build stamp\";")
    lines.append("			outputFileListPaths = (")
    lines.append("			);")
    lines.append("			outputPaths = (")
    lines.append("				\"$(TARGET_BUILD_DIR)/$(INFOPLIST_PATH)\",")
    lines.append("				\"$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/OutletCommit.txt\",")
    lines.append("			);")
    lines.append("			runOnlyForDeploymentPostprocessing = 0;")
    lines.append("			shellPath = /bin/sh;")
    lines.append(f"			shellScript = \"{stamp_script}\\n\";")
    lines.append("			showEnvVarsInLog = 0;")
    lines.append("		};")
    lines.append("/* End PBXShellScriptBuildPhase section */")
    lines.append("")
    lines.append("/* Begin XCBuildConfiguration section */")

    def project_cfg(cfg_id: str, name: str) -> None:
        lines.append(f"		{cfg_id} /* {name} */ = {{")
        lines.append("			isa = XCBuildConfiguration;")
        lines.append("			buildSettings = {")
        lines.append("				ALWAYS_SEARCH_USER_PATHS = NO;")
        lines.append("				CLANG_ENABLE_MODULES = YES;")
        lines.append("				COPY_PHASE_STRIP = NO;")
        lines.append("				IPHONEOS_DEPLOYMENT_TARGET = 17.0;")
        lines.append("				ONLY_ACTIVE_ARCH = YES;" if name == "Debug" else "				ONLY_ACTIVE_ARCH = NO;")
        lines.append("				SDKROOT = iphoneos;")
        lines.append("				SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";")
        lines.append("				SWIFT_VERSION = 5.0;")
        lines.append("			};")
        lines.append(f"			name = {name};")
        lines.append("		};")

    def target_cfg(cfg_id: str, name: str) -> None:
        lines.append(f"		{cfg_id} /* {name} */ = {{")
        lines.append("			isa = XCBuildConfiguration;")
        lines.append("			buildSettings = {")
        lines.append("				CODE_SIGN_STYLE = Automatic;")
        lines.append("				CURRENT_PROJECT_VERSION = 1;")
        lines.append("				GENERATE_INFOPLIST_FILE = NO;")
        lines.append("				INFOPLIST_FILE = App/PWROutlet/Info.plist;")
        lines.append("				IPHONEOS_DEPLOYMENT_TARGET = 17.0;")
        lines.append("				LD_RUNPATH_SEARCH_PATHS = \"$(inherited) @executable_path/Frameworks\";")
        lines.append("				MARKETING_VERSION = 0.1.0;")
        lines.append("				PRODUCT_BUNDLE_IDENTIFIER = app.pizzapal.pwroutlet;")
        lines.append("				PRODUCT_NAME = PWROutlet;")
        lines.append("				SWIFT_VERSION = 5.0;")
        lines.append("				TARGETED_DEVICE_FAMILY = 1;")
        lines.append("				ENABLE_TESTABILITY = YES;")
        lines.append("				ONLY_ACTIVE_ARCH = YES;" if name == "Debug" else "				ONLY_ACTIVE_ARCH = NO;")
        lines.append("				SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";")
        lines.append("				SUPPORTS_MACCATALYST = NO;")
        lines.append("			};")
        lines.append(f"			name = {name};")
        lines.append("		};")

    def ui_cfg(cfg_id: str, name: str) -> None:
        lines.append(f"		{cfg_id} /* {name} */ = {{")
        lines.append("			isa = XCBuildConfiguration;")
        lines.append("			buildSettings = {")
        lines.append("				CODE_SIGN_STYLE = Automatic;")
        lines.append("				GENERATE_INFOPLIST_FILE = YES;")
        lines.append("				IPHONEOS_DEPLOYMENT_TARGET = 17.0;")
        lines.append("				PRODUCT_BUNDLE_IDENTIFIER = app.pizzapal.pwroutlet.uitests;")
        lines.append("				PRODUCT_NAME = PWROutletUITests;")
        lines.append("				SWIFT_VERSION = 5.0;")
        lines.append("				TARGETED_DEVICE_FAMILY = 1;")
        lines.append("				TEST_TARGET_NAME = PWROutlet;")
        lines.append("				ONLY_ACTIVE_ARCH = YES;" if name == "Debug" else "				ONLY_ACTIVE_ARCH = NO;")
        lines.append("				SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";")
        lines.append("				SUPPORTS_MACCATALYST = NO;")
        lines.append("			};")
        lines.append(f"			name = {name};")
        lines.append("		};")

    def test_cfg(cfg_id: str, name: str) -> None:
        lines.append(f"		{cfg_id} /* {name} */ = {{")
        lines.append("			isa = XCBuildConfiguration;")
        lines.append("			buildSettings = {")
        lines.append("				CODE_SIGN_STYLE = Automatic;")
        lines.append("				GENERATE_INFOPLIST_FILE = YES;")
        lines.append("				IPHONEOS_DEPLOYMENT_TARGET = 17.0;")
        lines.append("				PRODUCT_BUNDLE_IDENTIFIER = app.pizzapal.pwroutlet.tests;")
        lines.append("				PRODUCT_NAME = PWROutletAppTests;")
        lines.append("				SWIFT_VERSION = 5.0;")
        lines.append("				TARGETED_DEVICE_FAMILY = 1;")
        lines.append("				TEST_HOST = \"$(BUILT_PRODUCTS_DIR)/PWROutlet.app/PWROutlet\";")
        lines.append("				BUNDLE_LOADER = \"$(TEST_HOST)\";")
        lines.append("				ONLY_ACTIVE_ARCH = YES;" if name == "Debug" else "				ONLY_ACTIVE_ARCH = NO;")
        lines.append("				SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";")
        lines.append("				SUPPORTS_MACCATALYST = NO;")
        lines.append("			};")
        lines.append(f"			name = {name};")
        lines.append("		};")

    project_cfg(debug_proj, "Debug")
    project_cfg(release_proj, "Release")
    target_cfg(debug_tgt, "Debug")
    target_cfg(release_tgt, "Release")
    test_cfg(test_debug, "Debug")
    test_cfg(test_release, "Release")
    ui_cfg(ui_debug, "Debug")
    ui_cfg(ui_release, "Release")
    lines.append("/* End XCBuildConfiguration section */")
    lines.append("")
    lines.append("/* Begin XCConfigurationList section */")
    lines.append(f"		{config_list_proj} /* Build configuration list for PBXProject \"PWROutlet\" */ = {{")
    lines.append("			isa = XCConfigurationList;")
    lines.append("			buildConfigurations = (")
    lines.append(f"				{debug_proj} /* Debug */,")
    lines.append(f"				{release_proj} /* Release */,")
    lines.append("			);")
    lines.append("			defaultConfigurationIsVisible = 0;")
    lines.append("			defaultConfigurationName = Release;")
    lines.append("		};")
    lines.append(f"		{config_list_tgt} /* Build configuration list for PBXNativeTarget \"PWROutlet\" */ = {{")
    lines.append("			isa = XCConfigurationList;")
    lines.append("			buildConfigurations = (")
    lines.append(f"				{debug_tgt} /* Debug */,")
    lines.append(f"				{release_tgt} /* Release */,")
    lines.append("			);")
    lines.append("			defaultConfigurationIsVisible = 0;")
    lines.append("			defaultConfigurationName = Release;")
    lines.append("		};")
    lines.append(f"		{test_config_list} /* Build configuration list for PBXNativeTarget \"PWROutletAppTests\" */ = {{")
    lines.append("			isa = XCConfigurationList;")
    lines.append("			buildConfigurations = (")
    lines.append(f"				{test_debug} /* Debug */,")
    lines.append(f"				{test_release} /* Release */,")
    lines.append("			);")
    lines.append("			defaultConfigurationIsVisible = 0;")
    lines.append("			defaultConfigurationName = Release;")
    lines.append("		};")
    lines.append(f"		{ui_config_list} /* Build configuration list for PBXNativeTarget \"PWROutletUITests\" */ = {{")
    lines.append("			isa = XCConfigurationList;")
    lines.append("			buildConfigurations = (")
    lines.append(f"				{ui_debug} /* Debug */,")
    lines.append(f"				{ui_release} /* Release */,")
    lines.append("			);")
    lines.append("			defaultConfigurationIsVisible = 0;")
    lines.append("			defaultConfigurationName = Release;")
    lines.append("		};")
    lines.append("/* End XCConfigurationList section */")
    lines.append("")
    lines.append("/* Begin XCLocalSwiftPackageReference section */")
    lines.append(f"		{package_ref} /* XCLocalSwiftPackageReference \".\" */ = {{")
    lines.append("			isa = XCLocalSwiftPackageReference;")
    lines.append("			relativePath = .;")
    lines.append("		};")
    lines.append("/* End XCLocalSwiftPackageReference section */")
    lines.append("")
    lines.append("/* Begin XCSwiftPackageProductDependency section */")
    lines.append(f"		{package_product} /* {PACKAGE_PRODUCT} */ = {{")
    lines.append("			isa = XCSwiftPackageProductDependency;")
    lines.append(f"			package = {package_ref} /* XCLocalSwiftPackageReference \".\" */;")
    lines.append(f"			productName = {PACKAGE_PRODUCT};")
    lines.append("		};")
    lines.append("/* End XCSwiftPackageProductDependency section */")
    lines.append("	};")
    lines.append(f"	rootObject = {project_id} /* Project object */;")
    lines.append("}")
    lines.append("")

    PROJECT.mkdir(parents=True, exist_ok=True)
    PBX.write_text("\n".join(lines), encoding="utf-8")

    SCHEME.parent.mkdir(parents=True, exist_ok=True)
    SCHEME.write_text(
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
               BlueprintIdentifier = "{target_id}"
               BuildableName = "PWROutlet.app"
               BlueprintName = "PWROutlet"
               ReferencedContainer = "container:PWROutlet.xcodeproj">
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
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "PWROutletAppTests.xctest"
               BlueprintName = "PWROutletAppTests"
               ReferencedContainer = "container:PWROutlet.xcodeproj">
            </BuildableReference>
         </TestableReference>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ui_target_id}"
               BuildableName = "PWROutletUITests.xctest"
               BlueprintName = "PWROutletUITests"
               ReferencedContainer = "container:PWROutlet.xcodeproj">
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
            BlueprintIdentifier = "{target_id}"
            BuildableName = "PWROutlet.app"
            BlueprintName = "PWROutlet"
            ReferencedContainer = "container:PWROutlet.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
</Scheme>
""",
        encoding="utf-8",
    )
    print(f"wrote {PBX.relative_to(ROOT)}")
    print(f"wrote {SCHEME.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
