//
//  RootView.swift
//  FontBox
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: FontPackStore

    var body: some View {
        TabView {
            LibraryView()
                .tabItem {
                    Label("字体库", systemImage: "textformat")
                }

            TargetsView()
                .tabItem {
                    Label("目标与备份", systemImage: "folder.badge.gearshape")
                }

            LogConsoleView()
                .tabItem {
                    Label("日志", systemImage: "terminal")
                }
        }
        .tint(.primary)
        .overlay(alignment: .top) {
            if let banner = store.lastBanner {
                HStack(spacing: 10) {
                    Circle()
                        .fill(banner.isError ? Color.red : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(banner.text)
                        .font(.footnote.weight(.medium))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        store.lastBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay {
            if store.isBusy {
                ZStack {
                    Color.black.opacity(0.28).ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView(value: store.busyProgress)
                            .progressViewStyle(.linear)
                            .tint(.primary)
                            .frame(width: 210)
                        Text(store.busyTitle)
                            .font(.subheadline.weight(.medium))
                            .multilineTextAlignment(.center)
                    }
                    .padding(22)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.lastBanner?.text)
    }
}
