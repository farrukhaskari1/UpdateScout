import SwiftUI
import AppKit
import Testing
@testable import UpdateScout

/// A small off-screen layout regression check. No package commands are executed.
struct InterfaceTests {
    @Test @MainActor func dashboardAndMenuFit() throws {
        _ = NSApplication.shared
        let store = UpdateStore()
        let views: [(String, AnyView, CGFloat, CGFloat)] = [
            ("menu", AnyView(MenuView()), 420, 420),
            ("dashboard", AnyView(DashboardView()), 1000, 680),
            ("dashboard-dark", AnyView(DashboardView()), 1000, 680),
            ("menu-dark", AnyView(MenuView()), 420, 420),
            ("home", AnyView(HomeView { _ in }), 700, 560),
            ("updates", AnyView(HomeView(mode: .all) { _ in }), 700, 560),
            ("privacy", AnyView(PrivacyView()), 680, 520),
            ("history", AnyView(HistoryView()), 680, 520),
            ("security", AnyView(SecurityView()), 680, 520),
            ("settings", AnyView(SettingsPane()), 680, 520),
            ("home-dark", AnyView(HomeView { _ in }), 700, 560)
        ]
        for (name, view, width, height) in views {
            let host = NSHostingView(rootView: view.environmentObject(store))
            host.appearance = NSAppearance(named: name.hasSuffix("-dark") ? .darkAqua : .aqua)
            host.frame = NSRect(x: 0, y: 0, width: width, height: height)
            host.layoutSubtreeIfNeeded()
            #expect(host.fittingSize.width.isFinite)
            #expect(host.fittingSize.height > 0, "Zero height for \(name)")
            if let folder = ProcessInfo.processInfo.environment["SCOUT_PREVIEWS"] {
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let bytes = try #require(bitmap.representation(using: .png, properties: [:]))
                try bytes.write(to: URL(fileURLWithPath: folder).appending(path: name + ".png"))
            }
        }
    }
}
