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

    var body: some View {
        NavigationStack {
            List {
                builtinTargetsSection
                customTargetsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("目标与备份")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        addError = nil
                        showAddCustom = true
                    } label: {
                        Label("添加路径", systemImage: "plus")
                    }
                }
            }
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
                                    .foregroundStyle(.red)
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

    private var builtinTargetsSection: some View {
        Section {
            ForEach(BuiltinFontSlot.allCases) { slot in
                let backedUp = store.hasOriginalBackup(for: slot.systemPath)
                let backupURL = store.originalBackupURL(for: slot.systemPath)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(slot.title, systemImage: slot.iconName)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(backedUp ? "已备份原版" : "未备份")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(backedUp ? .green : .secondary)
                    }

                    Text(slot.systemPath)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    HStack(spacing: 8) {
                        Button("备份原版") {
                            do {
                                _ = try store.backupSystemOriginal(targetPath: slot.systemPath)
                                store.lastBanner = (false, "已备份 \(slot.canonicalFileName)")
                            } catch {
                                store.lastBanner = (true, error.localizedDescription)
                            }
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)

                        if backedUp {
                            ShareLink(item: backupURL) {
                                Text("导出母版")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)

                            Button("恢复", role: .destructive) {
                                Task { await store.restoreOriginal(targetPath: slot.systemPath) }
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("iOS 27 标准四件套")
        } footer: {
            Text("备份后的原版母版（例如 SFProRoundedStatusBar.ttf）可直接点「导出母版」用于制作电池换芯字体。")
        }
    }

    private var customTargetsSection: some View {
        Section {
            if store.customTargets.isEmpty {
                Text("暂无自定义目标路径，可点右上角 + 添加其他系统字体路径。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.customTargets) { target in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(target.name)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Button("选文件覆写") {
                                activeCustomTargetPath = target.systemPath
                                showSingleFilePicker = true
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                        }
                        Text(target.systemPath)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)

                        if store.hasOriginalBackup(for: target.systemPath) {
                            Button("恢复此文件原版", role: .destructive) {
                                Task { await store.restoreOriginal(targetPath: target.systemPath) }
                            }
                            .font(.caption)
                        }
                    }
                    .padding(.vertical, 4)
                    .swipeActions {
                        Button(role: .destructive) {
                            store.deleteCustomTarget(target.id)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            }
        } header: {
            Text("自定义字体路径")
        }
    }
}
