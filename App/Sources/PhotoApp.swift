import SwiftUI

/// One app: on the iPhone it is the camera, on the iPad and the Mac it shows the live picture and steers.
/// Launch words for tests and guide pictures: -demo (invented picture, no iPhone needed), -demoLooking, -demoSteered.
@main
struct PhotoApp: App {
    private let demo = ProcessInfo.processInfo.arguments.contains("-demo")

    var body: some Scene {
        WindowGroup {
            Root(demo: demo)
                // A Stream Deck link must not open a second window on the Mac.
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }
        .handlesExternalEvents(matching: ["*"])
        #if os(macOS)
        .defaultSize(width: 1200, height: 800)
        #endif
    }
}

struct Root: View {
    let demo: Bool
    @Environment(\.scenePhase) private var phase

    #if os(iOS)
    @State private var engine = CameraEngine()
    @State private var remote: RemoteModel?
    private var isCamera: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    #else
    @State private var remote: RemoteModel?
    #endif

    var body: some View {
        Group {
            #if os(iOS)
            if isCamera {
                CameraScreen(engine: engine, demo: demo)
                    .onAppear {
                        if demo {
                            engine.state.lenses = [.init(factor: 0.5), .init(factor: 1), .init(factor: 2), .init(factor: 5)]
                            engine.state.photosTaken = 3
                            engine.steered = ProcessInfo.processInfo.arguments.contains("-demoSteered")
                        } else {
                            engine.start()
                        }
                    }
                    .onChange(of: phase) { _, p in if p == .active && !demo { engine.resume() } }
            } else {
                remoteView
            }
            #else
            remoteView
            #endif
        }
    }

    @ViewBuilder private var remoteView: some View {
        if let remote {
            RemoteView(model: remote)
                .onOpenURL { remote.open($0) }
        } else {
            Color.black.onAppear { remote = RemoteModel(demo: demo) }
        }
    }
}
