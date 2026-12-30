//
//  LibraryView.swift
//  FontBox
//

import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var store: FontPackStore
    @State private var showImporter = false
    @State private var confirmRestoreAll = false

    private var importTypes: [UTType] {
        var types: [UTType] = [.zip, .font]
        for ext in ["ttf", "ttc", "otf"] {
            if let t = UTType(filenameExtension: ext) {
                types.append(t)
            }
        }
        return types
    }

    var body: some View {
        NavigationStack {
            List {
                backendSection
                packsSection
                quickActionsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("FontBox")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("导入字体", systemImage: "plus")
                    }
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: importTypes,
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    store.importURLs(urls)
                case .failure(let error):
                    store.log("[Error] 文件选择失败：\(error.localizedDescription)")
                    store.lastBanner = (true, error.localizedDescription)
                }
            }
            .confirmationDialog(
                "恢复全部系统原版字体？",
                isPresented: $confirmRestoreAll,
                titleVisibility: .visible
            ) {
                Button("恢复全部原版", role: .destructive) {
                    Task { await store.restoreAllOriginals() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将从本地 Originals 备份写回所有已备份的系统原版字体，并清理缓存。")
            }
        }
    }

    private var backendSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(store.backendReady ? Color.green : Color.orange)
                        .frame(width: 2.5, height: 14)
                    Text(FontBackendRegistry.shared.backend.displayName)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(store.backendReady ? "就绪" : "未初始化")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(store.backendReady ? .green : .secondary)
                }

                Text(store.backendStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Button {
                        Task { await store.initializeBackend() }
                    } label: {
                        Text(store.backendReady ? "重新检查后端" : "初始化后端")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.primary)
                    .foregroundStyle(Color(UIColor.systemBackground))

                    Button {
                        store.requestReloadUI()
                    } label: {
                        Text("重载界面")
                            .font(.footnote.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("后端状态")
        }
    }

    private var packsSection: some View {
        Section {
            if store.packs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("暂无字体方案")
                        .font(.subheadline.weight(.medium))
                    Text("点击右上角 + 导入包含四件套的 .zip 压缩包，或一次多选 PingFangUI.ttc、SFUI.ttf、ADTNumeric.ttc、SFProRoundedStatusBar.ttf。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button {
                        showImporter = true
                    } label: {
                        Label("导入第一套字体", systemImage: "square.and.arrow.down")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }
                .padding(.vertical, 8)
            } else {
                ForEach(store.packs) { pack in
                    NavigationLink {
                        PackDetailView(packID: pack.id)
                    } label: {
                        PackRowView(pack: pack, isActive: store.activePackID == pack.id)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            store.deletePack(pack.id)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            Task { await store.applyPack(pack) }
                        } label: {
                            Label("应用", systemImage: "checkmark.circle")
                        }
                        .tint(.primary)
                    }
                }
            }
        } header: {
            Text("字体方案（\(store.packs.count)）")
        } footer: {
            Text("按文件名自动识别中文、英数、锁屏与电池四件套；左滑删除，右滑快捷应用。")
        }
    }

    private var quickActionsSection: some View {
        Section {
            Button {
                Task { await store.flushCachesOnly() }
            } label: {
                Label("清理字体与主屏旧标签缓存", systemImage: "sparkles")
            }

            Button(role: .destructive) {
                confirmRestoreAll = true
            } label: {
                Label("一键恢复全部原版字体", systemImage: "arrow.uturn.backward")
            }
        } header: {
            Text("维护操作")
        }
    }
}

private struct PackRowView: View {
    @EnvironmentObject private var store: FontPackStore
    let pack: FontPack
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(pack.name)
                    .font(.headline)
                    .lineLimit(1)
                if isActive {
                    Text("当前")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text(FontInspector.formatBytes(pack.totalBytes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let previewEntry = pack.entry(for: .pingfangUI) ?? pack.entry(for: .sfui) ?? pack.entries.first,
               let ctFont = store.previewCTFont(for: previewEntry, in: pack, size: 15) {
                Text("春风拂面，文字清晰。Hello 2026 · 09:41")
                    .font(Font(ctFont))
                    .lineLimit(1)
                    .foregroundStyle(.primary.opacity(0.85))
            }

            HStack(spacing: 6) {
                ForEach(BuiltinFontSlot.allCases) { slot in
                    let present = pack.entry(for: slot) != nil
                    Text(shortTag(for: slot))
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            present ? Color.primary.opacity(0.12) : Color.secondary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                        )
                        .foregroundStyle(present ? .primary : .tertiary)
                }
                let extraCount = pack.entries.filter { $0.slot == nil }.count
                if extraCount > 0 {
                    Text("+\(extraCount)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func shortTag(for slot: BuiltinFontSlot) -> String {
        switch slot {
        case .pingfangUI: return "中"
        case .sfui: return "英"
        case .adtNumeric: return "锁"
        case .statusBarBattery: return "电"
        }
    }
}
