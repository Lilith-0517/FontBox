//
//  LogConsoleView.swift
//  FontBox
//

import SwiftUI
import UIKit

struct LogConsoleView: View {
    @EnvironmentObject private var store: FontPackStore

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    MinimalSectionHeader(title: "Runtime · 运行日志", trailing: "\(store.logs.count) 条")
                        .padding(.vertical, 12)
                    MinimalDivider()

                    if store.logs.isEmpty {
                        Text("暂无日志记录")
                            .font(.system(size: 12))
                            .foregroundStyle(MinimalPalette.soft)
                            .padding(.vertical, 28)
                    } else {
                        ForEach(Array(store.logs.reversed().enumerated()), id: \.element.id) { idx, entry in
                            if idx > 0 { MinimalDivider() }
                            HStack(alignment: .top, spacing: 10) {
                                Text(Self.formatter.string(from: entry.timestamp))
                                    .font(.system(size: 10, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(MinimalPalette.soft)
                                Text(entry.message)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(MinimalPalette.ink)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 7)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(MinimalPalette.paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("日志")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(MinimalPalette.ink)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("复制") {
                        MinimalMotion.tap(.light)
                        let text = store.logs
                            .map { "[\(Self.formatter.string(from: $0.timestamp))] \($0.message)" }
                            .joined(separator: "\n")
                        UIPasteboard.general.string = text
                        store.lastBanner = (false, "已复制全部日志")
                    }
                    .font(.system(size: 12))
                    .buttonStyle(.glass)

                    Button("清空") {
                        MinimalMotion.tap(.light)
                        store.clearLogs()
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(MinimalPalette.danger)
                    .buttonStyle(.glass)
                }
            }
        }
    }
}
