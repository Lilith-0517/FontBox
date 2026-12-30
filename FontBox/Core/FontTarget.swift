//
//  FontTarget.swift
//  FontBox
//

import Foundation

enum BuiltinFontSlot: String, CaseIterable, Codable, Identifiable {
    case pingfangUI
    case sfui
    case adtNumeric
    case statusBarBattery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pingfangUI: return "中文全局"
        case .sfui: return "英数全局"
        case .adtNumeric: return "锁屏时间"
        case .statusBarBattery: return "状态栏电池"
        }
    }

    var subtitle: String {
        switch self {
        case .pingfangUI: return "中文、日文假名与标点"
        case .sfui: return "英文、数字与西文符号"
        case .adtNumeric: return "锁屏大号与单行时钟"
        case .statusBarBattery: return "状态栏电池百分比数字"
        }
    }

    var canonicalFileName: String {
        switch self {
        case .pingfangUI: return "PingFangUI.ttc"
        case .sfui: return "SFUI.ttf"
        case .adtNumeric: return "ADTNumeric.ttc"
        case .statusBarBattery: return "SFProRoundedStatusBar.ttf"
        }
    }

    var systemPath: String {
        switch self {
        case .pingfangUI:
            return "/System/Library/PrivateFrameworks/FontServices.framework/CorePrivate/PingFangUI.ttc"
        case .sfui:
            return "/System/Library/Fonts/Core/SFUI.ttf"
        case .adtNumeric:
            return "/System/Library/Fonts/Core/ADTNumeric.ttc"
        case .statusBarBattery:
            return "/System/Library/PrivateFrameworks/UIKitCore.framework/SFProRoundedStatusBar.ttf"
        }
    }

    var iconName: String {
        switch self {
        case .pingfangUI: return "character.zh"
        case .sfui: return "textformat.abc"
        case .adtNumeric: return "clock"
        case .statusBarBattery: return "battery.75percent"
        }
    }

    var expectedUPM: Int? {
        switch self {
        case .pingfangUI: return 1028
        case .sfui: return 2048
        case .adtNumeric: return nil
        case .statusBarBattery: return 2048
        }
    }

    var requiresTrueTypeGlyf: Bool {
        switch self {
        case .sfui, .statusBarBattery: return true
        case .pingfangUI, .adtNumeric: return false
        }
    }

    var expectsVariableFvar: Bool {
        switch self {
        case .sfui, .adtNumeric, .statusBarBattery: return true
        case .pingfangUI: return false
        }
    }

    /// Match an imported filename to one of the 4 canonical iOS 27 slots.
    static func match(fileName: String) -> BuiltinFontSlot? {
        let lower = (fileName as NSString).lastPathComponent.lowercased()
        if lower == "pingfangui.ttc" || lower.hasPrefix("pingfangui") && lower.hasSuffix(".ttc") {
            return .pingfangUI
        }
        if lower == "sfui.ttf" || (lower.hasPrefix("sfui") && !lower.contains("rounded") && !lower.contains("mono") && !lower.contains("italic") && lower.hasSuffix(".ttf")) {
            return .sfui
        }
        if lower == "adtnumeric.ttc" || (lower.hasPrefix("adtnumeric") && lower.hasSuffix(".ttc")) {
            return .adtNumeric
        }
        if lower == "sfproroundedstatusbar.ttf" || (lower.contains("statusbar") && lower.hasSuffix(".ttf")) {
            return .statusBarBattery
        }
        return nil
    }
}

struct CustomFontTarget: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var systemPath: String

    var fileName: String {
        (systemPath as NSString).lastPathComponent
    }
}

enum FontSafetyPolicy {
    private static let blockedFragments = [
        "/coreaddition/",
        "applecoloremoji",
        "/keyboard",
        "/keyboards/",
        "lastresort",
        "symbol"
    ]

    static let allowedExtensions: Set<String> = ["ttf", "ttc", "otf"]

    static func isBlockedTarget(_ path: String) -> Bool {
        let lower = path.lowercased()
        if !lower.hasPrefix("/system/") && !lower.hasPrefix("/private/preboot/") {
            return true
        }
        return blockedFragments.contains { lower.contains($0) }
    }

    static func validateTargetPath(_ path: String) -> String? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "路径不能为空" }
        guard trimmed.hasPrefix("/") else { return "必须填写绝对路径（以 / 开头）" }
        guard !trimmed.contains("..") else { return "路径不允许包含 .." }
        let ext = (trimmed as NSString).pathExtension.lowercased()
        guard allowedExtensions.contains(ext) else {
            return "仅支持 .ttf / .ttc / .otf 字体目标路径"
        }
        if isBlockedTarget(trimmed) {
            return "该路径属于受保护的系统关键字体（Emoji / 键盘 / LastResort / 非系统目录），已禁止覆盖"
        }
        return nil
    }
}
