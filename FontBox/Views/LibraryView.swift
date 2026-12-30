//
//  LibraryView.swift
//  FontBox
//

import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var store: FontPackStore
    @AppStorage("fontbox.autoClearOnApply") private var autoClearOnApply = true
    @State private var showImporter = false
    @State private var confirmRestoreAll = false
    @State private var searchText = ""

    private var importTypes: [UTType] {
        var types: [UTType] = [.zip, .font]
        for ext in ["ttf", "ttc", "otf"] {
            if let t = UTType(filenameExtension: ext) {
                types.append(t)
            }
        }
        return types
    }

    private var filteredPacks: [FontPack] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.packs }
        return store.packs.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    private var appVersionLabel: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
        return "V\(v)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    statusSection
                    MinimalDivider()
                    searchSection
                    MinimalDivider()
                    packsSection
                    MinimalDivider()
                    footerSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(MinimalPalette.paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("FontBox")
                            .font(.system(size: 19, weight: .regular))
                            .tracking(0.3)
                            .foregroundStyle(MinimalPalette.ink)
                        Text(appVersionLabel)
                            .font(.system(size: 9.5, weight: .regular))
                            .tracking(1.1)
                            .foregroundStyle(MinimalPalette.soft)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        MinimalMotion.tap(.light)
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .regular))
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel("导入字体")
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

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinimalSectionHeader(
                title: "Status · 后端状态",
                trailing: store.backendReady ? "CONNECTED" : "IDLE"
            )

            HStack(spacing: 14) {
                MinimalProgressRing(
                    progress: store.backendReady ? 1.0 : 0.0,
                    centerText: store.backendReady ? "100%" : "0%"
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(store.backendReady ? "VFS 就绪" : "后端未初始化")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(MinimalPalette.ink)
                    Text(store.backendStatus)
                        .font(.system(size: 11))
                        .foregroundStyle(MinimalPalette.soft)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                Button {
                    MinimalMotion.tap(.medium)
                    Task { await store.initializeBackend() }
                } label: {
                    Text(store.backendReady ? "重新检查" : "初始化")
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3)
                }
                .buttonStyle(.glassProminent)
                .tint(MinimalPalette.ink)
                .foregroundStyle(MinimalPalette.paper)

                Button {
                    MinimalMotion.tap(.light)
                    store.requestReloadUI()
                } label: {
                    Text("重载界面")
                        .font(.system(size: 12, weight: .regular))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                }
                .buttonStyle(.glass)

                Button {
                    MinimalMotion.tap(.light)
                    Task { await store.flushCachesOnly() }
                } label: {
                    Text("清理缓存")
                        .font(.system(size: 12, weight: .regular))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                }
                .buttonStyle(.glass)
            }
        }
        .padding(.vertical, 15)
    }

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            MinimalSectionHeader(title: "Search · 搜索")
            HStack(spacing: 8) {
                TextField("筛选字体方案…", text: $searchText)
                    .font(.system(size: 12.5))
                    .foregroundStyle(MinimalPalette.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10))
                            .foregroundStyle(MinimalPalette.soft)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(MinimalPalette.ink.opacity(0.22))
                    .frame(height: 1)
            }
        }
        .padding(.vertical, 14)
    }

    private var packsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinimalSectionHeader(
                title: "Packs · 字体方案",
                trailing: "\(filteredPacks.count) 套"
            )

            if filteredPacks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.packs.isEmpty ? "暂无字体方案" : "未找到匹配方案")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(MinimalPalette.ink)
                    if store.packs.isEmpty {
                        Text("点击右上角 + 导入四件套 .zip 压缩包或单独字体文件。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(MinimalPalette.mid)
                        Button {
                            showImporter = true
                        } label: {
                            Label("导入字体", systemImage: "square.and.arrow.down")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.glass)
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 6)
            } else {
                ForEach(Array(filteredPacks.enumerated()), id: \.element.id) { index, pack in
                    if index > 0 {
                        MinimalDivider()
                    }
                    MinimalPackRow(
                        pack: pack,
                        onApply: {
                            MinimalMotion.tap(.medium)
                            Task {
                                await store.applyPack(pack, clearCaches: autoClearOnApply)
                            }
                        },
                        onDelete: {
                            store.deletePack(pack.id)
                        }
                    )
                }
            }
        }
        .padding(.vertical, 15)
    }

    private var footerSection: some View {
        HStack {
            MinimalToggleButton(title: "应用后清理主屏缓存", isOn: $autoClearOnApply)
            Spacer()
            Button {
                MinimalMotion.tap(.medium)
                confirmRestoreAll = true
            } label: {
                Text("恢复原版")
                    .font(.system(size: 11.5))
                    .foregroundStyle(MinimalPalette.danger)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 16)
    }
}

private struct MinimalPackRow: View {
    @EnvironmentObject private var store: FontPackStore
    let pack: FontPack
    let onApply: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Rectangle()
                .fill(MinimalPalette.ink)
                .frame(width: 1.25)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(pack.name)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(MinimalPalette.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(FontInspector.formatBytes(pack.totalBytes))
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(MinimalPalette.soft)
                }

                if let previewEntry = pack.entry(for: .pingfangUI) ?? pack.entry(for: .sfui) ?? pack.entries.first,
                   let ctFont = store.previewCTFont(for: previewEntry, in: pack, size: 12.5) {
                    Text("春风拂面，文字清晰。Hello 2026 · 09:41")
                        .font(Font(ctFont))
                        .lineLimit(1)
                        .foregroundStyle(MinimalPalette.mid)
                }

                HStack(alignment: .center, spacing: 8) {
                    MinimalSlotDots(pack: pack)
                    Spacer()

                    NavigationLink {
                        PackDetailView(packID: pack.id)
                    } label: {
                        Text("详情")
                            .font(.system(size: 11, weight: .regular))
                            .padding(.horizontal, 4)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)

                    Button(action: onApply) {
                        Text("应用")
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(MinimalPalette.ink)
                    .foregroundStyle(MinimalPalette.paper)
                    .controlSize(.small)
                    .disabled(store.isBusy)
                }
                .padding(.top, 2)
            }
            .padding(.leading, 12)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button(role: .destructive, action: onDelete) {
                Label("删除方案", systemImage: "trash")
            }
        }
    }
}
