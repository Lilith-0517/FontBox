//
//  PackDetailView.swift
//  FontBox
//

import SwiftUI
import UniformTypeIdentifiers

struct PackDetailView: View {
    @EnvironmentObject private var store: FontPackStore
    let packID: UUID

    @State private var selectedEntryIDs: Set<UUID> = []
    @State private var clearCachesOnApply = true
    @State private var showRenameAlert = false
    @State private var renameDraft = ""
    @State private var pickerSlot: BuiltinFontSlot?
    @State private var showSlotPicker = false

    private var pack: FontPack? {
        store.packs.first { $0.id == packID }
    }

    private var fontFileTypes: [UTType] {
        var types: [UTType] = [.font]
        for ext in ["ttf", "ttc", "otf"] {
            if let t = UTType(filenameExtension: ext) { types.append(t) }
        }
        return types
    }

    var body: some View {
        Group {
            if let pack {
                List {
                    livePreviewSection(pack)
                    builtinSlotsSection(pack)
                    unmatchedEntriesSection(pack)
                    applySection(pack)
                }
                .listStyle(.insetGrouped)
                .navigationTitle(pack.name)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("重命名") {
                            renameDraft = pack.name
                            showRenameAlert = true
                        }
                    }
                }
                .onAppear {
                    selectedEntryIDs = Set(pack.entries.filter { $0.effectiveTargetPath != nil }.map(\.id))
                }
                .alert("重命名方案", isPresented: $showRenameAlert) {
                    TextField("方案名称", text: $renameDraft)
                    Button("保存") { store.renamePack(packID, to: renameDraft) }
                    Button("取消", role: .cancel) {}
                }
                .fileImporter(
                    isPresented: $showSlotPicker,
                    allowedContentTypes: fontFileTypes,
                    allowsMultipleSelection: false
                ) { result in
                    if case .success(let urls) = result, let url = urls.first {
                        store.replaceOrAddFile(in: packID, slot: pickerSlot, customTargetPath: nil, from: url)
                        if let updated = store.packs.first(where: { $0.id == packID }) {
                            selectedEntryIDs = Set(updated.entries.filter { $0.effectiveTargetPath != nil }.map(\.id))
                        }
                    }
                }
            } else {
                ContentUnavailableView("方案已删除", systemImage: "textformat")
            }
        }
    }

    private func livePreviewSection(_ pack: FontPack) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    if let clockEntry = pack.entry(for: .adtNumeric),
                       let clockFont = store.previewCTFont(for: clockEntry, in: pack, size: 38) {
                        Text("09:41")
                            .font(Font(clockFont))
                    } else {
                        Text("09:41")
                            .font(.system(size: 38, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Image(systemName: "battery.75percent")
                            .font(.caption)
                        if let batEntry = pack.entry(for: .statusBarBattery),
                           let batFont = store.previewCTFont(for: batEntry, in: pack, size: 15) {
                            Text("88")
                                .font(Font(batFont))
                        } else {
                            Text("88")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                }

                if let zhEntry = pack.entry(for: .pingfangUI),
                   let zhFont = store.previewCTFont(for: zhEntry, in: pack, size: 17) {
                    Text("全局中文预览：标点、间距与日文汉字（拠図気読駅）一并核对。")
                        .font(Font(zhFont))
                } else {
                    Text("未导入中文全局字体 PingFangUI.ttc")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let enEntry = pack.entry(for: .sfui),
                   let enFont = store.previewCTFont(for: enEntry, in: pack, size: 15) {
                    Text("The quick brown fox jumps over 0123456789 · SFUI Preview")
                        .font(Font(enFont))
                        .foregroundStyle(.primary.opacity(0.85))
                } else {
                    Text("未导入英数全局字体 SFUI.ttf")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text("实时字体预览")
        }
    }

    private func builtinSlotsSection(_ pack: FontPack) -> some View {
        Section {
            ForEach(BuiltinFontSlot.allCases) { slot in
                let entry = pack.entry(for: slot)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        if let entry {
                            Button {
                                if selectedEntryIDs.contains(entry.id) {
                                    selectedEntryIDs.remove(entry.id)
                                } else {
                                    selectedEntryIDs.insert(entry.id)
                                }
                            } label: {
                                Image(systemName: selectedEntryIDs.contains(entry.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selectedEntryIDs.contains(entry.id) ? .primary : .secondary)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Image(systemName: slot.iconName)
                                .foregroundStyle(.tertiary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(slot.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(slot.canonicalFileName)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Text(slot.subtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button(entry == nil ? "添加" : "替换") {
                            pickerSlot = slot
                            showSlotPicker = true
                        }
                        .font(.caption.weight(.medium))
                        .buttonStyle(.bordered)
                    }

                    if let entry {
                        let report = store.inspect(entry: entry, in: pack)
                        InspectionSummaryView(report: report)
                        HStack {
                            Text("来源：\(entry.originalFileName)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Button("移除", role: .destructive) {
                                selectedEntryIDs.remove(entry.id)
                                store.removeEntry(entry.id, from: packID)
                            }
                            .font(.caption2)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("iOS 27 四件套与体检报告")
        }
    }

    @ViewBuilder
    private func unmatchedEntriesSection(_ pack: FontPack) -> some View {
        let extras = pack.entries.filter { $0.slot == nil }
        if !extras.isEmpty {
            Section {
                ForEach(extras) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.originalFileName)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(FontInspector.formatBytes(entry.fileSize))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(entry.customTargetPath ?? "未绑定系统路径（文件名未匹配四件套）")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            store.removeEntry(entry.id, from: packID)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text("其他未匹配文件")
            }
        }
    }

    private func applySection(_ pack: FontPack) -> some View {
        Section {
            Toggle("应用后自动清理字体与主屏缓存", isOn: $clearCachesOnApply)
                .font(.subheadline)

            Button {
                Task {
                    await store.applyPack(pack, selectedEntryIDs: selectedEntryIDs, clearCaches: clearCachesOnApply)
                }
            } label: {
                HStack {
                    Spacer()
                    Text("一键应用已选字体（\(selectedEntryIDs.count)）")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                .padding(.vertical, 4)
            }
            .disabled(selectedEntryIDs.isEmpty || store.isBusy)
        }
    }
}

private struct InspectionSummaryView: View {
    let report: FontInspectionReport

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Label(report.containerKind.rawValue, systemImage: badgeIcon)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(badgeColor)
                Text(FontInspector.formatBytes(report.fileSize))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let upm = report.unitsPerEm {
                    Text("UPM \(upm)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if report.faceCount > 1 {
                    Text("\(report.faceCount) faces")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if report.hasFvar {
                    Text("fvar")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(report.items) { item in
                HStack(alignment: .top, spacing: 6) {
                    Circle()
                        .fill(color(for: item.severity))
                        .frame(width: 5, height: 5)
                        .padding(.top, 5)
                    Text(item.message)
                        .font(.caption2)
                        .foregroundStyle(item.severity == .ok ? .secondary : color(for: item.severity))
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var badgeIcon: String {
        switch report.overallSeverity {
        case .ok: return "checkmark.seal"
        case .warning: return "exclamationmark.triangle"
        case .error: return "xmark.octagon"
        }
    }

    private var badgeColor: Color {
        color(for: report.overallSeverity)
    }

    private func color(for severity: FontCheckSeverity) -> Color {
        switch severity {
        case .ok: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }
}
