//
//  FontBackend.swift
//  FontBox
//
//  Clean protocol boundary between FontBox's SwiftUI font manager and any
//  system file-overwrite backend you plug in inside Xcode.
//

import Foundation

enum FontBackendError: LocalizedError {
    case notConfigured(String)
    case notReady
    case operationFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured(let detail):
            return "尚未接入写入后端：\(detail)"
        case .notReady:
            return "后端尚未初始化，请先点击「初始化后端」"
        case .operationFailed(let detail):
            return detail
        }
    }
}

/// Implement this protocol in Xcode to connect your own system overwrite /
/// cache-clear / UI-reload implementation without touching any FontBox UI code.
@MainActor
protocol FontBackendProtocol: AnyObject {
    var displayName: String { get }
    var isReady: Bool { get }
    var statusSummary: String { get }

    /// Prepare the backend before reading/writing protected paths.
    func initialize(log: @escaping (String) -> Void) async throws

    /// Read a system font file (used for automatic original backup & verification).
    func readSystemFile(at path: String) throws -> Data

    /// Query the byte size of the system target file (used for VFS size-cap validation).
    func systemFileSize(at path: String) -> Int64?

    /// Overwrite the system target file with validated font data.
    func overwriteSystemFile(at path: String, data: Data) throws

    /// Clear font caches & SpringBoard MappedImageCache label directories.
    func clearFontCaches(log: @escaping (String) -> Void) throws -> Int

    /// Trigger UI / SpringBoard reload after applying or restoring fonts.
    func requestUIReload(log: @escaping (String) -> Void) throws
}

/// Default read-only / preview backend so FontBox compiles and runs out of the box.
/// Replace `FontBackendRegistry.shared.backend` in `FontBoxApp.swift` with your
/// own `FontBackendProtocol` implementation in Xcode.
@MainActor
final class PreviewOnlyFontBackend: FontBackendProtocol {
    let displayName = "只读预览模式（未接入写入后端）"
    private(set) var isReady: Bool = false
    private(set) var statusSummary: String = "未接入写入后端：可正常管理、预览、体检字体包"

    func initialize(log: @escaping (String) -> Void) async throws {
        isReady = true
        statusSummary = "只读预览后端已就绪（请在 FontBackend.swift 接入实际写入实现）"
        log("[Backend] PreviewOnlyFontBackend initialized (read-only mode)")
    }

    func readSystemFile(at path: String) throws -> Data {
        let url = URL(fileURLWithPath: path)
        return try Data(contentsOf: url)
    }

    func systemFileSize(at path: String) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let num = attrs[.size] as? NSNumber else {
            return nil
        }
        return num.int64Value
    }

    func overwriteSystemFile(at path: String, data: Data) throws {
        throw FontBackendError.notConfigured("请在 FontBackend.swift 实现 overwriteSystemFile(at:data:) 来覆盖 \(path)")
    }

    func clearFontCaches(log: @escaping (String) -> Void) throws -> Int {
        log("[Backend] 跳过系统缓存清理（只读预览模式）")
        return 0
    }

    func requestUIReload(log: @escaping (String) -> Void) throws {
        throw FontBackendError.notConfigured("请在 FontBackend.swift 实现 requestUIReload(log:)")
    }
}

@MainActor
final class FontBackendRegistry {
    static let shared = FontBackendRegistry()
    var backend: FontBackendProtocol = PreviewOnlyFontBackend()
}
