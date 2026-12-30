#!/usr/bin/env python3
"""Generate a clean, deterministic FontBox.xcodeproj without external tools.

Sources: FontBox SwiftUI shell + LaraFontBackend + vendored lara-f2 core
(Vendor/lara-core, Eld3rly v2.0.4-build124). Binary payloads (.hwx ANE
templates, libxpf.dylib, AppIcon PNG) are stored base64 in the repo and
decoded by scripts/decode_vendor_binaries.py before this runs (build_ipa.sh
does both); if a decoded file is missing we still list it so the project
shape stays stable and the build fails loudly instead of silently.
"""

import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJ_DIR = ROOT / "FontBox.xcodeproj"

MARKETING_VERSION = "1.3.4"
CURRENT_PROJECT_VERSION = "9"

SWIFT_FILES = [
    "FontBox/FontBoxApp.swift",
    "FontBox/Core/FontTarget.swift",
    "FontBox/Core/FontInspector.swift",
    "FontBox/Core/FontZipExtractor.swift",
    "FontBox/Core/FontBackend.swift",
    "FontBox/Core/LaraFontBackend.swift",
    "FontBox/Core/FontPackStore.swift",
    "FontBox/Core/FontToolBridge.swift",
    "FontBox/Views/MinimalTheme.swift",
    "FontBox/Views/RootView.swift",
    "FontBox/Views/LibraryView.swift",
    "FontBox/Views/WorkshopView.swift",
    "FontBox/Views/PackDetailView.swift",
    "FontBox/Views/TargetsView.swift",
    "FontBox/Views/LogConsoleView.swift",
    "Vendor/lara-core/RemoteProfileUpdater.swift",
    "Vendor/lara-core/SceneResume.swift",
    "Vendor/lara-core/RespringView.swift",
]

VENDOR_DIR = ROOT / "Vendor/lara-core/kexploit"
OBJC_FILES = sorted(
    str(p.relative_to(ROOT))
    for p in VENDOR_DIR.rglob("*")
    if p.suffix in (".m", ".c")
)
HWX_FILES = sorted(
    str(p.relative_to(ROOT))[:-4]  # strip .b64
    for p in VENDOR_DIR.rglob("*.hwx.b64")
)
RESOURCE_FILES = HWX_FILES + ["FontBox/Assets.xcassets", "FontBox/Resources/FontTools"]
EMBED_FILES = ["Vendor/lara-core/lib/libxpf.dylib"]
INFO_PLIST = "Config/Info.plist"
ENTITLEMENTS = "Config/FontBox.entitlements"
BRIDGING_HEADER = "FontBox/FontBox-Bridging-Header.h"

FILE_TYPES = {
    ".swift": "sourcecode.swift",
    ".m": "sourcecode.c.objc",
    ".c": "sourcecode.c.c",
    ".h": "sourcecode.c.h",
    ".hwx": "file",
    ".dylib": "compiled.mach-o.dylib",
    ".xcassets": "folder.assetcatalog",
    ".plist": "text.plist.xml",
    ".entitlements": "text.plist.entitlements",
}


def uid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def generate() -> str:
    ids = {name: uid(f"{kind}:{name}") for kind, name in [
        ("project", "FontBox"), ("group", "main"), ("group", "products"),
        ("group", "FontBox"), ("group", "Core"), ("group", "Views"),
        ("group", "Config"), ("group", "Vendor"),
        ("product", "FontBox.app"), ("target", "FontBox"),
        ("phase", "sources"), ("phase", "frameworks"), ("phase", "resources"),
        ("phase", "embed"),
        ("cfglist", "project"), ("cfg", "project:Debug"), ("cfg", "project:Release"),
        ("cfglist", "target"), ("cfg", "target:Debug"), ("cfg", "target:Release"),
    ]}
    project_id = ids["FontBox"] if False else uid("project:FontBox")
    main_group_id, products_group_id = uid("group:main"), uid("group:products")
    sources_group_id, core_group_id = uid("group:FontBox"), uid("group:Core")
    views_group_id, config_group_id = uid("group:Views"), uid("group:Config")
    vendor_group_id = uid("group:Vendor")
    app_product_id, target_id = uid("product:FontBox.app"), uid("target:FontBox")
    sources_phase_id = uid("phase:sources")
    frameworks_phase_id = uid("phase:frameworks")
    resources_phase_id = uid("phase:resources")
    embed_phase_id = uid("phase:embed")
    proj_cfg_list_id = uid("cfglist:project")
    proj_debug_id, proj_release_id = uid("cfg:project:Debug"), uid("cfg:project:Release")
    tgt_cfg_list_id = uid("cfglist:target")
    tgt_debug_id, tgt_release_id = uid("cfg:target:Debug"), uid("cfg:target:Release")

    source_files = SWIFT_FILES + OBJC_FILES
    all_refs = source_files + RESOURCE_FILES + EMBED_FILES + [INFO_PLIST, ENTITLEMENTS, BRIDGING_HEADER]
    file_refs = {rel: uid(f"fileref:{rel}") for rel in all_refs}
    build_files = {rel: uid(f"buildfile:{rel}") for rel in source_files + RESOURCE_FILES + EMBED_FILES}

    def ref_line(rel: str) -> str:
        name = Path(rel).name
        if rel == "FontBox/Resources/FontTools":
            ftype = "folder"
        else:
            ftype = FILE_TYPES.get(Path(rel).suffix, "file")
        return (f'\t\t{file_refs[rel]} /* {name} */ = {{isa = PBXFileReference; '
                f'lastKnownFileType = {ftype}; path = "{rel}"; sourceTree = "<group>"; }};')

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
    for rel in source_files:
        lines.append(f"\t\t{build_files[rel]} /* {Path(rel).name} in Sources */ = "
                     f"{{isa = PBXBuildFile; fileRef = {file_refs[rel]} /* {Path(rel).name} */; }};")
    for rel in RESOURCE_FILES:
        lines.append(f"\t\t{build_files[rel]} /* {Path(rel).name} in Resources */ = "
                     f"{{isa = PBXBuildFile; fileRef = {file_refs[rel]} /* {Path(rel).name} */; }};")
    for rel in EMBED_FILES:
        lines.append(f"\t\t{build_files[rel]} /* {Path(rel).name} in Embed Frameworks */ = "
                     f"{{isa = PBXBuildFile; fileRef = {file_refs[rel]} /* {Path(rel).name} */; "
                     f"settings = {{ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }}; }};")
    lines += [
        "/* End PBXBuildFile section */",
        "",
        "/* Begin PBXCopyFilesBuildPhase section */",
        f"\t\t{embed_phase_id} /* Embed Frameworks */ = {{",
        "\t\t\tisa = PBXCopyFilesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        '\t\t\tdstPath = "";',
        "\t\t\tdstSubfolderSpec = 10;",
        "\t\t\tfiles = (",
    ]
    for rel in EMBED_FILES:
        lines.append(f"\t\t\t\t{build_files[rel]} /* {Path(rel).name} in Embed Frameworks */,")
    lines += [
        "\t\t\t);",
        '\t\t\tname = "Embed Frameworks";',
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXCopyFilesBuildPhase section */",
        "",
        "/* Begin PBXFileReference section */",
        f"\t\t{app_product_id} /* FontBox.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = FontBox.app; sourceTree = BUILT_PRODUCTS_DIR; }};",
    ]
    lines += [ref_line(rel) for rel in all_refs]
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
        f"\t\t\t\t{vendor_group_id} /* Vendor */,",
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
        f"\t\t\t\t{file_refs[INFO_PLIST]} /* Info.plist */,",
        f"\t\t\t\t{file_refs[ENTITLEMENTS]} /* FontBox.entitlements */,",
        "\t\t\t);",
        '\t\t\tsourceTree = "<group>";',
        "\t\t};",
    ]

    def group(gid, name, rels):
        out = [f"\t\t{gid} /* {name} */ = {{", "\t\t\tisa = PBXGroup;", "\t\t\tchildren = ("]
        out += [f"\t\t\t\t{file_refs[r]} /* {Path(r).name} */," for r in rels]
        out += ["\t\t\t);", f"\t\t\tname = {name};", '\t\t\tsourceTree = "<group>";', "\t\t};"]
        return out

    lines += group(sources_group_id, "FontBox",
                   [r for r in SWIFT_FILES if r.startswith("FontBox/")] + [BRIDGING_HEADER, "FontBox/Assets.xcassets"])
    lines += group(vendor_group_id, "Vendor",
                   [r for r in source_files if r.startswith("Vendor/")] + HWX_FILES + EMBED_FILES)
    lines += [
        "/* End PBXGroup section */",
        "",
        "/* Begin PBXNativeTarget section */",
        f"\t\t{target_id} /* FontBox */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f'\t\t\tbuildConfigurationList = {tgt_cfg_list_id} /* Build configuration list for PBXNativeTarget "FontBox" */;',
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{sources_phase_id} /* Sources */,",
        f"\t\t\t\t{frameworks_phase_id} /* Frameworks */,",
        f"\t\t\t\t{resources_phase_id} /* Resources */,",
        f"\t\t\t\t{embed_phase_id} /* Embed Frameworks */,",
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
        f'\t\t\tbuildConfigurationList = {proj_cfg_list_id} /* Build configuration list for PBXProject "FontBox" */;',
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
    ]
    for rel in RESOURCE_FILES:
        lines.append(f"\t\t\t\t{build_files[rel]} /* {Path(rel).name} in Resources */,")
    lines += [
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
    for rel in source_files:
        lines.append(f"\t\t\t\t{build_files[rel]} /* {Path(rel).name} in Sources */,")
    lines += [
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXSourcesBuildPhase section */",
        "",
        "/* Begin XCBuildConfiguration section */",
    ]

    for cfg_id, cfg_name, debug in [(proj_debug_id, "Debug", True), (proj_release_id, "Release", False)]:
        lines += [
            f"\t\t{cfg_id} /* {cfg_name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
            "\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;",
            "\t\t\t\tCLANG_ENABLE_MODULES = YES;",
            "\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;",
            "\t\t\t\tCLANG_ENABLE_OBJC_WEAK = YES;",
            f'\t\t\t\tDEBUG_INFORMATION_FORMAT = {"dwarf" if debug else chr(34)+"dwarf-with-dsym"+chr(34)};',
            "\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;",
            "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 26.0;",
            "\t\t\t\tONLY_ACTIVE_ARCH = NO;",
            "\t\t\t\tSDKROOT = iphoneos;",
        ]
        if debug:
            lines.append('\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";')
        else:
            lines.append("\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;")
        lines += ["\t\t\t};", f"\t\t\tname = {cfg_name};", "\t\t};"]

    for cfg_id, cfg_name in [(tgt_debug_id, "Debug"), (tgt_release_id, "Release")]:
        lines += [
            f"\t\t{cfg_id} /* {cfg_name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
            "\t\t\t\tARCHS = arm64e;",
            "\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
            "\t\t\t\tCODE_SIGN_ENTITLEMENTS = \"Config/FontBox.entitlements\";",
            "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
            f"\t\t\t\tCURRENT_PROJECT_VERSION = {CURRENT_PROJECT_VERSION};",
            '\t\t\t\tDEVELOPMENT_TEAM = "";',
            "\t\t\t\tGENERATE_INFOPLIST_FILE = NO;",
            "\t\t\t\tHEADER_SEARCH_PATHS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"$(SRCROOT)/Vendor/lara-core",',
            '\t\t\t\t\t"$(SRCROOT)/Vendor/lara-core/kexploit",',
            '\t\t\t\t\t"$(SRCROOT)/Vendor/lara-core/kexploit/**",',
            '\t\t\t\t\t"$(SRCROOT)/Vendor/lara-core/headers",',
            '\t\t\t\t\t"$(SRCROOT)/Vendor/lara-core/lib/choma",',
            "\t\t\t\t);",
            f'\t\t\t\tINFOPLIST_FILE = "{INFO_PLIST}";',
            "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 26.0;",
            "\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"@executable_path/Frameworks",',
            "\t\t\t\t);",
            "\t\t\t\tLIBRARY_SEARCH_PATHS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"$(PROJECT_DIR)/Vendor/lara-core/lib",',
            "\t\t\t\t);",
            f"\t\t\t\tMARKETING_VERSION = {MARKETING_VERSION};",
            "\t\t\t\tOTHER_LDFLAGS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"-lz",',
            '\t\t\t\t\t"-framework",',
            '\t\t\t\t\t"IOKit",',
            '\t\t\t\t\t"-lcompression",',
            "\t\t\t\t);",
            "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.lilith.fontbox;",
            '\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";',
            '\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";',
            f'\t\t\t\tSWIFT_OBJC_BRIDGING_HEADER = "{BRIDGING_HEADER}";',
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


SCHEME = """<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target}" BuildableName = "FontBox.app" BlueprintName = "FontBox" ReferencedContainer = "container:FontBox.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <ArchiveAction buildConfiguration = "Debug" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""


def main() -> None:
    PROJ_DIR.mkdir(parents=True, exist_ok=True)
    pbx = PROJ_DIR / "project.pbxproj"
    pbx.write_text(generate(), encoding="utf-8")
    scheme_dir = PROJ_DIR / "xcshareddata/xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    (scheme_dir / "FontBox.xcscheme").write_text(
        SCHEME.format(target=uid("target:FontBox")), encoding="utf-8")
    print(f"Generated {pbx} ({len(SWIFT_FILES)} swift, {len(OBJC_FILES)} objc/c, {len(HWX_FILES)} hwx)")


if __name__ == "__main__":
    main()
