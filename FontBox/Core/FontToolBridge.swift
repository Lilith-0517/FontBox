//
//  FontToolBridge.swift
//  FontBox
//
//  Offline WKWebView bridge hosting the bundled huami1314/iFont engine
//  and Lilith-0517/ios27-font-guide binary font tools. Zero network usage.
//

import Foundation
import CoreText
import CoreGraphics
import WebKit

enum IFontWeightMode: String, CaseIterable, Identifiable {
    case single = "single"
    case dual = "dual"
    case triple = "triple"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .single: return "全局统配"
        case .dual: return "粗细分离"
        case .triple: return "三阶层次"
        }
    }
}

enum IFontCompatLayer: String, CaseIterable, Identifiable {
    case ios18 = "ios18"
    case ios9 = "ios9"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ios18: return "iOS 18–27"
        case .ios9: return "iOS 9–17"
        }
    }
}

enum IFontOutputFormat: String, CaseIterable, Identifiable {
    case ttc = "ttc"
    case ttf = "ttf"
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum PingFangAlignMode: String, CaseIterable, Identifiable {
    case cn = "cn"
    case tw = "tw"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cn: return "大陆偏左下"
        case .tw: return "居中"
        }
    }
}

enum PingFangWidthMode: String, CaseIterable, Identifiable {
    case orig = "orig"
    case mid = "mid"
    case narrow = "narrow"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .orig: return "原宽"
        case .mid: return "适中"
        case .narrow: return "紧凑"
        }
    }
}

struct PingFangInspectInfo {
    let format: String
    let numFonts: Int
    let uniqueOutlines: Int
    let upm: Int
    let numGlyphs: Int
    let punctFound: Int
    let isGlyf: Bool
}

struct ToolFileResult {
    let fileName: String
    let url: URL
    let size: Int64
}

enum FontToolError: LocalizedError {
    case missingBridge
    case jsFailure(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingBridge: return "内置字体工具引擎文件缺失"
        case .jsFailure(let msg): return msg
        case .invalidResponse: return "字体工具引擎返回数据异常"
        }
    }
}

@MainActor
final class FontToolBridge: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let shared = FontToolBridge()

    private var webView: WKWebView?
    private var readyContinuations: [CheckedContinuation<Void, Error>] = []
    private var isReady = false
    private var logHandler: ((String) -> Void)?

    private let ioChunkBytes = 1_500_000 // ~1.5 MB per base64 slice

    private override init() {
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "fbLog", let text = message.body as? String {
            logHandler?(text)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isReady = true
        let conts = readyContinuations
        readyContinuations.removeAll()
        conts.forEach { $0.resume() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let conts = readyContinuations
        readyContinuations.removeAll()
        conts.forEach { $0.resume(throwing: error) }
    }

    private func ensureReady() async throws -> WKWebView {
        if isReady, let webView { return webView }
        if let webView {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                if isReady {
                    cont.resume()
                } else {
                    readyContinuations.append(cont)
                }
            }
            return webView
        }
        guard let url = Bundle.main.url(forResource: "bridge", withExtension: "html", subdirectory: "FontTools")
                ?? Bundle.main.url(forResource: "bridge", withExtension: "html") else {
            throw FontToolError.missingBridge
        }
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "fbLog")
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = self
        self.webView = wv

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            readyContinuations.append(cont)
            wv.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return wv
    }

    private func eval(_ script: String, args: [String: Any] = [:]) async throws -> Any? {
        let wv = try await ensureReady()
        let result: Any?
        do {
            result = try await wv.callAsyncJavaScript(script, arguments: args, in: nil, contentWorld: .page)
        } catch {
            throw FontToolError.jsFailure(error.localizedDescription)
        }
        if let dict = result as? [String: Any], let errMsg = dict["__fbError"] as? String {
            let stack = dict["__fbStack"] as? String ?? ""
            let detail = stack.isEmpty ? errMsg : "\(errMsg) [\(stack)]"
            throw FontToolError.jsFailure(detail)
        }
        return result
    }

    private func uploadFile(_ url: URL, id: String) async throws {
        let data = try Data(contentsOf: url)
        _ = try await eval("return window.FB.inCreate(id);", args: ["id": id])
        var offset = 0
        while offset < data.count {
            let end = min(data.count, offset + ioChunkBytes)
            let b64 = data.subdata(in: offset..<end).base64EncodedString()
            _ = try await eval("return window.FB.inAppend(id, b64);", args: ["id": id, "b64": b64])
            offset = end
        }
    }

    private func freeInput(_ id: String) async {
        _ = try? await eval("return window.FB.inFree(id);", args: ["id": id])
    }

    private func downloadOutput(id: String, length: Int, fileName: String) async throws -> ToolFileResult {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fontbox-tools", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let outURL = dir.appendingPathComponent("\(UUID().uuidString)-\(fileName)")
        FileManager.default.createFile(atPath: outURL.path, contents: nil)
        let fh = try FileHandle(forWritingTo: outURL)
        defer { try? fh.close() }

        var offset = 0
        while offset < length {
            let want = min(ioChunkBytes, length - offset)
            let res = try await eval("return window.FB.outChunk(id, off, len);", args: ["id": id, "off": offset, "len": want])
            guard let b64 = res as? String, let chunk = Data(base64Encoded: b64) else {
                throw FontToolError.invalidResponse
            }
            try fh.write(contentsOf: chunk)
            offset += want
        }
        _ = try? await eval("return window.FB.outFree(id);", args: ["id": id])
        return ToolFileResult(fileName: fileName, url: outURL, size: Int64(length))
    }

    // MARK: - iFont Engine (ifont.sign.lc)

    func convertWithIFont(
        sources: [(name: String, url: URL)],
        mode: IFontWeightMode,
        compatLayer: IFontCompatLayer,
        outputFormat: IFontOutputFormat,
        outputTemplate: String,
        weightOffset: Int,
        sizeOffset: Int,
        lineHeightOffset: Int,
        log: @escaping (String) -> Void
    ) async throws -> [ToolFileResult] {
        logHandler = log
        defer { logHandler = nil }

        var items: [[String: String]] = []
        var uploadedIDs: [String] = []
        for (idx, src) in sources.enumerated() {
            let id = "ifont_\(idx)_\(UUID().uuidString.prefix(6))"
            log("[iFont] 载入 \(src.name)…")
            try await uploadFile(src.url, id: id)
            uploadedIDs.append(id)
            items.append(["id": id, "name": src.name])
        }

        let opts: [String: Any] = [
            "mode": mode.rawValue,
            "compatLayer": compatLayer.rawValue,
            "outputFormat": outputFormat.rawValue,
            "outputTemplate": outputTemplate.isEmpty ? "${fontName}UI" : outputTemplate,
            "weightOffset": weightOffset,
            "sizeOffset": sizeOffset,
            "lineHeightOffset": lineHeightOffset,
        ]
        let rawResult: Any?
        do {
            rawResult = try await eval("return window.FB.ifontConvert(items, opts);", args: ["items": items, "opts": opts])
        } catch {
            for id in uploadedIDs { await freeInput(id) }
            throw error
        }
        for id in uploadedIDs { await freeInput(id) }
        guard let dict = rawResult as? [String: Any],
              let files = dict["files"] as? [[String: Any]] else {
            throw FontToolError.invalidResponse
        }

        var results: [ToolFileResult] = []
        for f in files {
            guard let id = f["id"] as? String,
                  let name = f["name"] as? String,
                  let len = (f["length"] as? NSNumber)?.intValue else { continue }
            results.append(try await downloadOutput(id: id, length: len, fileName: name))
        }
        return results
    }

    // MARK: - ios27-font-guide Tools

    func inspectPingFang(url: URL) async throws -> PingFangInspectInfo {
        let id = "pf_in_\(UUID().uuidString.prefix(6))"
        try await uploadFile(url, id: id)
        let raw: Any?
        do {
            raw = try await eval("return window.FB.inspectPingFang(id);", args: ["id": id])
        } catch {
            await freeInput(id)
            throw error
        }
        await freeInput(id)
        guard let d = raw as? [String: Any] else {
            throw FontToolError.invalidResponse
        }
        return PingFangInspectInfo(
            format: d["format"] as? String ?? "?",
            numFonts: (d["numFonts"] as? NSNumber)?.intValue ?? 0,
            uniqueOutlines: (d["uniqueOutlines"] as? NSNumber)?.intValue ?? 0,
            upm: (d["upm"] as? NSNumber)?.intValue ?? 0,
            numGlyphs: (d["numGlyphs"] as? NSNumber)?.intValue ?? 0,
            punctFound: (d["punctFound"] as? NSNumber)?.intValue ?? 0,
            isGlyf: d["isGlyf"] as? Bool ?? false
        )
    }

    func processPingFang(
        url: URL,
        scaleUPM: Bool,
        alignMode: PingFangAlignMode,
        widthMode: PingFangWidthMode,
        log: @escaping (String) -> Void
    ) async throws -> ToolFileResult {
        logHandler = log
        defer { logHandler = nil }
        let id = "pf_\(UUID().uuidString.prefix(6))"
        try await uploadFile(url, id: id)
        let opts: [String: Any] = [
            "scaleUPM": scaleUPM,
            "alignMode": alignMode.rawValue,
            "widthMode": widthMode.rawValue,
        ]
        let raw: Any?
        do {
            raw = try await eval("return window.FB.processPingFang(id, opts);", args: ["id": id, "opts": opts])
        } catch {
            await freeInput(id)
            throw error
        }
        await freeInput(id)
        guard let d = raw as? [String: Any],
              let outId = d["id"] as? String,
              let len = (d["length"] as? NSNumber)?.intValue else {
            throw FontToolError.invalidResponse
        }
        return try await downloadOutput(id: outId, length: len, fileName: "PingFangUI.ttc")
    }

    func generateSFUI(sourceURL: URL, log: @escaping (String) -> Void) async throws -> ToolFileResult {
        logHandler = log
        defer { logHandler = nil }
        // Extract only the ~220 Latin/ASCII/symbol glyphs natively via CoreText
        // so large 30-100 MB CJK fonts never blow up WKWebView heap memory.
        let spec = try Self.extractSFUIGlyphsViaCoreText(sourceURL: sourceURL)
        guard let d = try await eval("return window.FB.buildSFUIFromGlyphs(spec);", args: ["spec": spec]) as? [String: Any],
              let outId = d["id"] as? String,
              let len = (d["length"] as? NSNumber)?.intValue else {
            throw FontToolError.invalidResponse
        }
        return try await downloadOutput(id: outId, length: len, fileName: "SFUI.ttf")
    }

    private nonisolated static let sfuiTargetCodePoints: [Int] = {
        var set = Set<Int>()
        for c in 0x0020...0x007E { set.insert(c) }
        for c in 0x00A0...0x00FF { set.insert(c) }
        let extra = "–—‘’‚“”„•…·†‡‰‹›€™−×÷±≈≠≤≥∞√°′″℃℉¥€£¢₹₩←→↑↓↔✓✗★☆♡♥●○■□▲△"
        for scalar in extra.unicodeScalars where scalar.value <= 0xFFFF {
            set.insert(Int(scalar.value))
        }
        return set.sorted()
    }()

    private nonisolated static func detectIsCFF(url: URL) -> Bool {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? fh.close() }
        guard let header = try? fh.read(upToCount: 16), header.count >= 12 else { return false }
        let sig = header.withUnsafeBytes { raw -> UInt32 in
            raw.loadUnaligned(fromByteOffset: 0, as: UInt32.self).bigEndian
        }
        if sig == 0x4F54544F { return true } // 'OTTO'
        if sig == 0x74746366 { // 'ttcf'
            let firstOff = header.withUnsafeBytes { raw -> UInt32 in
                raw.loadUnaligned(fromByteOffset: 12, as: UInt32.self).bigEndian
            }
            if (try? fh.seek(toOffset: UInt64(firstOff))) != nil,
               let sub = try? fh.read(upToCount: 4), sub.count == 4 {
                let subSig = sub.withUnsafeBytes { raw -> UInt32 in
                    raw.loadUnaligned(fromByteOffset: 0, as: UInt32.self).bigEndian
                }
                return subSig == 0x4F54544F
            }
        }
        return false
    }

    private nonisolated static func extractSFUIGlyphsViaCoreText(sourceURL: URL) throws -> [String: Any] {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(sourceURL as CFURL) as? [CTFontDescriptor],
              let first = descriptors.first else {
            throw FontToolError.jsFailure("CoreText 无法解析字体文件：\(sourceURL.lastPathComponent)")
        }
        let isCFF = detectIsCFF(url: sourceURL)
        // Instantiate at native UPM so coordinates stay in exact font design units.
        let probeFont = CTFontCreateWithFontDescriptor(first, 1000, nil)
        let unitsPerEm = Double(CTFontGetUnitsPerEm(probeFont))
        guard unitsPerEm > 0 else {
            throw FontToolError.jsFailure("源字体 UPM 无效")
        }
        let ctFont = CTFontCreateWithFontDescriptor(first, CGFloat(unitsPerEm), nil)
        let fam = (CTFontCopyFamilyName(ctFont) as String?) ?? sourceURL.deletingPathExtension().lastPathComponent
        let asc = Double(CTFontGetAscent(ctFont))
        let desc = -Double(CTFontGetDescent(ctFont))
        let leading = Double(CTFontGetLeading(ctFont))
        let xH = Double(CTFontGetXHeight(ctFont))
        let capH = Double(CTFontGetCapHeight(ctFont))

        var glyphOrder: [CGGlyph] = []
        var glyphToCPs: [CGGlyph: [Int]] = [:]
        var glyphAdvances: [CGGlyph: Double] = [:]

        for cp in sfuiTargetCodePoints {
            var ch = UniChar(cp)
            var gid: CGGlyph = 0
            guard CTFontGetGlyphsForCharacters(ctFont, &ch, &gid, 1), gid != 0 else { continue }
            if glyphToCPs[gid] == nil {
                glyphOrder.append(gid)
                glyphToCPs[gid] = [cp]
                var adv = CGSize.zero
                CTFontGetAdvancesForGlyphs(ctFont, .horizontal, &gid, &adv, 1)
                glyphAdvances[gid] = Double(adv.width)
            } else {
                glyphToCPs[gid]?.append(cp)
            }
        }

        var glyphPayloads: [[String: Any]] = []
        glyphPayloads.reserveCapacity(glyphOrder.count)
        for gid in glyphOrder {
            var cmds: [[String: Any]] = []
            if let path = CTFontCreatePathForGlyph(ctFont, gid, nil) {
                path.applyWithBlock { elementPtr in
                    let el = elementPtr.pointee
                    switch el.type {
                    case .moveToPoint:
                        let p = el.points[0]
                        cmds.append(["type": "M", "x": Double(p.x), "y": Double(p.y)])
                    case .addLineToPoint:
                        let p = el.points[0]
                        cmds.append(["type": "L", "x": Double(p.x), "y": Double(p.y)])
                    case .addQuadCurveToPoint:
                        let c = el.points[0], p = el.points[1]
                        cmds.append(["type": "Q", "x1": Double(c.x), "y1": Double(c.y), "x": Double(p.x), "y": Double(p.y)])
                    case .addCurveToPoint:
                        let c1 = el.points[0], c2 = el.points[1], p = el.points[2]
                        cmds.append([
                            "type": "C",
                            "x1": Double(c1.x), "y1": Double(c1.y),
                            "x2": Double(c2.x), "y2": Double(c2.y),
                            "x": Double(p.x), "y": Double(p.y),
                        ])
                    case .closeSubpath:
                        cmds.append(["type": "Z"])
                    @unknown default:
                        break
                    }
                }
            }
            glyphPayloads.append([
                "cps": glyphToCPs[gid] ?? [],
                "aw": glyphAdvances[gid] ?? 0,
                "cmds": cmds,
            ])
        }

        return [
            "fam": fam,
            "isCFF": isCFF,
            "srcUPM": unitsPerEm,
            "ascender": asc,
            "descender": desc,
            "lineGap": leading,
            "xHeight": xH,
            "capHeight": capH,
            "glyphs": glyphPayloads,
        ]
    }

    func patchADTNumeric(appleURL: URL, sfuiURL: URL, log: @escaping (String) -> Void) async throws -> ToolFileResult {
        logHandler = log
        defer { logHandler = nil }
        let aId = "adt_a_\(UUID().uuidString.prefix(6))"
        let sId = "adt_s_\(UUID().uuidString.prefix(6))"
        try await uploadFile(appleURL, id: aId)
        try await uploadFile(sfuiURL, id: sId)
        defer { Task { await self.freeInput(aId); await self.freeInput(sId) } }
        guard let d = try await eval("return window.FB.patchADT(aId, sId);", args: ["aId": aId, "sId": sId]) as? [String: Any],
              let outId = d["id"] as? String,
              let len = (d["length"] as? NSNumber)?.intValue else {
            throw FontToolError.invalidResponse
        }
        return try await downloadOutput(id: outId, length: len, fileName: "ADTNumeric.ttc")
    }

    func patchStatusBar(appleURL: URL, sfuiURL: URL, log: @escaping (String) -> Void) async throws -> ToolFileResult {
        logHandler = log
        defer { logHandler = nil }
        let aId = "bat_a_\(UUID().uuidString.prefix(6))"
        let sId = "bat_s_\(UUID().uuidString.prefix(6))"
        try await uploadFile(appleURL, id: aId)
        try await uploadFile(sfuiURL, id: sId)
        defer { Task { await self.freeInput(aId); await self.freeInput(sId) } }
        guard let d = try await eval("return window.FB.patchStatusBar(aId, sId);", args: ["aId": aId, "sId": sId]) as? [String: Any],
              let outId = d["id"] as? String,
              let len = (d["length"] as? NSNumber)?.intValue else {
            throw FontToolError.invalidResponse
        }
        return try await downloadOutput(id: outId, length: len, fileName: "SFProRoundedStatusBar.ttf")
    }
}

