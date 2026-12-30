//
//  WorkshopView.swift
//  FontBox
//
//  Built-in offline font workshop integrating:
//  - huami1314/iFont (ifont.sign.lc) TTC/TTF converter & metrics adjuster
//  - Lilith-0517/ios27-font-guide PingFang/SFUI/ADTNumeric/StatusBar tools
//

import SwiftUI
import UniformTypeIdentifiers

private enum WorkshopMode: String, CaseIterable, Identifiable {
    case auto = "一键四件套"
    case tools = "分步工具"
    var id: String { rawValue }
}

private enum WorkshopTool: String, CaseIterable, Identifiable {
    case ifont = "iFont"
    case pingfang = "中文修复"
    case sfui = "英数"
    case adt = "锁屏"
    case battery = "电池"
    var id: String { rawValue }
}

private enum PickerTarget: Equatable {
    case autoSources
    case ifontSources
    case pingfangInput
    case sfuiInput
    case adtApple
    case adtSFUI
    case batteryApple
    case batterySFUI
}

struct WorkshopView: View {
    @EnvironmentObject private var store: FontPackStore

    @State private var mode: WorkshopMode = .auto
    @State private var selectedTool: WorkshopTool = .ifont
    @State private var isRunning = false
    @State private var statusText = "就绪 · 全程本地离线处理"
    @State private var logs: [String] = []
    @State private var lastOutputs: [ToolFileResult] = []

    // File importer
    @State private var showPicker = false
    @State private var pickerTarget: PickerTarget = .autoSources
    @State private var allowMulti = false

    // Shared iFont options
    @State private var weightMode: IFontWeightMode = .single
    @State private var compatLayer: IFontCompatLayer = .ios18
    @State private var outputFormat: IFontOutputFormat = .ttc
    @State private var outputTemplate = "${fontName}UI"
    @State private var weightOffset = 0
    @State private var sizeOffset = 0
    @State private var lineHeightOffset = 0

    // Shared PingFang options
    @State private var scaleUPM = true
    @State private var alignMode: PingFangAlignMode = .cn
    @State private var widthMode: PingFangWidthMode = .mid
    @State private var pfInfo: PingFangInspectInfo?

    // Selected URLs
    @State private var autoSourceURLs: [URL] = []
    @State private var packNameDraft = ""
    @State private var ifontSourceURLs: [URL] = []
    @State private var pingfangURL: URL?
    @State private var sfuiSourceURL: URL?
    @State private var adtAppleURL: URL?
    @State private var adtSFUIURL: URL?
    @State private var batteryAppleURL: URL?
    @State private var batterySFUIURL: URL?

    private var fontTypes: [UTType] {
        var types: [UTType] = [.font]
        for ext in ["ttf", "ttc", "otf"] {
            if let t = UTType(filenameExtension: ext) { types.append(t) }
        }
        return types
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    headerRow
                    modeSelectorSection
                    MinimalDivider()
                    if mode == .auto {
                        autoPipelineSection
                    } else {
                        singleToolSection
                    }
                    if !lastOutputs.isEmpty {
                        MinimalDivider()
                        outputsSection
                    }
                    if !logs.isEmpty {
                        MinimalDivider()
                        logSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(MinimalPalette.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(
                isPresented: $showPicker,
                allowedContentTypes: fontTypes,
                allowsMultipleSelection: allowMulti
            ) { result in
                handlePickedFiles(result)
            }
        }
    }

    // MARK: - Header & Mode Switch

    private var headerRow: some View {
        HStack(alignment: .center) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("工坊")
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(MinimalPalette.ink)
                Text("iFont · Guide")
                    .font(.system(size: 9.5))
                    .tracking(1.0)
                    .foregroundStyle(MinimalPalette.soft)
            }
            Spacer()
            if isRunning {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var modeSelectorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(WorkshopMode.allCases) { item in
                    Button {
                        MinimalMotion.tap(.light)
                        withAnimation(MinimalMotion.spring) { mode = item }
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 12, weight: mode == item ? .medium : .regular))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(mode == item ? MinimalPalette.ink : MinimalPalette.paper)
                    .foregroundStyle(mode == item ? MinimalPalette.paper : MinimalPalette.ink)
                }
            }
            Text(statusText)
                .font(.system(size: 10.5))
                .foregroundStyle(MinimalPalette.soft)
        }
        .padding(.vertical, 10)
    }

    // MARK: - Auto 4-Piece Pipeline

    private var autoPipelineSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                MinimalSectionHeader(title: "Source · 源字体", trailing: autoSourceURLs.isEmpty ? "未选择" : "\(autoSourceURLs.count) 个")
                HStack(spacing: 10) {
                    Text(autoSourceURLs.isEmpty ? "选择 .ttf / .otf / .ttc（支持多选 R/M/B）" : autoSourceURLs.map(\.lastPathComponent).joined(separator: "、"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(autoSourceURLs.isEmpty ? MinimalPalette.soft : MinimalPalette.ink)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("选择") { openPicker(.autoSources, multi: true) }
                        .font(.system(size: 11.5))
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    TextField("输出方案名称（留空取源字体名）", text: $packNameDraft)
                        .font(.system(size: 12))
                        .foregroundStyle(MinimalPalette.ink)
                        .padding(.bottom, 5)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(MinimalPalette.ink.opacity(0.2)).frame(height: 1)
                        }
                }
            }
            .padding(.vertical, 14)

            MinimalDivider()

            VStack(alignment: .leading, spacing: 12) {
                MinimalSectionHeader(title: "iFont · 转换参数")
                segmentedRow(title: "字重映射", items: IFontWeightMode.allCases, selection: $weightMode) { $0.title }
                segmentedRow(title: "兼容层", items: IFontCompatLayer.allCases, selection: $compatLayer) { $0.title }
                metricsSliders
            }
            .padding(.vertical, 14)

            MinimalDivider()

            VStack(alignment: .leading, spacing: 12) {
                MinimalSectionHeader(title: "Guide · 标点与四件套")
                segmentedRow(title: "标点位置", items: PingFangAlignMode.allCases, selection: $alignMode) { $0.title }
                segmentedRow(title: "标点宽度", items: PingFangWidthMode.allCases, selection: $widthMode) { $0.title }
                MinimalToggleButton(title: "TrueType 自动缩放 UPM → 1028", isOn: $scaleUPM)

                let hasADT = store.hasOriginalBackup(for: BuiltinFontSlot.adtNumeric.systemPath)
                let hasBat = store.hasOriginalBackup(for: BuiltinFontSlot.statusBarBattery.systemPath)
                Text("自动换芯母版：锁屏 \(hasADT ? "已就绪" : "未备份") · 电池 \(hasBat ? "已就绪" : "未备份")（缺少原版备份将仅生成中文 + 英数，可去「目标」页备份）")
                    .font(.system(size: 10.5))
                    .foregroundStyle(MinimalPalette.soft)
            }
            .padding(.vertical, 14)

            MinimalDivider()

            Button {
                MinimalMotion.tap(.medium)
                Task { await runAutoPipeline() }
            } label: {
                Text(isRunning ? "生成中…" : "一键生成并存入字体库")
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(MinimalPalette.ink)
            .foregroundStyle(MinimalPalette.paper)
            .disabled(autoSourceURLs.isEmpty || isRunning)
            .padding(.vertical, 16)
        }
    }

    // MARK: - Single Tools

    private var singleToolSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(WorkshopTool.allCases) { tool in
                        Button(tool.rawValue) {
                            MinimalMotion.tap(.light)
                            selectedTool = tool
                        }
                        .font(.system(size: 11.5, weight: selectedTool == tool ? .medium : .regular))
                        .buttonStyle(.glass)
                        .tint(selectedTool == tool ? MinimalPalette.ink : nil)
                        .controlSize(.small)
                    }
                }
            }
            .padding(.top, 12)

            switch selectedTool {
            case .ifont: ifontToolBody
            case .pingfang: pingfangToolBody
            case .sfui: sfuiToolBody
            case .adt: adtToolBody
            case .battery: batteryToolBody
            }
        }
        .padding(.bottom, 16)
    }

    private var ifontToolBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            fileRow(label: "源字体", value: ifontSourceURLs.isEmpty ? "选择 .ttf / .otf / .ttc（可多选）" : ifontSourceURLs.map(\.lastPathComponent).joined(separator: "、")) {
                openPicker(.ifontSources, multi: true)
            }
            segmentedRow(title: "字重映射", items: IFontWeightMode.allCases, selection: $weightMode) { $0.title }
            segmentedRow(title: "兼容层", items: IFontCompatLayer.allCases, selection: $compatLayer) { $0.title }
            segmentedRow(title: "输出格式", items: IFontOutputFormat.allCases, selection: $outputFormat) { $0.title }
            TextField("输出命名模板", text: $outputTemplate)
                .font(.system(size: 11.5, design: .monospaced))
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(MinimalPalette.ink.opacity(0.2)).frame(height: 1) }
            metricsSliders
            runButton(title: "开始 iFont 转换", disabled: ifontSourceURLs.isEmpty) { await runIFontTool() }
        }
    }

    private var pingfangToolBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            fileRow(label: "PingFang 字体", value: pingfangURL?.lastPathComponent ?? "选择 PingFangUI.ttc 或 .ttf/.otf") {
                openPicker(.pingfangInput, multi: false)
            }
            if let pfInfo {
                Text("\(pfInfo.format) · \(pfInfo.numFonts) 子字体 · UPM \(pfInfo.upm) · 标点 \(pfInfo.punctFound)/21")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(MinimalPalette.mid)
            }
            segmentedRow(title: "标点位置", items: PingFangAlignMode.allCases, selection: $alignMode) { $0.title }
            segmentedRow(title: "标点宽度", items: PingFangWidthMode.allCases, selection: $widthMode) { $0.title }
            MinimalToggleButton(title: "自动缩放 UPM → 1028（仅 TrueType）", isOn: $scaleUPM)
            runButton(title: "修复 PingFangUI.ttc", disabled: pingfangURL == nil) { await runPingFangTool() }
        }
    }

    private var sfuiToolBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            fileRow(label: "源字体", value: sfuiSourceURL?.lastPathComponent ?? "选择 .otf / .ttf 抽取纯英数子集") {
                openPicker(.sfuiInput, multi: false)
            }
            runButton(title: "生成 SFUI.ttf（真 TrueType）", disabled: sfuiSourceURL == nil) { await runSFUITool() }
        }
    }

    private var adtToolBody: some View {
        let backupURL = store.originalBackupURL(for: BuiltinFontSlot.adtNumeric.systemPath)
        let hasBackup = store.hasOriginalBackup(for: BuiltinFontSlot.adtNumeric.systemPath)
        return VStack(alignment: .leading, spacing: 12) {
            fileRow(label: "苹果原版母版", value: adtAppleURL?.lastPathComponent ?? (hasBackup ? "自动使用已备份 ADTNumeric.ttc" : "选择苹果原版 ADTNumeric.ttc")) {
                openPicker(.adtApple, multi: false)
            }
            fileRow(label: "SFUI.ttf", value: adtSFUIURL?.lastPathComponent ?? "选择已生成的真 TrueType SFUI.ttf") {
                openPicker(.adtSFUI, multi: false)
            }
            runButton(title: "换芯生成 ADTNumeric.ttc", disabled: (adtAppleURL == nil && !hasBackup) || adtSFUIURL == nil) {
                let apple = adtAppleURL ?? backupURL
                await runPatchADT(appleURL: apple, sfuiURL: adtSFUIURL!)
            }
        }
    }

    private var batteryToolBody: some View {
        let backupURL = store.originalBackupURL(for: BuiltinFontSlot.statusBarBattery.systemPath)
        let hasBackup = store.hasOriginalBackup(for: BuiltinFontSlot.statusBarBattery.systemPath)
        return VStack(alignment: .leading, spacing: 12) {
            fileRow(label: "苹果原版母版", value: batteryAppleURL?.lastPathComponent ?? (hasBackup ? "自动使用已备份 SFProRoundedStatusBar.ttf" : "选择苹果原版 SFProRoundedStatusBar.ttf")) {
                openPicker(.batteryApple, multi: false)
            }
            fileRow(label: "SFUI.ttf", value: batterySFUIURL?.lastPathComponent ?? "选择已生成的真 TrueType SFUI.ttf") {
                openPicker(.batterySFUI, multi: false)
            }
            runButton(title: "换芯生成 SFProRoundedStatusBar.ttf", disabled: (batteryAppleURL == nil && !hasBackup) || batterySFUIURL == nil) {
                let apple = batteryAppleURL ?? backupURL
                await runPatchBattery(appleURL: apple, sfuiURL: batterySFUIURL!)
            }
        }
    }

    // MARK: - Outputs & Logs

    private var outputsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            MinimalSectionHeader(title: "Outputs · 成品", trailing: "\(lastOutputs.count) 个")
            ForEach(Array(lastOutputs.enumerated()), id: \.offset) { _, out in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(out.fileName)
                            .font(.system(size: 12, weight: .medium))
                        Text(FontInspector.formatBytes(out.size))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(MinimalPalette.soft)
                    }
                    Spacer()
                    ShareLink(item: out.url) {
                        Text("导出")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }
            }
            Button("存入字体库新方案") {
                let stem = packNameDraft.isEmpty ? "工坊成品" : packNameDraft
                _ = store.saveGeneratedPack(name: stem, files: lastOutputs)
            }
            .font(.system(size: 12, weight: .medium))
            .buttonStyle(.glass)
        }
        .padding(.vertical, 14)
    }

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                MinimalSectionHeader(title: "Log · 处理日志", trailing: "\(logs.count)")
                Button("清空") { logs.removeAll() }
                    .font(.system(size: 10.5))
                    .foregroundStyle(MinimalPalette.soft)
                    .buttonStyle(.plain)
            }
            ForEach(Array(logs.suffix(24).reversed().enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(MinimalPalette.mid)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, 14)
    }

    // MARK: - Reusable Controls

    private var metricsSliders: some View {
        VStack(alignment: .leading, spacing: 6) {
            Stepper("字重偏移：\(weightOffset)", value: $weightOffset, in: -300...300, step: 25)
                .font(.system(size: 11.5))
            Stepper("字号偏移：\(sizeOffset)", value: $sizeOffset, in: -400...400, step: 20)
                .font(.system(size: 11.5))
            Stepper("行距偏移：\(lineHeightOffset)", value: $lineHeightOffset, in: -400...400, step: 20)
                .font(.system(size: 11.5))
        }
    }

    private func fileRow(label: String, value: String, action: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(MinimalPalette.soft)
                Text(value)
                    .font(.system(size: 11.5))
                    .foregroundStyle(MinimalPalette.ink)
                    .lineLimit(1)
            }
            Spacer()
            Button("选择", action: action)
                .font(.system(size: 11))
                .buttonStyle(.glass)
                .controlSize(.small)
        }
    }

    private func segmentedRow<T: Identifiable & Equatable>(
        title: String,
        items: [T],
        selection: Binding<T>,
        label: @escaping (T) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(MinimalPalette.soft)
            HStack(spacing: 6) {
                ForEach(items) { item in
                    Button {
                        MinimalMotion.tap(.light)
                        selection.wrappedValue = item
                    } label: {
                        Text(label(item))
                            .font(.system(size: 11, weight: selection.wrappedValue == item ? .medium : .regular))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 2)
                    }
                    .buttonStyle(.glass)
                    .tint(selection.wrappedValue == item ? MinimalPalette.ink : nil)
                    .controlSize(.small)
                }
            }
        }
    }

    private func runButton(title: String, disabled: Bool, action: @escaping () async -> Void) -> some View {
        Button {
            MinimalMotion.tap(.medium)
            Task { await action() }
        } label: {
            Text(isRunning ? "处理中…" : title)
                .font(.system(size: 12.5, weight: .medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
        }
        .buttonStyle(.glassProminent)
        .tint(MinimalPalette.ink)
        .foregroundStyle(MinimalPalette.paper)
        .disabled(disabled || isRunning)
        .padding(.top, 4)
    }

    // MARK: - Actions

    private func openPicker(_ target: PickerTarget, multi: Bool) {
        pickerTarget = target
        allowMulti = multi
        showPicker = true
    }

    private func copyToTemp(_ url: URL) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fontbox-src", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dst = dir.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)")
        try? FileManager.default.removeItem(at: dst)
        try FileManager.default.copyItem(at: url, to: dst)
        return dst
    }

    private func handlePickedFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, !urls.isEmpty else { return }
        do {
            let copied = try urls.map { try copyToTemp($0) }
            switch pickerTarget {
            case .autoSources:
                autoSourceURLs = copied
                if packNameDraft.isEmpty {
                    packNameDraft = urls[0].deletingPathExtension().lastPathComponent
                }
            case .ifontSources:
                ifontSourceURLs = copied
            case .pingfangInput:
                pingfangURL = copied.first
                if let url = copied.first {
                    Task {
                        if let info = try? await FontToolBridge.shared.inspectPingFang(url: url) {
                            pfInfo = info
                            scaleUPM = info.isGlyf && info.upm > 0 && abs(info.upm - 1028) > 60
                        }
                    }
                }
            case .sfuiInput:
                sfuiSourceURL = copied.first
            case .adtApple:
                adtAppleURL = copied.first
            case .adtSFUI:
                adtSFUIURL = copied.first
            case .batteryApple:
                batteryAppleURL = copied.first
            case .batterySFUI:
                batterySFUIURL = copied.first
            }
        } catch {
            appendLog("[Error] 读取文件失败：\(error.localizedDescription)")
        }
    }

    private func appendLog(_ line: String) {
        logs.append(line)
        store.log(line)
    }

    private func runAutoPipeline() async {
        isRunning = true
        defer { isRunning = false }
        lastOutputs = []
        logs = []
        do {
            statusText = "1/4 运行 iFont 转换…"
            let sources = autoSourceURLs.map { (name: $0.lastPathComponent, url: $0) }
            let converted = try await FontToolBridge.shared.convertWithIFont(
                sources: sources,
                mode: weightMode,
                compatLayer: compatLayer,
                outputFormat: .ttc,
                outputTemplate: "PingFangUI",
                weightOffset: weightOffset,
                sizeOffset: sizeOffset,
                lineHeightOffset: lineHeightOffset,
                log: appendLog
            )
            guard let rawPF = converted.first else {
                throw FontToolError.invalidResponse
            }

            statusText = "2/4 修复 PingFang 标点与 UPM…"
            let info = try? await FontToolBridge.shared.inspectPingFang(url: rawPF.url)
            let shouldScale = scaleUPM && (info?.isGlyf ?? false) && (info?.upm ?? 0) > 0 && abs((info?.upm ?? 1028) - 1028) > 60
            let fixedPF = try await FontToolBridge.shared.processPingFang(
                url: rawPF.url,
                scaleUPM: shouldScale,
                alignMode: alignMode,
                widthMode: widthMode,
                log: appendLog
            )
            var results: [ToolFileResult] = [fixedPF]

            statusText = "3/4 生成 SFUI.ttf（真 TrueType）…"
            let sfui = try await FontToolBridge.shared.generateSFUI(sourceURL: autoSourceURLs[0], log: appendLog)
            results.append(sfui)

            statusText = "4/4 换芯锁屏与电池…"
            if store.hasOriginalBackup(for: BuiltinFontSlot.adtNumeric.systemPath) {
                let appleADT = store.originalBackupURL(for: BuiltinFontSlot.adtNumeric.systemPath)
                let adt = try await FontToolBridge.shared.patchADTNumeric(appleURL: appleADT, sfuiURL: sfui.url, log: appendLog)
                results.append(adt)
            } else {
                appendLog("[工坊] 跳过锁屏换芯（未备份原版 ADTNumeric.ttc）")
            }

            if store.hasOriginalBackup(for: BuiltinFontSlot.statusBarBattery.systemPath) {
                let appleBat = store.originalBackupURL(for: BuiltinFontSlot.statusBarBattery.systemPath)
                let bat = try await FontToolBridge.shared.patchStatusBar(appleURL: appleBat, sfuiURL: sfui.url, log: appendLog)
                results.append(bat)
            } else {
                appendLog("[工坊] 跳过电池换芯（未备份原版 SFProRoundedStatusBar.ttf）")
            }

            lastOutputs = results
            let name = packNameDraft.isEmpty ? autoSourceURLs[0].deletingPathExtension().lastPathComponent : packNameDraft
            _ = store.saveGeneratedPack(name: name, files: results)
            statusText = "完成 · 已生成 \(results.count) 个文件并存入字体库"
        } catch {
            statusText = "失败：\(error.localizedDescription)"
            appendLog("[Error] \(error.localizedDescription)")
            store.lastBanner = (true, error.localizedDescription)
        }
    }

    private func runIFontTool() async {
        isRunning = true
        defer { isRunning = false }
        statusText = "运行 iFont 转换…"
        do {
            let sources = ifontSourceURLs.map { (name: $0.lastPathComponent, url: $0) }
            lastOutputs = try await FontToolBridge.shared.convertWithIFont(
                sources: sources,
                mode: weightMode,
                compatLayer: compatLayer,
                outputFormat: outputFormat,
                outputTemplate: outputTemplate,
                weightOffset: weightOffset,
                sizeOffset: sizeOffset,
                lineHeightOffset: lineHeightOffset,
                log: appendLog
            )
            statusText = "iFont 转换完成（\(lastOutputs.count) 个文件）"
        } catch {
            statusText = "失败：\(error.localizedDescription)"
            appendLog("[Error] \(error.localizedDescription)")
        }
    }

    private func runPingFangTool() async {
        guard let url = pingfangURL else { return }
        isRunning = true
        defer { isRunning = false }
        statusText = "修复 PingFangUI.ttc…"
        do {
            let res = try await FontToolBridge.shared.processPingFang(
                url: url, scaleUPM: scaleUPM, alignMode: alignMode, widthMode: widthMode, log: appendLog
            )
            lastOutputs = [res]
            statusText = "PingFang 修复完成"
        } catch {
            statusText = "失败：\(error.localizedDescription)"
            appendLog("[Error] \(error.localizedDescription)")
        }
    }

    private func runSFUITool() async {
        guard let url = sfuiSourceURL else { return }
        isRunning = true
        defer { isRunning = false }
        statusText = "生成 SFUI.ttf…"
        do {
            let res = try await FontToolBridge.shared.generateSFUI(sourceURL: url, log: appendLog)
            lastOutputs = [res]
            statusText = "SFUI.ttf 生成完成"
        } catch {
            statusText = "失败：\(error.localizedDescription)"
            appendLog("[Error] \(error.localizedDescription)")
        }
    }

    private func runPatchADT(appleURL: URL, sfuiURL: URL) async {
        isRunning = true
        defer { isRunning = false }
        statusText = "换芯 ADTNumeric.ttc…"
        do {
            let res = try await FontToolBridge.shared.patchADTNumeric(appleURL: appleURL, sfuiURL: sfuiURL, log: appendLog)
            lastOutputs = [res]
            statusText = "ADTNumeric.ttc 换芯完成"
        } catch {
            statusText = "失败：\(error.localizedDescription)"
            appendLog("[Error] \(error.localizedDescription)")
        }
    }

    private func runPatchBattery(appleURL: URL, sfuiURL: URL) async {
        isRunning = true
        defer { isRunning = false }
        statusText = "换芯 SFProRoundedStatusBar.ttf…"
        do {
            let res = try await FontToolBridge.shared.patchStatusBar(appleURL: appleURL, sfuiURL: sfuiURL, log: appendLog)
            lastOutputs = [res]
            statusText = "SFProRoundedStatusBar.ttf 换芯完成"
        } catch {
            statusText = "失败：\(error.localizedDescription)"
            appendLog("[Error] \(error.localizedDescription)")
        }
    }
}
