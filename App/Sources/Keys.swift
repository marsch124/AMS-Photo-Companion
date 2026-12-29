import GameController
import Observation
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// 0.9: is there a real keyboard? Then the buttons that have a key show it (always on the Mac).
@Observable @MainActor
final class Keys {
    static let shared = Keys()
    private(set) var present: Bool

    private init() {
        #if os(macOS)
        present = true
        #else
        present = GCKeyboard.coalesced != nil || ProcessInfo.processInfo.arguments.contains("-demoKeys")
        let center = NotificationCenter.default
        center.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.present = true }
        }
        center.addObserver(forName: .GCKeyboardDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.present = GCKeyboard.coalesced != nil }
        }
        #endif
    }
}

/// The remote screen's own keys (Space, Delete) must do nothing while a sheet lies over it.
@MainActor
enum Front {
    static var covered: Bool {
        #if os(iOS)
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.isKeyWindow && $0.rootViewController?.presentedViewController != nil }
        #else
        // The window the keys go to: a sheet itself, or a window with a sheet on it.
        NSApp.keyWindow.map { $0.sheetParent != nil || $0.attachedSheet != nil } ?? false
        #endif
    }
}

/// A key, drawn inside the button it belongs to.
struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 16)
            .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)
    }
}
