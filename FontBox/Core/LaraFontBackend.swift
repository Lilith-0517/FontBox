//
//  LaraFontBackend.swift
//  FontBox
//
//  Real FontBackendProtocol implementation on top of the vendored
//  Eld3rly/lara-f2 v2.0.4-build124 core (Vendor/lara-core).
//
//  Font overwrite is VFS-only: ANE exploit + vfs_init + vfs_overwritefile.
//  Sandbox escape runs lazily, once, only when clearing the SpringBoard
//  label caches — those live outside the sandbox and VFS has no unlink,
//  so plain FileManager deletion needs the escape first (issue #2).
//

import Foundation
import SwiftUI
import UIKit

enum FontBoxLifecycleEvent: Int { case inactive = 0, background = 1, active = 2 }

private final class LogSink {
    static let shared = LogSink()
    private let lock = NSLock()
    private var handler: ((String) -> Void)?
    func set(_ handler: ((String) -> Void)?) {
        lock.lock(); self.handler = handler; lock.unlock()
    }
    func emit(_ line: String) {
        lock.lock(); let h = handler; lock.unlock()
        h?(line)
    }
}

@MainActor
final class LaraFontBackend: FontBackendProtocol {
    static let shared = LaraFontBackend()

    let displayName = "lara-f2 VFS 后端（Eld3rly v2.0.4-build124）"

    private(set) var exploitReady = false
    private(set) var vfsReady = false
    private var carrierSuspended = false
    private var sbxEscaped = false
    private var initializing = false
    private var lastLifecycleRaw = -1
    private let sceneResume = SceneResume()
    private let cleanupQueue = DispatchQueue(label: "com.lilith.fontbox.carrier-cleanup")

    var isReady: Bool { exploitReady && vfsReady && !carrierSuspended }

    var statusSummary: String {
        if initializing { return "后端初始化中…" }
        if isReady { return "VFS 已就绪，可以应用字体" }
        if carrierSuspended { return "carrier 已挂起（退后台保护），回前台自动恢复" }
        if exploitReady { return "exploit 已就绪，VFS 未就绪" }
        return "后端未初始化，点「初始化后端」开始（需联网拉取签名 offsets）"
    }

    // MARK: - Initialize (profile -> ds_run -> vfs_init, VFS-only)

    func initialize(log: @escaping (String) -> Void) async throws {
        if isReady {
            log("[backend] 已就绪，跳过初始化")
            return
        }
        if initializing {
            throw FontBackendError.operationFailed("后端正在初始化，请等它跑完")
        }
        initializing = true
        defer { initializing = false }

        LogSink.shared.set { line in
            Task { @MainActor in log(line) }
        }
        defer { LogSink.shared.set(nil) }

        let wasSuspended = carrierSuspended
        let result: Result<Void, Error> = await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                cont.resume(returning: Self.runInitialize(log: log, wasSuspended: wasSuspended))
            }
        }
        switch result {
        case .success:
            exploitReady = ds_is_ready()
            vfsReady = vfs_isready()
            carrierSuspended = false
            log("[backend] 初始化完成：exploit=\(exploitReady) vfs=\(vfsReady)")
        case .failure(let error):
            exploitReady = ds_is_ready()
            vfsReady = vfs_isready()
            throw error
        }
    }

    private nonisolated static func runInitialize(
        log: @escaping (String) -> Void, wasSuspended: Bool
    ) -> Result<Void, Error> {
        func emit(_ s: String) { Task { @MainActor in log(s) } }

        // Carrier was suspended for backgrounding: try to resume it first,
        // exactly like lara does on scene-active. Only fall through to a
        // full teardown + re-run if resume fails.
        if wasSuspended && ds_is_ready() {
            emit("[backend] 尝试恢复挂起的 carrier…")
            ds_clear_carrier_suspension()
            let r = ds_resume_carrier()
            if r == 0 && ds_is_ready() {
                if vfs_isready() { return .success(()) }
                emit("[backend] carrier 已恢复，重新初始化 VFS…")
                if vfs_init() == 0 && vfs_isready() { return .success(()) }
            }
            emit("[backend] carrier 恢复失败（r=\(r)），拆除后完整重跑")
            ds_fini()
        }

        emit("[backend] 拉取签名 offsets profile（首次需联网）…")
        let profileOK = RemoteProfileUpdater.shared.ensureProfileForStartup()
        let machine = lara_profile_current_machine().map { String(cString: $0) } ?? "?"
        let build = lara_profile_current_build().map { String(cString: $0) } ?? "?"
        guard profileOK, lara_profile_init(nil, nil) else {
            let reason = lara_profile_last_error().map { String(cString: $0) } ?? "unknown"
            return .failure(FontBackendError.operationFailed(
                "offsets profile 不可用（\(machine) / \(build)：\(reason)）。检查网络后重试；若系统刚升级，可能要等上游发布新 profile。"))
        }
        emit("[backend] profile 就绪：\(machine) / \(build)")

        ds_set_log_callback { cstr in
            guard let cstr else { return }
            LogSink.shared.emit(String(cString: cstr))
        }
        vfs_setlogcallback { cstr in
            guard let cstr else { return }
            LogSink.shared.emit(String(cString: cstr))
        }

        emit("[backend] 运行 exploit（ds_run）…")
        let watchdog = DispatchWorkItem { ds_request_cancel() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 180, execute: watchdog)
        let dsResult = ds_run()
        watchdog.cancel()
        guard dsResult == 0, ds_is_ready() else {
            return .failure(FontBackendError.operationFailed(
                "exploit 未就绪（ds_run=\(dsResult)）。重启手机后重试成功率最高；日志里有细节。"))
        }
        emit("[backend] exploit 就绪，初始化 VFS（不跑沙盒逃逸）…")
        let vfsResult = vfs_init()
        guard vfsResult == 0, vfs_isready() else {
            return .failure(FontBackendError.operationFailed(
                "VFS 初始化失败（vfs_init=\(vfsResult)）。重启手机后重试。"))
        }
        return .success(())
    }

    // MARK: - File access

    func readSystemFile(at path: String) throws -> Data {
        if isReady, let size = systemFileSize(at: path), size > 0 {
            var data = Data()
            data.reserveCapacity(Int(size))
            var offset: Int64 = 0
            let chunk: Int64 = 1 << 20
            while offset < size {
                let want = min(chunk, size - offset)
                var buf = [UInt8](repeating: 0, count: Int(want))
                let got = path.withCString { vfs_read($0, &buf, Int(want), offset) }
                guard got > 0 else { break }
                data.append(buf, count: Int(got))
                offset += got
                if got < want { break }
            }
            if Int64(data.count) == size { return data }
        }
        // System fonts are world-readable; plain read also covers backup
        // before the backend is initialized.
        return try Data(contentsOf: URL(fileURLWithPath: path))
    }

    func systemFileSize(at path: String) -> Int64? {
        if isReady {
            let size = path.withCString { vfs_filesize($0) }
            if size > 0 { return size }
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        return (attrs?[.size] as? NSNumber)?.int64Value
    }

    func overwriteSystemFile(at path: String, data: Data) throws {
        guard isReady else { throw FontBackendError.notReady }
        try Self.vfsOverwriteFile(at: path, data: data)
    }

    nonisolated static func vfsFileSize(at path: String) -> Int64? {
        let size = path.withCString { vfs_filesize($0) }
        return size > 0 ? size : nil
    }

    nonisolated static func vfsOverwriteFile(at path: String, data: Data) throws {
        if let problem = FontSafetyPolicy.validateTargetPath(path) {
            throw FontBackendError.operationFailed(problem)
        }
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("fontbox-\(UUID().uuidString)-\(URL(fileURLWithPath: path).lastPathComponent)")
        try data.write(to: tmp, options: .atomic)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let r = path.withCString { dst in
            tmp.path.withCString { src in vfs_overwritefile(dst, src) }
        }
        guard r == 0 else {
            throw FontBackendError.operationFailed("vfs_overwritefile 失败（r=\(r)）：\(path)")
        }
    }

    // MARK: - Cache clear + respring

    func clearFontCaches(log: @escaping (String) -> Void) throws -> Int {
        // iOS 27 (T8150 / MTE) panics with Kernel tag check fault when mixing
        // VFS font writes and lazy sbx_escape(0) in the same apply flow (#3).
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 {
            log("[cache] iOS 27 已跳过自动清缓存（不运行 sbx_escape、不删 MappedImageCache、不调用 lara_flush_font_caches），避免触发 Kernel tag check fault；注销重载即可生效")
            return 0
        }
        guard exploitReady else {
            log("[cache] 后端未初始化，无法清理主屏标签缓存")
            throw FontBackendError.notReady
        }
        // The label caches sit outside the sandbox and VFS has no unlink,
        // so escape once before touching them. sbx_escape(0) resolves our
        // own proc internally and is itself once-guarded; 0 = success.
        if !sbxEscaped {
            LogSink.shared.set { line in
                Task { @MainActor in log(line) }
            }
            sbx_setlogcallback { cstr in
                guard let cstr else { return }
                LogSink.shared.emit(String(cString: cstr))
            }
            log("[cache] 沙盒逃逸（清主屏标签缓存需要）…")
            let r = sbx_escape(0)
            LogSink.shared.set(nil)
            guard r == 0 else {
                log("[cache] 沙盒逃逸失败（sbx_escape=\(r)），主屏标签缓存未清理")
                throw FontBackendError.operationFailed(
                    "沙盒逃逸失败（sbx_escape=\(r)），主屏应用名缓存没清掉。重启手机后重新初始化再试。")
            }
            sbxEscaped = true
            log("[cache] 沙盒逃逸完成")
        }

        let base = "/var/mobile/Library/Caches/MappedImageCache"
        let prefixes = [
            "com.apple.springboard-ContentCache_",
            "com.apple.springboard-LegibilityCache_",
            "PosterLegibilityKit-",
        ]
        func matchingDirs() throws -> [String] {
            let items = try FileManager.default.contentsOfDirectory(atPath: base)
            return items.filter { name in prefixes.contains { name.hasPrefix($0) } }
        }
        let before: [String]
        do {
            before = try matchingDirs()
        } catch {
            log("[cache] 读取 \(base) 失败：\(error.localizedDescription)")
            throw FontBackendError.operationFailed(
                "读不到主屏缓存目录：\(error.localizedDescription)")
        }
        log("[cache] 找到 \(before.count) 个主屏标签缓存目录")
        var removed = 0
        var failures: [String] = []
        for name in before {
            do {
                try FileManager.default.removeItem(atPath: "\(base)/\(name)")
                removed += 1
                log("[cache] 已删除 \(name)")
            } catch {
                failures.append(name)
                log("[cache] 删除 \(name) 失败：\(error.localizedDescription)")
            }
        }
        // Kills fontd/fontservicesd/fontd2 so they reload the new fonts;
        // its own label-cache pass now also works post-escape.
        lara_flush_font_caches()
        let remaining = (try? matchingDirs().count) ?? -1
        log("[cache] MappedImageCache 删除 \(removed)/\(before.count) 个目录，剩余 \(remaining < 0 ? "未知" : "\(remaining)") 个，已通知 fontd 重载")
        if !failures.isEmpty || remaining > 0 {
            throw FontBackendError.operationFailed(
                "主屏标签缓存没清干净：删除 \(removed)/\(before.count)，剩余 \(remaining) 个（\(failures.joined(separator: "、"))）。注销后主屏应用名可能仍是旧字体。")
        }
        return removed
    }

    func requestUIReload(log: @escaping (String) -> Void) throws {
        guard exploitReady else { throw FontBackendError.notReady }
        log("[respring] 挂起 carrier 后注销 SpringBoard…")
        suspendCarrierAndWait()
        exploitReady = ds_is_ready()
        vfsReady = vfs_isready()
        presentRespringOverlay()
    }

    private func presentRespringOverlay() {
        guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController
                ?? scene.windows.first?.rootViewController
        else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let host = UIHostingController(rootView: respringview())
        host.modalPresentationStyle = .fullScreen
        top.present(host, animated: false)
        // Mirror lara: the WebKit memory-pressure overlay triggers the
        // respring; dismiss after ~2s if SpringBoard hasn't gone yet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            host.dismiss(animated: false)
        }
    }

    // MARK: - Lifecycle (suspend / resume carrier, deduped)

    func handleLifecycle(_ event: FontBoxLifecycleEvent) {
        guard lastLifecycleRaw != event.rawValue else { return }
        lastLifecycleRaw = event.rawValue
        switch event {
        case .inactive, .background:
            guard exploitReady, !carrierSuspended else { return }
            carrierSuspended = true
            sceneResume.invalidate(suspended: true)
            var bgTask = UIBackgroundTaskIdentifier.invalid
            bgTask = UIApplication.shared.beginBackgroundTask(withName: "fontbox-carrier-suspend") {
                if bgTask != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTask)
                    bgTask = .invalid
                }
            }
            cleanupQueue.async {
                ds_suspend_carrier()
                DispatchQueue.main.async {
                    if bgTask != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTask)
                        bgTask = .invalid
                    }
                }
            }
        case .active:
            guard exploitReady, carrierSuspended else { return }
            ds_clear_carrier_suspension()
            // One suspension grants one resume; stale results are discarded.
            sceneResume.start(on: cleanupQueue, operation: {
                ds_resume_carrier()
            }, finish: { [weak self] r in
                guard let self else { return }
                if r == 0 && ds_is_ready() {
                    self.carrierSuspended = false
                    self.vfsReady = vfs_isready()
                }
                // On failure carrierSuspended stays true; the next
                // initialize() retries resume, then full re-run.
            })
        }
    }

    func terminateForLifecycle() {
        guard exploitReady || initializing else { return }
        ds_request_cancel()
        let sem = DispatchSemaphore(value: 0)
        cleanupQueue.async {
            ds_fini()
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 3)
        exploitReady = false
        vfsReady = false
        carrierSuspended = false
    }

    private func suspendCarrierAndWait() {
        guard exploitReady, !carrierSuspended else { return }
        carrierSuspended = true
        sceneResume.invalidate(suspended: true)
        let sem = DispatchSemaphore(value: 0)
        cleanupQueue.async {
            ds_suspend_carrier()
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 10)
    }
}
