//
//  RootView.swift
//  FontBox
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: FontPackStore

    var body: some View {
        TabView {
            Tab("字体库", systemImage: "square.stack") {
                LibraryView()
            }
            Tab("工坊", systemImage: "slider.horizontal.3") {
                WorkshopView()
            }
            Tab("目标", systemImage: "folder") {
                TargetsView()
            }
            Tab("日志", systemImage: "terminal") {
                LogConsoleView()
            }
        }
        .tint(MinimalPalette.ink)
        .overlay(alignment: .top) {
            if let banner = store.lastBanner {
                HStack(spacing: 9) {
                    Circle()
                        .fill(banner.isError ? MinimalPalette.danger : MinimalPalette.ink)
                        .frame(width: 5, height: 5)
                    Text(banner.text)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(MinimalPalette.ink)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        withAnimation(MinimalMotion.spring) {
                            store.lastBanner = nil
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(MinimalPalette.mid)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular.interactive(), in: Capsule())
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay {
            if store.isBusy {
                ZStack {
                    MinimalPalette.paper.opacity(0.65).ignoresSafeArea()
                    VStack(spacing: 14) {
                        MinimalProgressRing(
                            progress: store.busyProgress,
                            centerText: "\(Int((store.busyProgress * 100).rounded()))%",
                            size: 52
                        )
                        Text(store.busyTitle)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(MinimalPalette.ink)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 24)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .transition(.opacity)
            }
        }
        .animation(MinimalMotion.spring, value: store.lastBanner?.text)
        .animation(.easeInOut(duration: 0.2), value: store.isBusy)
    }
}
