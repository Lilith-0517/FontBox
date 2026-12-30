//
//  TargetsView.swift
//  FontBox
//

import SwiftUI
import UniformTypeIdentifiers

struct TargetsView: View {
    @EnvironmentObject private var store: FontPackStore

    @State private var showAddCustom = false
    @State private var newName = ""
    @State private var newPath = "/System/Library/Fonts/Core/"
    @State private var addError: String?

    @State private var activeCustomTargetPath: String?
    @State private var showSingleFilePicker = false

    private var fontFileTypes: [UTType] {
        var types: [UTType] = [.font]
        for ext in ["ttf", "ttc", "otf"] {
            if let t = UTType(filenameExtension: ext) { types.append(t) }
        }
        return types
    }

    private var backedUpCount: Int {
        BuiltinFontSlot.allCases.filter { store.hasOriginalBackup(for: $0.systemPath) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    headerRow
                    backupHeroSection
                    MinimalDivider()
                    builtinSection
                    MinimalDivider()
                    customSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(MinimalPalette.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAddCustom) {
                NavigationStack {
                    Form {
                        Section {
                            TextField("显示名称（可选）", text: $newName)
                            TextField("系统字体绝对路径", text: $newPath)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.footnote.monospaced())
                        } header: {
                            Text("自定义系统字体目标")
                        } footer: {
                            Text("仅允许 /System/ 下的 .ttf / .ttc / .otf 字体路径，自动拦截 Emoji、LastResort 与键盘关键字体。")
                        }
                        if let addError {
                            Section {
                                Text(addError)
                                    .font(.footnote)
                                    .foregroundStyle(MinimalPalette.danger)
                            }
                        }
                    }
                    .navigationTitle("添加系统字体路径")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { showAddCustom = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("添加") {
                                if let err = store.addCustomTarget(name: newName, path: newPath) {
                                    addError = err
                                } else {
                                    newName = ""
                                    newPath = "/System/Library/Fonts/Core/"
                                    showAddCustom = false
                                }
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .fileImporter(
                isPresented: $showSingleFilePicker,
                allowedContentTypes: fontFileTypes,
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result,
                   let url = urls.first,
                   let targetPath = activeCustomTargetPath {
                    Task { await store.applySingleCustomFile(targetPath: targetPath, sourceURL: url) }
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center) {
            Text("目标与备份")
                .font(.system(size: 21, weight: .regular))
                .foregroundStyle(MinimalPalette.ink)
            Spacer()
            Button {
                MinimalMotion.tap(.light)
                addError = nil
                showAddCustom = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .regular))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.glass)
            .accessibilityLabel("添加路径")
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var backupHeroSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinimalSectionHeader(title: "Backup · 原版母版备份")
            HStack(spacing: 14) {
                MinimalProgressRing(
                    progress: Double(backedUpCount) / Double(BuiltinFontSlot.allCases.count),
                    centerText: "\(backedUpCount)/\(BuiltinFontSlot.allCases.count)"
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text("iOS 27 标准四件套")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(MinimalPalette.ink)
                    Text("已备份 \(backedUpCount) 项 · 支持导出原版母版")
                        .font(.system(size: 11))
                        .foregroundStyle(MinimalPalette.soft)
                }
                Spacer()
            }
        }
        .padding(.vertical, 15)
    }

    private var builtinSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            MinimalSectionHeader(title: "Targets · 系统路径")
                .padding(.bottom, 6)

            ForEach(Array(BuiltinFontSlot.allCases.enumerated()), id: \.element.id) { idx, slot in
                if idx > 0 { MinimalDivider() }
                let backedUp = store.hasOriginalBackup(for: slot.systemPath)
                let backupURL = store.originalBackupURL(for: slot.systemPath)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(slot.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(MinimalPalette.ink)
                        Spacer()
                        Text(backedUp ? "已备份" : "未备份")
                            .font(.system(size: 10))
                            .foregroundStyle(backedUp ? MinimalPalette.ink : MinimalPalette.soft)
                    }

                    Text(slot.systemPath)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(MinimalPalette.soft)
                        .textSelection(.enabled)

                    HStack(spacing: 8) {
                        Button(backedUp ? "更新备份" : "备份原版") {
                            MinimalMotion.tap(.light)
                            do {
                                _ = try store.backupSystemOriginal(targetPath: slot.systemPath)
                                store.lastBanner = (false, "已备份 \(slot.canonicalFileName)")
                            } catch {
                                store.lastBanner = (true, error.localizedDescription)
                            }
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.glass)
                        .controlSize(.small)

                        if backedUp {
                            ShareLink(item: backupURL) {
                                Text("导出母版")
                                    .font(.system(size: 11))
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)

                            Button("恢复") {
                                Task { await store.restoreOriginal(targetPath: slot.systemPath) }
                            }
                            .font(.system(size: 11))
                            .foregroundStyle(MinimalPalette.danger)
                            .buttonStyle(.plain)
                            .padding(.leading, 4)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.vertical, 10)
            }
        }
        .padding(.vertical, 14)
    }

    private var customSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            MinimalSectionHeader(title: "Custom · 自定义路径", trailing: "\(store.customTargets.count) 项")

            if store.customTargets.isEmpty {
                Text("暂无自定义目标路径，可点右上角 + 添加。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(MinimalPalette.soft)
                    .padding(.vertical, 4)
            } else {
                ForEach(Array(store.customTargets.enumerated()), id: \.element.id) { idx, target in
                    if idx > 0 { MinimalDivider() }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(target.name)
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Button("选文件覆写") {
                                activeCustomTargetPath = target.systemPath
                                showSingleFilePicker = true
                            }
                            .font(.system(size: 11))
                            .buttonStyle(.glass)
                            .controlSize(.small)
                        }
                        Text(target.systemPath)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(MinimalPalette.soft)
                            .textSelection(.enabled)
                        HStack(spacing: 14) {
                            if store.hasOriginalBackup(for: target.systemPath) {
                                Button("恢复原版") {
                                    Task { await store.restoreOriginal(targetPath: target.systemPath) }
                                }
                                .font(.system(size: 11))
                                .foregroundStyle(MinimalPalette.danger)
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            Button("删除") {
                                store.deleteCustomTarget(target.id)
                            }
                            .font(.system(size: 11))
                            .foregroundStyle(MinimalPalette.soft)
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .padding(.vertical, 14)
    }
}
