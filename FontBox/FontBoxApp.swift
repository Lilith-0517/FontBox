//
//  FontBoxApp.swift
//  FontBox
//

import SwiftUI
import UIKit

@main
struct FontBoxApp: App {
    @StateObject private var store = FontPackStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        FontBackendRegistry.shared.backend = LaraFontBackend.shared

        // scenePhase can stop delivering .active after lock/multitasking
        // cycles on iOS 27, so drive the same lifecycle handlers from
        // UIApplication notifications too; the backend dedupes both sources.
        let nc = NotificationCenter.default
        _ = nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in LaraFontBackend.shared.handleLifecycle(.active) }
        }
        _ = nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in LaraFontBackend.shared.handleLifecycle(.inactive) }
        }
        _ = nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in LaraFontBackend.shared.handleLifecycle(.background) }
        }
        _ = nc.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in LaraFontBackend.shared.terminateForLifecycle() }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active: LaraFontBackend.shared.handleLifecycle(.active)
                    case .inactive: LaraFontBackend.shared.handleLifecycle(.inactive)
                    case .background: LaraFontBackend.shared.handleLifecycle(.background)
                    @unknown default: break
                    }
                }
        }
    }
}
