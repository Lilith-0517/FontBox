//
//  FontZipExtractor.swift
//  FontBox
//
//  Minimal dependency-free ZIP extractor using system zlib (stored + deflate).
//

import Foundation
import zlib

enum FontZipError: LocalizedError {
    case invalidArchive
    case unsupportedCompression(UInt16)
    case inflateFailed(Int32)
    case entryTooLarge
    case noFontsFound

    var errorDescription: String? {
        switch self {
        case .invalidArchive: return "ZIP 压缩包结构无效或已损坏"
        case .unsupportedCompression(let m): return "不支持的 ZIP 压缩方式 (\(m))"
        case .inflateFailed(let code): return "ZIP 解压失败 (zlib \(code))"
        case .entryTooLarge: return "压缩包内单个文件超过安全体积限制"
        case .noFontsFound: return "压缩包内未找到 .ttf / .ttc / .otf 字体文件"
        }
    }
}

enum FontZipExtractor {
    private static let maxSingleEntryBytes = 200 * 1024 * 1024 // 200 MB cap

    static func extractFontFiles(from zipURL: URL, to destinationDir: URL) throws -> [URL] {
        let data = try Data(contentsOf: zipURL)
        return try extractFontFiles(from: data, to: destinationDir)
    }

    static func extractFontFiles(from data: Data, to destinationDir: URL) throws -> [URL] {
        guard data.count >= 22 else { throw FontZipError.invalidArchive }

        // Locate End of Central Directory (0x06054b50) scanning backwards (max 64KB comment).
        let minEOCD = max(0, data.count - 65557)
        var eocdOffset: Int? = nil
        var pos = data.count - 22
        while pos >= minEOCD {
            if readUInt32LE(data, pos) == 0x06054b50 {
                let commentLen = Int(readUInt16LE(data, pos + 20))
                if pos + 22 + commentLen == data.count {
                    eocdOffset = pos
                    break
                }
            }
            pos -= 1
        }
        guard let eocd = eocdOffset else { throw FontZipError.invalidArchive }

        let totalEntries = Int(readUInt16LE(data, eocd + 10))
        let cdSize = Int(readUInt32LE(data, eocd + 12))
        let cdOffset = Int(readUInt32LE(data, eocd + 16))
        guard cdOffset >= 0, cdSize >= 0, cdOffset + cdSize <= data.count else {
            throw FontZipError.invalidArchive
        }

        let fm = FileManager.default
        try fm.createDirectory(at: destinationDir, withIntermediateDirectories: true)

        var extracted: [URL] = []
        var cursor = cdOffset

        for _ in 0..<totalEntries {
            guard cursor + 46 <= cdOffset + cdSize,
                  readUInt32LE(data, cursor) == 0x02014b50 else {
                throw FontZipError.invalidArchive
            }

            let method = readUInt16LE(data, cursor + 10)
            let compSize = Int(readUInt32LE(data, cursor + 20))
            let uncompSize = Int(readUInt32LE(data, cursor + 24))
            let nameLen = Int(readUInt16LE(data, cursor + 28))
            let extraLen = Int(readUInt16LE(data, cursor + 30))
            let commentLen = Int(readUInt16LE(data, cursor + 32))
            let localHeaderOffset = Int(readUInt32LE(data, cursor + 42))

            let nameStart = cursor + 46
            guard nameStart + nameLen <= data.count else { throw FontZipError.invalidArchive }
            let rawName = String(data: data[nameStart..<(nameStart + nameLen)], encoding: .utf8)
                ?? String(data: data[nameStart..<(nameStart + nameLen)], encoding: .ascii)
                ?? ""

            cursor = nameStart + nameLen + extraLen + commentLen

            // Skip directories, __MACOSX resource forks, hidden dotfiles, and non-fonts.
            if rawName.hasSuffix("/") || rawName.contains("__MACOSX/") { continue }
            let baseName = (rawName as NSString).lastPathComponent
            if baseName.isEmpty || baseName.hasPrefix(".") || baseName.contains("..") { continue }
            let ext = (baseName as NSString).pathExtension.lowercased()
            guard FontSafetyPolicy.allowedExtensions.contains(ext) else { continue }

            guard uncompSize >= 0, uncompSize <= maxSingleEntryBytes,
                  compSize >= 0, localHeaderOffset >= 0, localHeaderOffset + 30 <= data.count,
                  readUInt32LE(data, localHeaderOffset) == 0x04034b50 else {
                throw FontZipError.entryTooLarge
            }

            let localNameLen = Int(readUInt16LE(data, localHeaderOffset + 26))
            let localExtraLen = Int(readUInt16LE(data, localHeaderOffset + 28))
            let payloadStart = localHeaderOffset + 30 + localNameLen + localExtraLen
            guard payloadStart + compSize <= data.count else { throw FontZipError.invalidArchive }

            let compressedSlice = data.subdata(in: payloadStart..<(payloadStart + compSize))
            let outData: Data
            switch method {
            case 0:
                outData = compressedSlice
            case 8:
                outData = try inflateRawDeflate(compressedSlice, expectedSize: uncompSize)
            default:
                throw FontZipError.unsupportedCompression(method)
            }

            var outURL = destinationDir.appendingPathComponent(baseName)
            var dedup = 2
            while fm.fileExists(atPath: outURL.path) {
                let stem = (baseName as NSString).deletingPathExtension
                outURL = destinationDir.appendingPathComponent("\(stem)_\(dedup).\(ext)")
                dedup += 1
            }
            try outData.write(to: outURL, options: .atomic)
            extracted.append(outURL)
        }

        if extracted.isEmpty {
            throw FontZipError.noFontsFound
        }
        return extracted
    }

    private static func inflateRawDeflate(_ input: Data, expectedSize: Int) throws -> Data {
        var stream = z_stream()
        let initRc = inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initRc == Z_OK else { throw FontZipError.inflateFailed(initRc) }
        defer { inflateEnd(&stream) }

        var output = Data(capacity: max(expectedSize, 4096))
        let chunkSize = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        var status: Int32 = Z_OK
        try input.withUnsafeBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: Bytef.self) else { return }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(input.count)

            repeat {
                let produced: Int = buffer.withUnsafeMutableBytes { outRaw in
                    stream.next_out = outRaw.baseAddress!.assumingMemoryBound(to: Bytef.self)
                    stream.avail_out = uInt(chunkSize)
                    status = inflate(&stream, Z_NO_FLUSH)
                    return chunkSize - Int(stream.avail_out)
                }
                if produced > 0 {
                    output.append(buffer, count: produced)
                    if output.count > maxSingleEntryBytes {
                        throw FontZipError.entryTooLarge
                    }
                }
            } while status == Z_OK
        }

        guard status == Z_STREAM_END else {
            throw FontZipError.inflateFailed(status)
        }
        return output
    }

    private static func readUInt16LE(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
