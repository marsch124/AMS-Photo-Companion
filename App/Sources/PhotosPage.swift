import SwiftUI

#if os(iOS)
import UIKit
#else
import AppKit
#endif

enum PlatformImage {
    static func load(_ url: URL) -> Image? {
        #if os(iOS)
        guard let i = UIImage(contentsOfFile: url.path) else { return nil }
        return Image(uiImage: i)
        #else
        guard let i = NSImage(contentsOf: url) else { return nil }
        return Image(nsImage: i)
        #endif
    }
}

/// This session's photos from the iPhone, a big view, Save to Photos and Share.
struct PhotosPage: View {
    @Bindable var model: RemoteModel
    @Environment(\.dismiss) private var dismiss
    @State private var open: RemoteModel.Received?
    @State private var sorting = ProcessInfo.processInfo.arguments.contains("-demoSort")  // guide picture

    var body: some View {
        NavigationStack {
            Group {
                if model.photos.isEmpty {
                    ContentUnavailableView("No photos yet", systemImage: "photo.on.rectangle",
                                           description: Text("Photos you take appear here right away. They are also in the iPhone's Photos."))
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 4)], spacing: 4) {
                            ForEach(model.photos) { p in
                                Button { open = p } label: {
                                    Color.clear.aspectRatio(1, contentMode: .fit)
                                        .overlay { PlatformImage.load(p.url)?.resizable().scaledToFill() }
                                        .clipped()
                                        .overlay(alignment: .bottomTrailing) {
                                            if p.saved { Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, Theme.main).padding(4) }
                                        }
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button { model.useAsGhost(p) } label: { Label("Use as ghost", systemImage: "photo.on.rectangle") }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Photos")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("photosDone") }
                ToolbarItem(placement: .automatic) {
                    Button { sorting = true } label: { Label("Sort", systemImage: "rectangle.stack").labelStyle(.titleAndIcon) }
                        .disabled(model.photos.isEmpty)
                        .accessibilityIdentifier("sortButton")
                }
                ToolbarItem(placement: .automatic) {
                    Toggle("Save every photo here too", isOn: $model.saveEverything).toggleStyle(.switch).tint(Theme.main)
                }
            }
            .sheet(item: $open) { p in PhotoBig(model: model, photo: p) }
            .onAppear { if ProcessInfo.processInfo.arguments.contains("-demoBig") { open = model.photos.first } }  // check picture
            .sheet(isPresented: $sorting) { SortPage(model: model) }
        }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 480)
        #endif
    }
}

struct PhotoBig: View {
    let model: RemoteModel
    /// The photo on show; the arrows change it (0.7).
    @State private var photo: RemoteModel.Received
    @Environment(\.dismiss) private var dismiss

    init(model: RemoteModel, photo: RemoteModel.Received) {
        self.model = model
        _photo = State(initialValue: photo)
    }

    var body: some View {
        NavigationStack {
            PhotoViewer(model: model, photo: photo) { photo = $0 }
                // 0.9: Bin here too, top right on the photo as over the live picture; the next photo takes its
                // place, the last one closes the page. Without the iPhone it could not be told: grey.
                .overlay(alignment: .topTrailing) {
                    BinButton(off: !model.connected) {
                        if let next = model.binAndStep(photo) { photo = next } else { dismiss() }
                    }
                    .padding(8)
                    .accessibilityIdentifier("bigBin")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
                .navigationTitle(photo.name)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                    ToolbarItem(placement: .automatic) {
                        Button { model.useAsGhost(photo); dismiss() } label: { Label("Use as ghost", systemImage: "photo.on.rectangle").labelStyle(.titleAndIcon) }
                            .accessibilityIdentifier("useAsGhost")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: photo.url) { Label("Share", systemImage: "square.and.arrow.up").labelStyle(.titleAndIcon) }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        let saved = model.photos.first(where: { $0.id == photo.id })?.saved ?? false
                        Button(saved ? "Saved" : "Save to Photos") { model.save(photo) }
                            .buttonStyle(MainButtonStyle())
                            .disabled(saved)
                            .accessibilityIdentifier("saveToPhotos")
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 800, minHeight: 600)
        #endif
    }
}
