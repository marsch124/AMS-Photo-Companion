import PhotoCore
import SwiftUI

/// The saved setups: kept in iCloud (key "setups"), mirrored on the device.
@Observable
@MainActor
final class SetupStore {
    private(set) var setups: [Setup] = []
    @ObservationIgnored private let key = "setups"
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        reload()
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    /// iCloud first, then this device, then the three starting setups.
    func reload() {
        let data = NSUbiquitousKeyValueStore.default.data(forKey: key) ?? UserDefaults.standard.data(forKey: key)
        if let data, let list = try? JSONDecoder().decode([Setup].self, from: data) {
            setups = list
        } else {
            setups = Setup.starters
        }
    }

    private func store() {
        guard let data = try? JSONEncoder().encode(setups) else { return }
        UserDefaults.standard.set(data, forKey: key)
        NSUbiquitousKeyValueStore.default.set(data, forKey: key)
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    func add(_ s: Setup) { setups.append(s); store() }
    func rename(_ id: UUID, to name: String) {
        guard let i = setups.firstIndex(where: { $0.id == id }) else { return }
        setups[i].name = name; store()
    }
    func delete(at offsets: IndexSet) { setups.remove(atOffsets: offsets); store() }
    func move(from: IndexSet, to: Int) { setups.move(fromOffsets: from, toOffset: to); store() }
}

/// The column button "Setups": tap a setup to apply it, save the current one, edit the list.
struct SetupsMenu: View {
    @Bindable var model: RemoteModel
    @State private var saving = false
    @State private var editing = ProcessInfo.processInfo.arguments.contains("-demoSetups")  // guide picture

    var body: some View {
        Menu {
            ForEach(model.setupStore.setups) { s in
                Button(s.name) { model.apply(s) }
            }
            Divider()
            Button("Save current as…") { saving = true }
                .accessibilityIdentifier("saveSetup")
            Button("Edit setups…") { editing = true }
                .accessibilityIdentifier("editSetups")
        } label: {
            ColumnLabel(symbol: "rectangle.stack", word: "Setups")
        }
        .columnMenu()
        .accessibilityIdentifier("setupsButton")
        .sheet(isPresented: $saving) {
            SetupNameSheet(title: "Save setup", name: "") { name in
                model.setupStore.add(Setup(name: name, from: model.state))
                model.show("Saved setup: \(name)")
            }
        }
        .sheet(isPresented: $editing) { EditSetupsSheet(store: model.setupStore) }
    }
}

/// A name field with Cancel and Save (Escape = Cancel on the Mac).
struct SetupNameSheet: View {
    let title: String
    @State var name: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("Name") {
                    TextField("Name", text: $name, prompt: Text("For example Evening light"))
                        .labelsHidden().textFieldStyle(.seen).multilineTextAlignment(.leading)
                        .accessibilityIdentifier("setupName")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("setupCancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(clean); dismiss() }
                        .disabled(clean.isEmpty)
                        .accessibilityIdentifier("setupSave")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 340, minHeight: 160)
        #else
        .presentationDetents([.height(220)])
        #endif
    }
}

/// The list of setups: swipe to delete, drag to reorder, tap to rename.
struct EditSetupsSheet: View {
    let store: SetupStore
    @Environment(\.dismiss) private var dismiss
    @State private var renaming: Setup?

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.setups) { s in
                    Button { renaming = s } label: {
                        HStack {
                            Text(s.name)
                            Spacer()
                            Text(summary(s)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            if let i = store.setups.firstIndex(where: { $0.id == s.id }) { store.delete(at: IndexSet(integer: i)) }
                        }
                    }
                }
                .onDelete { store.delete(at: $0) }
                .onMove { store.move(from: $0, to: $1) }
                Section {} footer: {
                    Text("Tap a name to rename it. Drag the lines on the right to change the order. Delete: the red button, or right-click on the Mac.")
                }
            }
            .navigationTitle("Setups")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .environment(\.editMode, .constant(.active))
            #endif
            .overlay {
                if store.setups.isEmpty { Text("No setups yet").foregroundStyle(.secondary) }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("setupsDone")
                }
            }
            .accessibilityIdentifier("setupsList")
        }
        .sheet(item: $renaming) { s in
            SetupNameSheet(title: "Rename setup", name: s.name) { store.rename(s.id, to: $0) }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 320)
        #endif
    }

    private func summary(_ s: Setup) -> String {
        var parts = [s.mode == .photo ? s.kind.short : s.mode.title]
        if s.timer > 0 { parts.append("\(s.timer) s") }
        parts.append(s.shape.title)
        if s.zoom != 1 { parts.append(LensRules.label(s.zoom) + "×") }
        return parts.joined(separator: " · ")
    }
}

/// 0.9: Bin on an open photo: the same button over the live picture and in the big photo from Photos.
/// Trash sign, the word, and its key (Delete) when a keyboard is there.
struct BinButton: View {
    /// False while another page's Delete key must win.
    var key = true
    var off = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "trash")
                Text("Bin")
                if Keys.shared.present { KeyCap(text: "\u{232B}") }
            }
            .font(.subheadline.weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 11).frame(height: 28)
            .background(.black.opacity(0.6), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.55), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key ? KeyboardShortcut(.delete, modifiers: []) : nil)
        .disabled(off)
        .opacity(off ? 0.45 : 1)
        .accessibilityLabel("Bin")
    }
}

/// The photo that just arrived, big over the live picture; a tap hides it.
struct ShownPhotoView: View {
    let model: RemoteModel
    /// The Pro panel covers the right 300 points of the picture: the open photo keeps clear of it.
    var proOpen = false

    var body: some View {
        if let p = model.shownPhoto, model.shownStays {
            // 0.7: stays until Close; zoom, move, and the arrows for the photos before it.
            // While Photos or Settings lies over it, its keys rest: that page's own keys must win.
            let keys = !model.showPhotos && !model.showSettings
            PhotoViewer(model: model, photo: p, fresh: model.shownArrivals, keys: keys) { model.showNeighbour($0) }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 12) {
                        // 0.9: Bin, as in Sort: the copy here goes, the iPhone asks before it deletes anything.
                        BinButton(key: keys) { if !Front.covered { model.binAndStep(p) } }
                            .accessibilityIdentifier("viewerBin")
                        Button { model.hideShownPhoto() } label: {
                            Text("Close").font(.subheadline.weight(.bold)).foregroundStyle(Theme.mainWords)
                                .padding(.horizontal, 12).frame(height: 28)
                                .background(Theme.main, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        // With Pro open, Escape closes Pro first; the next Escape closes the photo.
                        .keyboardShortcut(proOpen ? nil : KeyboardShortcut.cancelAction)
                        .accessibilityIdentifier("viewerClose")
                    }
                    .padding(8)
                }
                .padding(.trailing, proOpen ? ProPanel.width : 0)
                .background(.black)
                .transition(.opacity)
        } else if let p = model.shownPhoto {
            Group {
                if let img = PlatformImage.load(p.url) { img.resizable().scaledToFit() } else { Color.clear }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.6), lineWidth: 1))
            .shadow(radius: 12)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.35))
            .contentShape(Rectangle())
            .onTapGesture { model.hideShownPhoto() }
            .transition(.opacity)
            .id(p.id)
            .accessibilityIdentifier("shownPhoto")
        }
    }
}
