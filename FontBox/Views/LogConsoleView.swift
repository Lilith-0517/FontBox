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
            List {
                if store.logs.isEmpty {
                    Text("暂无日志记录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.logs.reversed()) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Text(Self.formatter.string(from: entry.timestamp))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(entry.message)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("运行日志")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("复制") {
                        let text = store.logs
                            .map { "[\(Self.formatter.string(from: $0.timestamp))] \($0.message)" }
                            .joined(separator: "\n")
                        UIPasteboard.general.string = text
                        store.lastBanner = (false, "已复制全部日志")
                    }
                    Button("清空", role: .destructive) {
                        store.clearLogs()
                    }
                }
            }
        }
    }
}
