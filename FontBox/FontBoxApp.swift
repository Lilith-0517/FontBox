//
//  FontBoxApp.swift
//  FontBox
//

import SwiftUI

@main
struct FontBoxApp: App {
    @StateObject private var store = FontPackStore.shared

    init() {
        // 在此处替换为你的 FontBackendProtocol 实现：
        // FontBackendRegistry.shared.backend = MyCustomFontBackend()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}
