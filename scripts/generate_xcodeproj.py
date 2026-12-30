#!/usr/bin/env python3
"""Generate a clean, deterministic FontBox.xcodeproj without external tools."""

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJ_DIR = ROOT / "FontBox.xcodeproj"

SWIFT_FILES = [
    "FontBox/FontBoxApp.swift",
    "FontBox/Core/FontTarget.swift",
    "FontBox/Core/FontInspector.swift",
    "FontBox/Core/FontZipExtractor.swift",
    "FontBox/Core/FontBackend.swift",
    "FontBox/Core/FontPackStore.swift",
    "FontBox/Views/RootView.swift",
    "FontBox/Views/LibraryView.swift",
    "FontBox/Views/PackDetailView.swift",
    "FontBox/Views/TargetsView.swift",
    "FontBox/Views/LogConsoleView.swift",
]

INFO_PLIST = "Config/Info.plist"


def uid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def generate() -> str:
    project_id = uid("project:FontBox")
    main_group_id = uid("group:main")
    products_group_id = uid("group:products")
    sources_group_id = uid("group:FontBox")
    core_group_id = uid("group:Core")
    views_group_id = uid("group:Views")
    config_group_id = uid("group:Config")

    app_product_id = uid("product:FontBox.app")
    target_id = uid("target:FontBox")
    sources_phase_id = uid("phase:sources")
    frameworks_phase_id = uid("phase:frameworks")
    resources_phase_id = uid("phase:resources")

    proj_cfg_list_id = uid("cfglist:project")
    proj_debug_id = uid("cfg:project:Debug")
    proj_release_id = uid("cfg:project:Release")

    tgt_cfg_list_id = uid("cfglist:target")
    tgt_debug_id = uid("cfg:target:Debug")
    tgt_release_id = uid("cfg:target:Release")

    info_plist_ref = uid(f"fileref:{INFO_PLIST}")

    file_refs = {}
    build_files = {}
    for rel in SWIFT_FILES:
        file_refs[rel] = uid(f"fileref:{rel}")
        build_files[rel] = uid(f"buildfile:{rel}")

    lines = [
        "// !$*UTF8*$!",
        "{",
        "\tarchiveVersion = 1;",
        "\tclasses = {",
        "\t};",
        "\tobjectVersion = 56;",
        "\tobjects = {",
        "",
        "/* Begin PBXBuildFile section */",
    ]

    for rel in SWIFT_FILES:
        name = Path(rel).name
        lines.append(
            f"\t\t{build_files[rel]} /* {name} in Sources */ = "
            f"{{isa = PBXBuildFile; fileRef = {file_refs[rel]} /* {name} */; }};"
        )

    lines += [
        "/* End PBXBuildFile section */",
        "",
        "/* Begin PBXFileReference section */",
        f'\t\t{app_product_id} /* FontBox.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = FontBox.app; sourceTree = BUILT_PRODUCTS_DIR; }};',
        f'\t\t{info_plist_ref} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};',
    ]

    for rel in SWIFT_FILES:
        name = Path(rel).name
        lines.append(
            f'\t\t{file_refs[rel]} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{name}"; sourceTree = "<group>"; }};'
        )

    core_refs = [f"\t\t\t\t{file_refs[r]} /* {Path(r).name} */," for r in SWIFT_FILES if r.startswith("FontBox/Core/")]
    view_refs = [f"\t\t\t\t{file_refs[r]} /* {Path(r).name} */," for r in SWIFT_FILES if r.startswith("FontBox/Views/")]
    app_ref = f"\t\t\t\t{file_refs['FontBox/FontBoxApp.swift']} /* FontBoxApp.swift */,"

    lines += [
        "/* End PBXFileReference section */",
        "",
        "/* Begin PBXFrameworksBuildPhase section */",
        f"\t\t{frameworks_phase_id} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXFrameworksBuildPhase section */",
        "",
        "/* Begin PBXGroup section */",
        f"\t\t{main_group_id} = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{sources_group_id} /* FontBox */,",
        f"\t\t\t\t{config_group_id} /* Config */,",
        f"\t\t\t\t{products_group_id} /* Products */,",
        "\t\t\t);",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        f"\t\t{products_group_id} /* Products */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{app_product_id} /* FontBox.app */,",
        "\t\t\t);",
        "\t\t\tname = Products;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        f"\t\t{config_group_id} /* Config */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{info_plist_ref} /* Info.plist */,",
        "\t\t\t);",
        "\t\t\tpath = Config;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        f"\t\t{sources_group_id} /* FontBox */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        app_ref,
        f"\t\t\t\t{core_group_id} /* Core */,",
        f"\t\t\t\t{views_group_id} /* Views */,",
        "\t\t\t);",
        "\t\t\tpath = FontBox;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        f"\t\t{core_group_id} /* Core */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        *core_refs,
        "\t\t\t);",
        "\t\t\tpath = Core;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        f"\t\t{views_group_id} /* Views */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        *view_refs,
        "\t\t\t);",
        "\t\t\tpath = Views;",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
        "/* End PBXGroup section */",
        "",
        "/* Begin PBXNativeTarget section */",
        f"\t\t{target_id} /* FontBox */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {tgt_cfg_list_id} /* Build configuration list for PBXNativeTarget \"FontBox\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{sources_phase_id} /* Sources */,",
        f"\t\t\t\t{frameworks_phase_id} /* Frameworks */,",
        f"\t\t\t\t{resources_phase_id} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = (",
        "\t\t\t);",
        "\t\t\tdependencies = (",
        "\t\t\t);",
        "\t\t\tname = FontBox;",
        "\t\t\tproductName = FontBox;",
        f"\t\t\tproductReference = {app_product_id} /* FontBox.app */;",
        '\t\t\tproductType = "com.apple.product-type.application";',
        "\t\t};",
        "/* End PBXNativeTarget section */",
        "",
        "/* Begin PBXProject section */",
        f"\t\t{project_id} /* Project object */ = {{",
        "\t\t\tisa = PBXProject;",
        "\t\t\tattributes = {",
        "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
        "\t\t\t\tLastSwiftUpdateCheck = 1600;",
        "\t\t\t\tLastUpgradeCheck = 1600;",
        "\t\t\t};",
        f"\t\t\tbuildConfigurationList = {proj_cfg_list_id} /* Build configuration list for PBXProject \"FontBox\" */;",
        '\t\t\tcompatibilityVersion = "Xcode 14.0";',
        "\t\t\tdevelopmentRegion = zh_CN;",
        "\t\t\thasScannedForEncodings = 0;",
        "\t\t\tknownRegions = (",
        "\t\t\t\tzh_CN,",
        "\t\t\t\ten,",
        "\t\t\t\tBase,",
        "\t\t\t);",
        f"\t\t\tmainGroup = {main_group_id};",
        f"\t\t\tproductRefGroup = {products_group_id} /* Products */;",
        '\t\t\tprojectDirPath = "";',
        '\t\t\tprojectRoot = "";',
        "\t\t\ttargets = (",
        f"\t\t\t\t{target_id} /* FontBox */,",
        "\t\t\t);",
        "\t\t};",
        "/* End PBXProject section */",
        "",
        "/* Begin PBXResourcesBuildPhase section */",
        f"\t\t{resources_phase_id} /* Resources */ = {{",
        "\t\t\tisa = PBXResourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXResourcesBuildPhase section */",
        "",
        "/* Begin PBXSourcesBuildPhase section */",
        f"\t\t{sources_phase_id} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ]

    for rel in SWIFT_FILES:
        lines.append(f"\t\t\t\t{build_files[rel]} /* {Path(rel).name} in Sources */,")

    lines += [
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXSourcesBuildPhase section */",
        "",
        "/* Begin XCBuildConfiguration section */",
        f"\t\t{proj_debug_id} /* Debug */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;",
        "\t\t\t\tCLANG_ENABLE_MODULES = YES;",
        "\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;",
        "\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;",
        "\t\t\t\tENABLE_TESTABILITY = YES;",
        "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;",
        "\t\t\t\tONLY_ACTIVE_ARCH = NO;",
        "\t\t\t\tSDKROOT = iphoneos;",
        "\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-Onone\";",
        "\t\t\t};",
        "\t\t\tname = Debug;",
        "\t\t};",
        f"\t\t{proj_release_id} /* Release */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;",
        "\t\t\t\tCLANG_ENABLE_MODULES = YES;",
        "\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;",
        '\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";',
        "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;",
        "\t\t\t\tSDKROOT = iphoneos;",
        "\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;",
        "\t\t\t};",
        "\t\t\tname = Release;",
        "\t\t};",
    ]

    for cfg_id, cfg_name in [(tgt_debug_id, "Debug"), (tgt_release_id, "Release")]:
        lines += [
            f"\t\t{cfg_id} /* {cfg_name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
            "\t\t\t\tARCHS = arm64;",
            "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
            "\t\t\t\tCURRENT_PROJECT_VERSION = 1;",
            '\t\t\t\tDEVELOPMENT_TEAM = "";',
            "\t\t\t\tGENERATE_INFOPLIST_FILE = NO;",
            f'\t\t\t\tINFOPLIST_FILE = "{INFO_PLIST}";',
            "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;",
            "\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"@executable_path/Frameworks",',
            "\t\t\t\t);",
            "\t\t\t\tMARKETING_VERSION = 1.0.0;",
            "\t\t\t\tOTHER_LDFLAGS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"-lz",',
            "\t\t\t\t);",
            "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.lilith.fontbox;",
            '\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";',
            '\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";',
            "\t\t\t\tSWIFT_VERSION = 5.0;",
            '\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";',
            "\t\t\t};",
            f"\t\t\tname = {cfg_name};",
            "\t\t};",
        ]

    lines += [
        "/* End XCBuildConfiguration section */",
        "",
        "/* Begin XCConfigurationList section */",
        f'\t\t{proj_cfg_list_id} /* Build configuration list for PBXProject "FontBox" */ = {{',
        "\t\t\tisa = XCConfigurationList;",
        "\t\t\tbuildConfigurations = (",
        f"\t\t\t\t{proj_debug_id} /* Debug */,",
        f"\t\t\t\t{proj_release_id} /* Release */,",
        "\t\t\t);",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        f'\t\t{tgt_cfg_list_id} /* Build configuration list for PBXNativeTarget "FontBox" */ = {{',
        "\t\t\tisa = XCConfigurationList;",
        "\t\t\tbuildConfigurations = (",
        f"\t\t\t\t{tgt_debug_id} /* Debug */,",
        f"\t\t\t\t{tgt_release_id} /* Release */,",
        "\t\t\t);",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        "/* End XCConfigurationList section */",
        "\t};",
        f"\trootObject = {project_id} /* Project object */;",
        "}",
        "",
    ]
    return "\n".join(lines)


def main() -> None:
    PROJ_DIR.mkdir(parents=True, exist_ok=True)
    pbx = PROJ_DIR / "project.pbxproj"
    pbx.write_text(generate(), encoding="utf-8")
    print(f"Generated {pbx}")


if __name__ == "__main__":
    main()
