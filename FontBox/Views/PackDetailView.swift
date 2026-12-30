//
//  PackDetailView.swift
//  FontBox
//

import SwiftUI
import UniformTypeIdentifiers

struct PackDetailView: View {
    @EnvironmentObject private var store: FontPackStore
    @AppStorage("fontbox.autoClearOnApply") private var autoClearOnApply = true
    let packID: UUID

    @State private var selectedEntryIDs: Set<UUID> = []
    @State private var showRenameAlert = false
    @State private var renameDraft = ""
    @State private var pickerSlot: BuiltinFontSlot?
    @State private var showSlotPicker = false
    @State private var confirmDelete = false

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
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        previewSection(pack)
                        MinimalDivider()
                        slotsSection(pack)
                        let extras = pack.entries.filter { $0.slot == nil }
                        if !extras.isEmpty {
                            MinimalDivider()
                            unmatchedSection(extras)
                        }
                        MinimalDivider()
                        applySection(pack)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
                .background(MinimalPalette.paper.ignoresSafeArea())
                .navigationTitle(pack.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("重命名") {
                                renameDraft = pack.name
                                showRenameAlert = true
                            }
                            Button("删除方案", role: .destructive) {
                                confirmDelete = true
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 13))
                        }
                        .buttonStyle(.glass)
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
                .confirmationDialog("删除此字体方案？", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("删除方案", role: .destructive) {
                        store.deletePack(packID)
                    }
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
                    .background(MinimalPalette.paper.ignoresSafeArea())
            }
        }
    }

    private func previewSection(_ pack: FontPack) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MinimalSectionHeader(title: "Preview · 实时预览")

            HStack(alignment: .firstTextBaseline) {
                if let clockEntry = pack.entry(for: .adtNumeric),
                   let clockFont = store.previewCTFont(for: clockEntry, in: pack, size: 40) {
                    Text("09:41")
                        .font(Font(clockFont))
                } else {
                    Text("09:41")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(MinimalPalette.soft)
                }

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "battery.75percent")
                        .font(.system(size: 11))
                    if let batEntry = pack.entry(for: .statusBarBattery),
                       let batFont = store.previewCTFont(for: batEntry, in: pack, size: 13) {
                        Text("88")
                            .font(Font(batFont))
                    } else {
                        Text("88")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MinimalPalette.soft)
                    }
                }
                .foregroundStyle(MinimalPalette.mid)
            }

            if let zhEntry = pack.entry(for: .pingfangUI),
               let zhFont = store.previewCTFont(for: zhEntry, in: pack, size: 14.5) {
                Text("标点、间距与日文汉字（拠図気読駅）一并核对。")
                    .font(Font(zhFont))
                    .foregroundStyle(MinimalPalette.ink)
            } else {
                Text("未导入中文全局字体 PingFangUI.ttc")
                    .font(.system(size: 11.5))
                    .foregroundStyle(MinimalPalette.soft)
            }

            if let enEntry = pack.entry(for: .sfui),
               let enFont = store.previewCTFont(for: enEntry, in: pack, size: 12.5) {
                Text("The quick brown fox jumps over 0123456789")
                    .font(Font(enFont))
                    .foregroundStyle(MinimalPalette.mid)
            } else {
                Text("未导入英数全局字体 SFUI.ttf")
                    .font(.system(size: 11))
                    .foregroundStyle(MinimalPalette.soft)
            }
        }
        .padding(.vertical, 16)
    }

    private func slotsSection(_ pack: FontPack) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MinimalSectionHeader(
                title: "Slots · 四件套与体检",
                trailing: "\(selectedEntryIDs.count)/\(BuiltinFontSlot.allCases.count) 已选"
            )

            ForEach(Array(BuiltinFontSlot.allCases.enumerated()), id: \.element.id) { idx, slot in
                if idx > 0 { MinimalDivider() }
                let entry = pack.entry(for: slot)
                HStack(alignment: .top, spacing: 12) {
                    if let entry {
                        let isSelected = selectedEntryIDs.contains(entry.id)
                        Button {
                            MinimalMotion.tap(.light)
                            withAnimation(MinimalMotion.bounce) {
                                if isSelected {
                                    selectedEntryIDs.remove(entry.id)
                                } else {
                                    selectedEntryIDs.insert(entry.id)
                                }
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .strokeBorder(MinimalPalette.ink, lineWidth: 1.1)
                                    .background(Circle().fill(isSelected ? MinimalPalette.ink : .clear))
                                    .frame(width: 15, height: 15)
                                if isSelected {
                                    Circle()
                                        .fill(MinimalPalette.paper)
                                        .frame(width: 4.5, height: 4.5)
                                }
                            }
                            .padding(.top, 2)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Circle()
                            .strokeBorder(MinimalPalette.line, lineWidth: 1)
                            .frame(width: 15, height: 15)
                            .padding(.top, 2)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(slot.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(entry == nil ? MinimalPalette.soft : MinimalPalette.ink)
                            Text(slot.canonicalFileName)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(MinimalPalette.soft)
                            Spacer()
                            Button(entry == nil ? "添加" : "替换") {
                                pickerSlot = slot
                                showSlotPicker = true
                            }
                            .font(.system(size: 11))
                            .buttonStyle(.glass)
                            .controlSize(.small)
                        }

                        if let entry {
                            let report = store.inspect(entry: entry, in: pack)
                            Text(summaryText(for: report))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(MinimalPalette.mid)
                            ForEach(report.items.filter { $0.severity != .ok }) { item in
                                Text("· \(item.message)")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(item.severity == .error ? MinimalPalette.danger : MinimalPalette.mid)
                            }
                        } else {
                            Text(slot.subtitle)
                                .font(.system(size: 10.5))
                                .foregroundStyle(MinimalPalette.soft)
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .padding(.vertical, 14)
    }

    private func unmatchedSection(_ extras: [FontPackEntry]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            MinimalSectionHeader(title: "Unmatched · 其他文件", trailing: "\(extras.count)")
            ForEach(extras) { entry in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.originalFileName)
                            .font(.system(size: 12, weight: .medium))
                        Text(entry.customTargetPath ?? "未绑定系统路径")
                            .font(.system(size: 10))
                            .foregroundStyle(MinimalPalette.soft)
                    }
                    Spacer()
                    Button("移除") {
                        store.removeEntry(entry.id, from: packID)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(MinimalPalette.danger)
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(.vertical, 14)
    }

    private func applySection(_ pack: FontPack) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            MinimalToggleButton(title: "应用后自动清理字体与主屏缓存", isOn: $autoClearOnApply)

            Button {
                MinimalMotion.tap(.medium)
                Task {
                    await store.applyPack(pack, selectedEntryIDs: selectedEntryIDs, clearCaches: autoClearOnApply)
                }
            } label: {
                Text("应用已选字体（\(selectedEntryIDs.count)）")
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(MinimalPalette.ink)
            .foregroundStyle(MinimalPalette.paper)
            .disabled(selectedEntryIDs.isEmpty || store.isBusy)
        }
        .padding(.vertical, 16)
    }

    private func summaryText(for report: FontInspectionReport) -> String {
        var parts = [report.containerKind.rawValue, FontInspector.formatBytes(report.fileSize)]
        if let upm = report.unitsPerEm { parts.append("UPM \(upm)") }
        if report.faceCount > 1 { parts.append("\(report.faceCount) faces") }
        if report.hasFvar { parts.append("fvar") }
        return parts.joined(separator: " · ")
    }
}
