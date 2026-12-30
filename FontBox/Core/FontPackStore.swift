//
//  FontPackStore.swift
//  FontBox
//

import Foundation
import Combine
import CoreText
import UIKit

struct FontPackEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var slot: BuiltinFontSlot?
    var customTargetPath: String?
    var storedFileName: String
    var originalFileName: String
    var fileSize: Int64
    var addedAt: Date = Date()

    var effectiveTargetPath: String? {
        if let slot { return slot.systemPath }
        return customTargetPath
    }

    var displayLabel: String {
        if let slot { return slot.title }
        if let customTargetPath {
            return (customTargetPath as NSString).lastPathComponent
        }
        return originalFileName
    }
}

struct FontPack: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var entries: [FontPackEntry] = []

    func entry(for slot: BuiltinFontSlot) -> FontPackEntry? {
        entries.first { $0.slot == slot }
    }

    var coveredSlots: [BuiltinFontSlot] {
        BuiltinFontSlot.allCases.filter { entry(for: $0) != nil }
    }

    var totalBytes: Int64 {
        entries.reduce(0) { $0 + $1.fileSize }
    }
}

struct FontLogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let message: String
}

@MainActor
final class FontPackStore: ObservableObject {
    static let shared = FontPackStore()

    @Published var packs: [FontPack] = []
    @Published var customTargets: [CustomFontTarget] = []
    @Published var activePackID: UUID?
    @Published var logs: [FontLogEntry] = []

    @Published var backendReady: Bool = false
    @Published var backendStatus: String = ""
    @Published var isBusy: Bool = false
    @Published var busyTitle: String = ""
    @Published var busyProgress: Double = 0
    @Published var lastBanner: (isError: Bool, text: String)?

    private let fm = FileManager.default
    private let rootDir: URL
    private let packsDir: URL
    private let originalsDir: URL
    private let packsIndexURL: URL
    private let customTargetsURL: URL
    private let activePackKey = "fontbox.activePackID"

    private init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        rootDir = docs.appendingPathComponent("FontBox", isDirectory: true)
        packsDir = rootDir.appendingPathComponent("Packs", isDirectory: true)
        originalsDir = rootDir.appendingPathComponent("Originals", isDirectory: true)
        packsIndexURL = rootDir.appendingPathComponent("packs.json")
        customTargetsURL = rootDir.appendingPathComponent("custom_targets.json")

        try? fm.createDirectory(at: packsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: originalsDir, withIntermediateDirectories: true)

        backendReady = FontBackendRegistry.shared.backend.isReady
        backendStatus = FontBackendRegistry.shared.backend.statusSummary

        loadAll()
        log("FontBox 已启动 · 已加载 \(packs.count) 套字体方案")
    }

    // MARK: - Logging

    func log(_ message: String) {
        let entry = FontLogEntry(timestamp: Date(), message: message)
        logs.append(entry)
        if logs.count > 500 {
            logs.removeFirst(logs.count - 500)
        }
    }

    func clearLogs() {
        logs.removeAll()
    }

    // MARK: - Paths

    func packDirectory(for packID: UUID) -> URL {
        packsDir.appendingPathComponent(packID.uuidString, isDirectory: true)
    }

    func fileURL(for entry: FontPackEntry, in pack: FontPack) -> URL {
        packDirectory(for: pack.id).appendingPathComponent(entry.storedFileName)
    }

    func originalBackupURL(for targetPath: String) -> URL {
        let sanitized = targetPath
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .replacingOccurrences(of: "/", with: "__")
        return originalsDir.appendingPathComponent(sanitized)
    }

    func hasOriginalBackup(for targetPath: String) -> Bool {
        fm.fileExists(atPath: originalBackupURL(for: targetPath).path)
    }

    func originalBackupSize(for targetPath: String) -> Int64? {
        let url = originalBackupURL(for: targetPath)
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return nil
        }
        return size.int64Value
    }

    func systemOrBackupSize(for targetPath: String) -> Int64? {
        if let live = FontBackendRegistry.shared.backend.systemFileSize(at: targetPath) {
            return live
        }
        return originalBackupSize(for: targetPath)
    }

    // MARK: - Persistence

    private func loadAll() {
        if let data = try? Data(contentsOf: packsIndexURL),
           let decoded = try? JSONDecoder().decode([FontPack].self, from: data) {
            packs = decoded
        }
        if let data = try? Data(contentsOf: customTargetsURL),
           let decoded = try? JSONDecoder().decode([CustomFontTarget].self, from: data) {
            customTargets = decoded
        }
        if let raw = UserDefaults.standard.string(forKey: activePackKey),
           let id = UUID(uuidString: raw) {
            activePackID = id
        }
    }

    private func savePacks() {
        guard let data = try? JSONEncoder().encode(packs) else { return }
        try? data.write(to: packsIndexURL, options: .atomic)
    }

    private func saveCustomTargets() {
        guard let data = try? JSONEncoder().encode(customTargets) else { return }
        try? data.write(to: customTargetsURL, options: .atomic)
    }

    private func setActivePack(_ id: UUID?) {
        activePackID = id
        if let id {
            UserDefaults.standard.set(id.uuidString, forKey: activePackKey)
        } else {
            UserDefaults.standard.removeObject(forKey: activePackKey)
        }
    }

    // MARK: - Backend Init

    func initializeBackend() async {
        guard !isBusy else { return }
        isBusy = true
        busyTitle = "正在初始化后端…"
        busyProgress = 0.25
        defer { isBusy = false }

        do {
            try await FontBackendRegistry.shared.backend.initialize { [weak self] line in
                Task { @MainActor in self?.log(line) }
            }
            backendReady = FontBackendRegistry.shared.backend.isReady
            backendStatus = FontBackendRegistry.shared.backend.statusSummary
            lastBanner = (false, backendStatus)
        } catch {
            backendReady = FontBackendRegistry.shared.backend.isReady
            backendStatus = error.localizedDescription
            log("[Error] 后端初始化失败：\(error.localizedDescription)")
            lastBanner = (true, error.localizedDescription)
        }
    }

    // MARK: - Import & Pack Management

    func importURLs(_ urls: [URL], preferredName: String? = nil) {
        guard !urls.isEmpty else { return }
        var stagedFiles: [URL] = []
        var tempDirs: [URL] = []
        var derivedName = preferredName

        defer {
            for d in tempDirs { try? fm.removeItem(at: d) }
        }

        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let ext = url.pathExtension.lowercased()
            if ext == "zip" {
                let stage = fm.temporaryDirectory.appendingPathComponent("fontbox-zip-\(UUID().uuidString)", isDirectory: true)
                tempDirs.append(stage)
                do {
                    let extracted = try FontZipExtractor.extractFontFiles(from: url, to: stage)
                    stagedFiles.append(contentsOf: extracted)
                    if derivedName == nil {
                        derivedName = url.deletingPathExtension().lastPathComponent
                    }
                    log("已解压 ZIP「\(url.lastPathComponent)」：提取 \(extracted.count) 个字体文件")
                } catch {
                    log("[Error] 解压 \(url.lastPathComponent) 失败：\(error.localizedDescription)")
                    lastBanner = (true, "解压失败：\(error.localizedDescription)")
                }
            } else if FontSafetyPolicy.allowedExtensions.contains(ext) {
                let stage = fm.temporaryDirectory.appendingPathComponent("fontbox-file-\(UUID().uuidString)", isDirectory: true)
                tempDirs.append(stage)
                try? fm.createDirectory(at: stage, withIntermediateDirectories: true)
                let copyURL = stage.appendingPathComponent(url.lastPathComponent)
                do {
                    try fm.copyItem(at: url, to: copyURL)
                    stagedFiles.append(copyURL)
                    if derivedName == nil {
                        derivedName = url.deletingPathExtension().lastPathComponent
                    }
                } catch {
                    log("[Error] 复制 \(url.lastPathComponent) 失败：\(error.localizedDescription)")
                }
            } else {
                log("[Skip] 忽略不支持的文件：\(url.lastPathComponent)")
            }
        }

        guard !stagedFiles.isEmpty else {
            if lastBanner == nil {
                lastBanner = (true, "未找到可导入的 .ttf / .ttc / .otf / .zip 文件")
            }
            return
        }

        let packName = (derivedName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? "字体方案 \(packs.count + 1)"
        var pack = FontPack(name: packName)
        let dir = packDirectory(for: pack.id)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        for file in stagedFiles {
            let slot = BuiltinFontSlot.match(fileName: file.lastPathComponent)
            let storedName = slot?.canonicalFileName ?? file.lastPathComponent
            let dest = dir.appendingPathComponent(storedName)
            try? fm.removeItem(at: dest)
            do {
                try fm.copyItem(at: file, to: dest)
                let size = ((try? fm.attributesOfItem(atPath: dest.path)[.size]) as? NSNumber)?.int64Value ?? 0
                let entry = FontPackEntry(
                    slot: slot,
                    customTargetPath: nil,
                    storedFileName: storedName,
                    originalFileName: file.lastPathComponent,
                    fileSize: size
                )
                pack.entries.removeAll { existing in
                    if let s = slot { return existing.slot == s }
                    return existing.storedFileName.lowercased() == storedName.lowercased()
                }
                pack.entries.append(entry)
            } catch {
                log("[Error] 写入字体方案失败：\(error.localizedDescription)")
            }
        }

        guard !pack.entries.isEmpty else {
            try? fm.removeItem(at: dir)
            return
        }

        packs.insert(pack, at: 0)
        savePacks()
        log("已创建字体方案「\(pack.name)」，包含 \(pack.entries.count) 个文件（已匹配 \(pack.coveredSlots.count)/4 个四件套槽位）")
        lastBanner = (false, "已导入「\(pack.name)」（\(pack.entries.count) 个字体）")
    }

    /// Save fonts generated by the built-in Workshop straight into a new FontPack.
    func saveGeneratedPack(name: String, files: [ToolFileResult]) -> FontPack? {
        guard !files.isEmpty else { return nil }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let packName = cleanName.isEmpty ? "工坊方案" : cleanName
        var pack = FontPack(name: packName)
        let dir = packDirectory(for: pack.id)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        for file in files {
            let slot = BuiltinFontSlot.match(fileName: file.fileName)
            let storedName = slot?.canonicalFileName ?? file.fileName
            let dest = dir.appendingPathComponent(storedName)
            try? fm.removeItem(at: dest)
            do {
                try fm.copyItem(at: file.url, to: dest)
                let size = ((try? fm.attributesOfItem(atPath: dest.path)[.size]) as? NSNumber)?.int64Value ?? file.size
                let entry = FontPackEntry(
                    slot: slot,
                    customTargetPath: nil,
                    storedFileName: storedName,
                    originalFileName: file.fileName,
                    fileSize: size
                )
                pack.entries.removeAll { existing in
                    if let s = slot { return existing.slot == s }
                    return existing.storedFileName.lowercased() == storedName.lowercased()
                }
                pack.entries.append(entry)
            } catch {
                log("[Error] 写入工坊成品失败：\(error.localizedDescription)")
            }
        }

        guard !pack.entries.isEmpty else {
            try? fm.removeItem(at: dir)
            return nil
        }
        packs.insert(pack, at: 0)
        savePacks()
        log("[工坊] 已存入新方案「\(pack.name)」（\(pack.coveredSlots.count)/4 个四件套槽位）")
        lastBanner = (false, "已存入方案「\(pack.name)」（\(pack.coveredSlots.count)/4）")
        return pack
    }

    func replaceOrAddFile(in packID: UUID, slot: BuiltinFontSlot?, customTargetPath: String?, from url: URL) {
        guard let idx = packs.firstIndex(where: { $0.id == packID }) else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let dir = packDirectory(for: packID)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let storedName = slot?.canonicalFileName ?? url.lastPathComponent
        let dest = dir.appendingPathComponent(storedName)
        try? fm.removeItem(at: dest)
        do {
            try fm.copyItem(at: url, to: dest)
            let size = ((try? fm.attributesOfItem(atPath: dest.path)[.size]) as? NSNumber)?.int64Value ?? 0
            let entry = FontPackEntry(
                slot: slot,
                customTargetPath: customTargetPath,
                storedFileName: storedName,
                originalFileName: url.lastPathComponent,
                fileSize: size
            )
            packs[idx].entries.removeAll { existing in
                if let s = slot { return existing.slot == s }
                return existing.storedFileName.lowercased() == storedName.lowercased()
            }
            packs[idx].entries.append(entry)
            packs[idx].updatedAt = Date()
            savePacks()
            log("方案「\(packs[idx].name)」已更新 \(entry.displayLabel)（\(FontInspector.formatBytes(size))）")
        } catch {
            log("[Error] 替换槽位文件失败：\(error.localizedDescription)")
            lastBanner = (true, error.localizedDescription)
        }
    }

    func removeEntry(_ entryID: UUID, from packID: UUID) {
        guard let idx = packs.firstIndex(where: { $0.id == packID }),
              let eIdx = packs[idx].entries.firstIndex(where: { $0.id == entryID }) else { return }
        let removed = packs[idx].entries.remove(at: eIdx)
        try? fm.removeItem(at: packDirectory(for: packID).appendingPathComponent(removed.storedFileName))
        packs[idx].updatedAt = Date()
        savePacks()
        log("已从「\(packs[idx].name)」移除 \(removed.displayLabel)")
    }

    func renamePack(_ packID: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = packs.firstIndex(where: { $0.id == packID }) else { return }
        packs[idx].name = trimmed
        packs[idx].updatedAt = Date()
        savePacks()
    }

    func deletePack(_ packID: UUID) {
        guard let idx = packs.firstIndex(where: { $0.id == packID }) else { return }
        let name = packs[idx].name
        packs.remove(at: idx)
        try? fm.removeItem(at: packDirectory(for: packID))
        if activePackID == packID { setActivePack(nil) }
        savePacks()
        log("已删除字体方案「\(name)」")
    }

    // MARK: - Custom Targets

    func addCustomTarget(name: String, path: String) -> String? {
        let cleanPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if let err = FontSafetyPolicy.validateTargetPath(cleanPath) {
            return err
        }
        if BuiltinFontSlot.allCases.contains(where: { $0.systemPath == cleanPath }) ||
            customTargets.contains(where: { $0.systemPath == cleanPath }) {
            return "该系统字体路径已存在"
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = CustomFontTarget(
            name: cleanName.isEmpty ? (cleanPath as NSString).lastPathComponent : cleanName,
            systemPath: cleanPath
        )
        customTargets.append(target)
        saveCustomTargets()
        log("已添加自定义目标：\(target.name) → \(target.systemPath)")
        return nil
    }

    func deleteCustomTarget(_ id: UUID) {
        customTargets.removeAll { $0.id == id }
        saveCustomTargets()
    }

    // MARK: - Inspection

    func inspect(entry: FontPackEntry, in pack: FontPack) -> FontInspectionReport {
        let url = fileURL(for: entry, in: pack)
        let origSize = entry.effectiveTargetPath.flatMap { systemOrBackupSize(for: $0) }
        return FontInspector.inspect(url: url, slot: entry.slot, systemOriginalSize: origSize)
    }

    func previewCTFont(for entry: FontPackEntry, in pack: FontPack, size: CGFloat) -> CTFont? {
        let url = fileURL(for: entry, in: pack)
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let first = descriptors.first else {
            return nil
        }
        return CTFontCreateWithFontDescriptor(first, size, nil)
    }

    // MARK: - Backup, Apply & Restore

    func backupSystemOriginal(targetPath: String) throws -> URL {
        let backupURL = originalBackupURL(for: targetPath)
        if fm.fileExists(atPath: backupURL.path) {
            return backupURL
        }
        let originalData = try FontBackendRegistry.shared.backend.readSystemFile(at: targetPath)
        guard !originalData.isEmpty else {
            throw FontBackendError.operationFailed("读取系统原版文件为空：\(targetPath)")
        }
        try fm.createDirectory(at: originalsDir, withIntermediateDirectories: true)
        try originalData.write(to: backupURL, options: .atomic)
        log("已自动备份原版：\((targetPath as NSString).lastPathComponent)（\(FontInspector.formatBytes(Int64(originalData.count)))）")
        return backupURL
    }

    func applyPack(_ pack: FontPack, selectedEntryIDs: Set<UUID>? = nil, clearCaches: Bool = false) async {
        guard !isBusy else { return }
        let backend = FontBackendRegistry.shared.backend
        let targets = pack.entries.filter { entry in
            guard entry.effectiveTargetPath != nil else { return false }
            if let selectedEntryIDs { return selectedEntryIDs.contains(entry.id) }
            return true
        }
        guard !targets.isEmpty else {
            lastBanner = (true, "方案里没有已绑定目标路径的字体文件")
            return
        }

        isBusy = true
        busyTitle = "准备应用「\(pack.name)」…"
        busyProgress = 0.05
        defer { isBusy = false }

        // Pre-validate & ensure original backups exist before entering the
        // background VFS write loop (backups are only read once when absent).
        var prepared: [(entry: FontPackEntry, targetPath: String, srcURL: URL, backupURL: URL)] = []
        var failedMessages: [String] = []
        var appliedCount = 0

        for entry in targets {
            guard let targetPath = entry.effectiveTargetPath else { continue }
            if let pathErr = FontSafetyPolicy.validateTargetPath(targetPath) {
                failedMessages.append("\(entry.displayLabel)：\(pathErr)")
                continue
            }
            let report = inspect(entry: entry, in: pack)
            if report.overallSeverity == .error {
                let firstErr = report.items.first(where: { $0.severity == .error })?.message ?? "体检未通过"
                failedMessages.append("\(entry.displayLabel)：\(firstErr)")
                log("[Block] 拦截 \(entry.displayLabel)：\(firstErr)")
                continue
            }
            do {
                let backupURL = try backupSystemOriginal(targetPath: targetPath)
                let srcURL = fileURL(for: entry, in: pack)
                prepared.append((entry, targetPath, srcURL, backupURL))
            } catch {
                failedMessages.append("\(entry.displayLabel)：\(error.localizedDescription)")
                log("[Error] 备份原版 \(entry.displayLabel) 失败：\(error.localizedDescription)")
            }
        }

        if let laraBackend = backend as? LaraFontBackend {
            guard laraBackend.isReady else {
                lastBanner = (true, FontBackendError.notReady.localizedDescription)
                return
            }
            let items = prepared
            let outcome: (appliedCount: Int, failures: [String], logs: [String]) = await withCheckedContinuation { cont in
                DispatchQueue.global(qos: .userInitiated).async {
                    var okCount = 0
                    var errs: [String] = []
                    var outLogs: [String] = []
                    var appliedSlots: [(targetPath: String, backupURL: URL, label: String)] = []
                    let fm = FileManager.default

                    for (index, item) in items.enumerated() {
                        let progress = Double(index) / Double(max(items.count, 1))
                        Task { @MainActor in
                            self.busyTitle = "正在应用 \(item.entry.displayLabel) (\(index + 1)/\(items.count))…"
                            self.busyProgress = progress
                        }
                        do {
                            let srcData = try Data(contentsOf: item.srcURL)
                            let origSize = ((try? fm.attributesOfItem(atPath: item.backupURL.path)[.size]) as? NSNumber)?.int64Value ?? Int64(srcData.count)
                            if Int64(srcData.count) > origSize {
                                throw FontBackendError.operationFailed("体积超出原版（\(FontInspector.formatBytes(Int64(srcData.count))) > \(FontInspector.formatBytes(origSize))）")
                            }
                            let beforeSize = LaraFontBackend.vfsFileSize(at: item.targetPath)
                            try LaraFontBackend.vfsOverwriteFile(at: item.targetPath, data: srcData)
                            let afterSize = LaraFontBackend.vfsFileSize(at: item.targetPath)
                            if let beforeSize, let afterSize, afterSize != beforeSize {
                                if let orig = try? Data(contentsOf: item.backupURL) {
                                    try? LaraFontBackend.vfsOverwriteFile(at: item.targetPath, data: orig)
                                }
                                throw FontBackendError.operationFailed("写入后目标大小变化（\(beforeSize) → \(afterSize)），已自动回滚原版")
                            }
                            okCount += 1
                            appliedSlots.append((item.targetPath, item.backupURL, item.entry.displayLabel))
                            outLogs.append("[OK] 已应用 \(item.entry.displayLabel) → \(item.targetPath)")
                        } catch {
                            errs.append("\(item.entry.displayLabel)：\(error.localizedDescription)")
                            outLogs.append("[Error] 应用 \(item.entry.displayLabel) 失败：\(error.localizedDescription)")
                        }
                    }

                    if !errs.isEmpty && !appliedSlots.isEmpty {
                        outLogs.append("[Rollback] 有槽位失败，回滚已应用的 \(appliedSlots.count) 个字体…")
                        for slot in appliedSlots.reversed() {
                            if let orig = try? Data(contentsOf: slot.backupURL) {
                                do {
                                    try LaraFontBackend.vfsOverwriteFile(at: slot.targetPath, data: orig)
                                    outLogs.append("[Rollback] 已恢复 \(slot.label)")
                                } catch {
                                    outLogs.append("[Rollback] 恢复 \(slot.label) 失败：\(error.localizedDescription)")
                                }
                            }
                        }
                        okCount = 0
                    }

                    cont.resume(returning: (okCount, errs, outLogs))
                }
            }
            for line in outcome.logs { log(line) }
            failedMessages.append(contentsOf: outcome.failures)
            appliedCount = outcome.appliedCount
        } else {
            var appliedSlots: [(targetPath: String, backupURL: URL, label: String)] = []
            for (index, item) in prepared.enumerated() {
                busyTitle = "正在应用 \(item.entry.displayLabel) (\(index + 1)/\(prepared.count))…"
                busyProgress = Double(index) / Double(max(prepared.count, 1))
                do {
                    let srcData = try Data(contentsOf: item.srcURL)
                    let origSize = ((try? fm.attributesOfItem(atPath: item.backupURL.path)[.size]) as? NSNumber)?.int64Value ?? Int64(srcData.count)
                    if Int64(srcData.count) > origSize {
                        throw FontBackendError.operationFailed("体积超出原版（\(FontInspector.formatBytes(Int64(srcData.count))) > \(FontInspector.formatBytes(origSize))）")
                    }
                    let beforeSize = backend.systemFileSize(at: item.targetPath)
                    try backend.overwriteSystemFile(at: item.targetPath, data: srcData)
                    let afterSize = backend.systemFileSize(at: item.targetPath)
                    if let beforeSize, let afterSize, afterSize != beforeSize {
                        if let orig = try? Data(contentsOf: item.backupURL) {
                            try? backend.overwriteSystemFile(at: item.targetPath, data: orig)
                        }
                        throw FontBackendError.operationFailed("写入后目标大小变化（\(beforeSize) → \(afterSize)），已自动回滚原版")
                    }
                    appliedCount += 1
                    appliedSlots.append((item.targetPath, item.backupURL, item.entry.displayLabel))
                    log("[OK] 已应用 \(item.entry.displayLabel) → \(item.targetPath)")
                } catch {
                    failedMessages.append("\(item.entry.displayLabel)：\(error.localizedDescription)")
                    log("[Error] 应用 \(item.entry.displayLabel) 失败：\(error.localizedDescription)")
                }
            }
            if !failedMessages.isEmpty && !appliedSlots.isEmpty {
                log("[Rollback] 有槽位失败，回滚已应用的 \(appliedSlots.count) 个字体…")
                for slot in appliedSlots.reversed() {
                    if let orig = try? Data(contentsOf: slot.backupURL) {
                        do {
                            try backend.overwriteSystemFile(at: slot.targetPath, data: orig)
                            log("[Rollback] 已恢复 \(slot.label)")
                        } catch {
                            log("[Rollback] 恢复 \(slot.label) 失败：\(error.localizedDescription)")
                        }
                    }
                }
                appliedCount = 0
            }
        }

        busyProgress = 0.92
        if appliedCount > 0 && clearCaches {
            do {
                let cleared = try backend.clearFontCaches { [weak self] line in
                    Task { @MainActor in self?.log(line) }
                }
                log("[Cache] 已清理缓存项：\(cleared)")
            } catch {
                log("[Warn] 清理缓存失败：\(error.localizedDescription)")
            }
        }

        busyProgress = 1.0
        if failedMessages.isEmpty {
            setActivePack(pack.id)
            lastBanner = (false, "已应用 \(appliedCount) 个字体，重载界面即可生效")
        } else if appliedCount > 0 {
            setActivePack(pack.id)
            lastBanner = (true, "成功 \(appliedCount) 个，失败 \(failedMessages.count) 个（详见日志）")
        } else {
            lastBanner = (true, failedMessages.first ?? "应用失败")
        }
    }

    func applySingleCustomFile(targetPath: String, sourceURL: URL) async {
        guard !isBusy else { return }
        if let err = FontSafetyPolicy.validateTargetPath(targetPath) {
            lastBanner = (true, err)
            return
        }
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer { if scoped { sourceURL.stopAccessingSecurityScopedResource() } }

        let report = FontInspector.inspect(url: sourceURL, slot: BuiltinFontSlot.allCases.first { $0.systemPath == targetPath }, systemOriginalSize: systemOrBackupSize(for: targetPath))
        if report.overallSeverity == .error {
            let msg = report.items.first(where: { $0.severity == .error })?.message ?? "文件校验失败"
            lastBanner = (true, msg)
            return
        }

        isBusy = true
        busyTitle = "正在覆写 \((targetPath as NSString).lastPathComponent)…"
        busyProgress = 0.3
        defer { isBusy = false }

        do {
            let data = try Data(contentsOf: sourceURL)
            _ = try backupSystemOriginal(targetPath: targetPath)
            try FontBackendRegistry.shared.backend.overwriteSystemFile(at: targetPath, data: data)
            busyProgress = 1.0
            log("[OK] 自定义路径覆写成功：\(targetPath)")
            lastBanner = (false, "覆写成功，重载界面生效")
        } catch {
            log("[Error] 覆写失败：\(error.localizedDescription)")
            lastBanner = (true, error.localizedDescription)
        }
    }

    func restoreOriginal(targetPath: String) async {
        guard !isBusy else { return }
        let backupURL = originalBackupURL(for: targetPath)
        guard let data = try? Data(contentsOf: backupURL), !data.isEmpty else {
            lastBanner = (true, "未找到该字体的原版备份")
            return
        }
        isBusy = true
        busyTitle = "正在恢复 \((targetPath as NSString).lastPathComponent)…"
        busyProgress = 0.4
        defer { isBusy = false }

        do {
            try FontBackendRegistry.shared.backend.overwriteSystemFile(at: targetPath, data: data)
            busyProgress = 1.0
            log("[OK] 已恢复原版：\(targetPath)")
            lastBanner = (false, "已恢复原版，重载界面生效")
        } catch {
            log("[Error] 恢复失败：\(error.localizedDescription)")
            lastBanner = (true, error.localizedDescription)
        }
    }

    func restoreAllOriginals() async {
        guard !isBusy else { return }
        let allPaths = BuiltinFontSlot.allCases.map(\.systemPath) + customTargets.map(\.systemPath)
        let backedUp = allPaths.filter { hasOriginalBackup(for: $0) }
        guard !backedUp.isEmpty else {
            lastBanner = (true, "暂无已备份的原版字体")
            return
        }

        isBusy = true
        busyTitle = "正在一键恢复原版…"
        busyProgress = 0.1
        defer { isBusy = false }

        var okCount = 0
        var failCount = 0
        for (idx, path) in backedUp.enumerated() {
            busyProgress = Double(idx) / Double(max(backedUp.count, 1))
            if let data = try? Data(contentsOf: originalBackupURL(for: path)), !data.isEmpty {
                do {
                    try FontBackendRegistry.shared.backend.overwriteSystemFile(at: path, data: data)
                    okCount += 1
                    log("[OK] 已恢复原版：\((path as NSString).lastPathComponent)")
                } catch {
                    failCount += 1
                    log("[Error] 恢复 \((path as NSString).lastPathComponent) 失败：\(error.localizedDescription)")
                }
            }
        }
        if okCount > 0 {
            setActivePack(nil)
        }
        busyProgress = 1.0
        lastBanner = failCount == 0
            ? (false, "已恢复全部 \(okCount) 个原版字体")
            : (true, "已恢复 \(okCount) 个，失败 \(failCount) 个（详见日志）")
    }

    func flushCachesOnly() async {
        guard !isBusy else { return }
        isBusy = true
        busyTitle = "正在清理字体与主屏缓存…"
        busyProgress = 0.5
        defer { isBusy = false }
        do {
            let count = try FontBackendRegistry.shared.backend.clearFontCaches { [weak self] line in
                Task { @MainActor in self?.log(line) }
            }
            lastBanner = (false, "缓存清理完成（处理 \(count) 项）")
        } catch {
            log("[Error] 缓存清理失败：\(error.localizedDescription)")
            lastBanner = (true, error.localizedDescription)
        }
    }

    func requestReloadUI() {
        do {
            try FontBackendRegistry.shared.backend.requestUIReload { [weak self] line in
                self?.log(line)
            }
        } catch {
            log("[Error] 重载界面失败：\(error.localizedDescription)")
            lastBanner = (true, error.localizedDescription)
        }
    }
}
