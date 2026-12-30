//
//  FontInspector.swift
//  FontBox
//
//  Pure Swift TrueType / OpenType / TTC binary & CoreText validator.
//

import Foundation
import CoreText

enum FontCheckSeverity: String, Codable {
    case ok
    case warning
    case error
}

struct FontCheckItem: Identifiable, Hashable {
    let id = UUID()
    let severity: FontCheckSeverity
    let message: String
}

enum FontContainerKind: String {
    case trueType = "TrueType (glyf)"
    case openTypeCFF = "OpenType (CFF)"
    case ttc = "TTC 合集"
    case unknown = "未知格式"
}

struct FontInspectionReport {
    let fileName: String
    let fileSize: Int64
    let containerKind: FontContainerKind
    let faceCount: Int
    let unitsPerEm: Int?
    let hasGlyf: Bool
    let hasCFF: Bool
    let hasFvar: Bool
    let hasGvar: Bool
    let fullFileChecksum: UInt32
    let checksumValid: Bool
    let coreTextFaceCount: Int
    let sampleFamilyName: String?
    let items: [FontCheckItem]

    var overallSeverity: FontCheckSeverity {
        if items.contains(where: { $0.severity == .error }) { return .error }
        if items.contains(where: { $0.severity == .warning }) { return .warning }
        return .ok
    }
}

enum FontInspector {
    private static let expectedSFNTChecksum: UInt32 = 0xB1B0AFBA

    static func inspect(
        url: URL,
        slot: BuiltinFontSlot?,
        systemOriginalSize: Int64? = nil
    ) -> FontInspectionReport {
        let fileName = url.lastPathComponent
        guard let data = try? Data(contentsOf: url), data.count >= 12 else {
            return FontInspectionReport(
                fileName: fileName,
                fileSize: 0,
                containerKind: .unknown,
                faceCount: 0,
                unitsPerEm: nil,
                hasGlyf: false,
                hasCFF: false,
                hasFvar: false,
                hasGvar: false,
                fullFileChecksum: 0,
                checksumValid: false,
                coreTextFaceCount: 0,
                sampleFamilyName: nil,
                items: [FontCheckItem(severity: .error, message: "文件为空或无法读取")]
            )
        }

        let coreTextDescriptors = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]) ?? []
        let familyName: String? = coreTextDescriptors.first.flatMap {
            CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String
        }

        return inspect(
            data: data,
            fileName: fileName,
            slot: slot,
            systemOriginalSize: systemOriginalSize,
            coreTextFaceCount: coreTextDescriptors.count,
            sampleFamilyName: familyName
        )
    }

    /// Pure data-only inspection path (unit-testable without UIKit/files).
    static func inspect(
        data: Data,
        fileName: String,
        slot: BuiltinFontSlot?,
        systemOriginalSize: Int64? = nil,
        coreTextFaceCount: Int = 1,
        sampleFamilyName: String? = nil
    ) -> FontInspectionReport {
        var items: [FontCheckItem] = []
        let fileSize = Int64(data.count)

        guard data.count >= 12 else {
            return FontInspectionReport(
                fileName: fileName,
                fileSize: fileSize,
                containerKind: .unknown,
                faceCount: 0,
                unitsPerEm: nil,
                hasGlyf: false,
                hasCFF: false,
                hasFvar: false,
                hasGvar: false,
                fullFileChecksum: 0,
                checksumValid: false,
                coreTextFaceCount: coreTextFaceCount,
                sampleFamilyName: sampleFamilyName,
                items: [FontCheckItem(severity: .error, message: "字体文件头长度不足")]
            )
        }

        let tag0 = readUInt32BE(data, 0)
        let containerKind: FontContainerKind
        var faceCount = 1
        var firstFontOffset = 0

        if tag0 == 0x74746366 { // 'ttcf'
            containerKind = .ttc
            let count = Int(readUInt32BE(data, 8))
            faceCount = count
            if count <= 0 || data.count < 12 + count * 4 {
                items.append(FontCheckItem(severity: .error, message: "TTC 文件头损坏或不包含子字体"))
            } else {
                firstFontOffset = Int(readUInt32BE(data, 12))
            }
        } else if tag0 == 0x00010000 || tag0 == 0x74727565 { // 0x00010000 / 'true'
            containerKind = .trueType
        } else if tag0 == 0x4F54544F { // 'OTTO'
            containerKind = .openTypeCFF
        } else {
            containerKind = .unknown
            items.append(FontCheckItem(severity: .error, message: "不是有效的 TrueType / OpenType / TTC 字体"))
        }

        var tables: [String: (offset: Int, length: Int)] = [:]
        if containerKind != .unknown && firstFontOffset >= 0 && firstFontOffset + 12 <= data.count {
            let numTables = Int(readUInt16BE(data, firstFontOffset + 4))
            let dirStart = firstFontOffset + 12
            if numTables > 0 && dirStart + numTables * 16 <= data.count {
                for i in 0..<numTables {
                    let rec = dirStart + i * 16
                    let tName = readTag(data, rec)
                    let tOff = Int(readUInt32BE(data, rec + 8))
                    let tLen = Int(readUInt32BE(data, rec + 12))
                    if tOff >= 0 && tLen >= 0 && tOff + tLen <= data.count {
                        tables[tName] = (tOff, tLen)
                    }
                }
            } else {
                items.append(FontCheckItem(severity: .error, message: "字体表目录损坏"))
            }
        }

        var unitsPerEm: Int? = nil
        if let head = tables["head"], head.length >= 20, head.offset + 20 <= data.count {
            unitsPerEm = Int(readUInt16BE(data, head.offset + 18))
        }

        let hasGlyf = tables["glyf"] != nil
        let hasCFF = tables["CFF "] != nil || tables["CFF2"] != nil
        let hasFvar = tables["fvar"] != nil
        let hasGvar = tables["gvar"] != nil

        let checksum = computeFullChecksum(data)
        let checksumValid = (checksum == expectedSFNTChecksum)

        // CoreText check
        if coreTextFaceCount <= 0 {
            items.append(FontCheckItem(severity: .error, message: "CoreText 无法解析任何字形面"))
        }

        // Size vs system original check (hard limit for VFS overwrite)
        if let orig = systemOriginalSize, orig > 0 {
            if fileSize > orig {
                items.append(FontCheckItem(
                    severity: .error,
                    message: "体积超出系统原版上限（\(formatBytes(fileSize)) > \(formatBytes(orig))），无法 VFS 覆写"
                ))
            } else {
                items.append(FontCheckItem(
                    severity: .ok,
                    message: "体积符合要求（\(formatBytes(fileSize)) ≤ \(formatBytes(orig))）"
                ))
            }
        }

        // Slot-specific checks matching ios27-font-guide
        if let slot {
            if slot.requiresTrueTypeGlyf && (!hasGlyf || hasCFF) {
                items.append(FontCheckItem(
                    severity: .error,
                    message: "\(slot.canonicalFileName) 必须是真 TrueType (glyf) 轮廓，不能直接用 CFF/OTF 改后缀"
                ))
            }

            if slot == .pingfangUI {
                if let upm = unitsPerEm {
                    if upm >= 1800 {
                        items.append(FontCheckItem(
                            severity: .warning,
                            message: "检测到 UPM = \(upm)（系统原版 1028），直接应用可能出现 2 倍字距"
                        ))
                    } else if upm < 800 {
                        items.append(FontCheckItem(
                            severity: .warning,
                            message: "检测到 UPM = \(upm)（系统原版 1028），直接应用会导致汉字挤压重叠，请在工坊缩放至 1028"
                        ))
                    } else {
                        items.append(FontCheckItem(
                            severity: .ok,
                            message: "UPM = \(upm)（接近原版 1028，字距正常）"
                        ))
                    }
                }
            } else if slot == .sfui || slot == .statusBarBattery {
                if let upm = unitsPerEm, upm != 2048 {
                    items.append(FontCheckItem(
                        severity: .warning,
                        message: "UPM = \(upm)（苹果原版为 2048，可能影响字号比例）"
                    ))
                }
                if !hasFvar {
                    items.append(FontCheckItem(
                        severity: .warning,
                        message: "缺少 fvar 可变字重表，iOS 27 可能会跳过并回退系统默认字体"
                    ))
                }
            } else if slot == .adtNumeric {
                if containerKind != .ttc {
                    items.append(FontCheckItem(severity: .warning, message: "锁屏字体原版为 TTC 合集"))
                }
                if !hasFvar {
                    items.append(FontCheckItem(severity: .warning, message: "缺少 fvar 可变字重表，锁屏时间可能无法调节粗细"))
                }
            }
        }

        // Single-file SFNT checksum check (TTC collections don't enforce single-file 0xB1B0AFBA on all tools)
        if containerKind != .ttc && containerKind != .unknown {
            if checksumValid {
                items.append(FontCheckItem(severity: .ok, message: "整文件校验和通过 (0xB1B0AFBA)"))
            } else {
                items.append(FontCheckItem(
                    severity: .warning,
                    message: String(format: "整文件校验和为 0x%08X（标准值 0xB1B0AFBA）", checksum)
                ))
            }
        }

        if items.isEmpty {
            items.append(FontCheckItem(severity: .ok, message: "基础结构校验通过"))
        }

        return FontInspectionReport(
            fileName: fileName,
            fileSize: fileSize,
            containerKind: containerKind,
            faceCount: faceCount,
            unitsPerEm: unitsPerEm,
            hasGlyf: hasGlyf,
            hasCFF: hasCFF,
            hasFvar: hasFvar,
            hasGvar: hasGvar,
            fullFileChecksum: checksum,
            checksumValid: checksumValid,
            coreTextFaceCount: coreTextFaceCount,
            sampleFamilyName: sampleFamilyName,
            items: items
        )
    }

    static func computeFullChecksum(_ data: Data) -> UInt32 {
        var sum: UInt32 = 0
        let count = data.count
        data.withUnsafeBytes { raw in
            guard let ptr = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            var i = 0
            while i < count {
                let b0 = UInt32(ptr[i])
                let b1 = (i + 1 < count) ? UInt32(ptr[i + 1]) : 0
                let b2 = (i + 2 < count) ? UInt32(ptr[i + 2]) : 0
                let b3 = (i + 3 < count) ? UInt32(ptr[i + 3]) : 0
                sum &+= (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
                i += 4
            }
        }
        return sum
    }

    static func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private static func readUInt16BE(_ data: Data, _ offset: Int) -> UInt16 {
        (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
    }

    private static func readUInt32BE(_ data: Data, _ offset: Int) -> UInt32 {
        (UInt32(data[offset]) << 24)
            | (UInt32(data[offset + 1]) << 16)
            | (UInt32(data[offset + 2]) << 8)
            | UInt32(data[offset + 3])
    }

    private static func readTag(_ data: Data, _ offset: Int) -> String {
        String(bytes: data[offset..<(offset + 4)], encoding: .ascii) ?? "????"
    }
}
