import PhotoCore
import SwiftUI

/// Settings: version, How it works, What's new, Signs in this app, and the few choices.
struct SettingsView: View {
    let remote: RemoteModel?
    @Environment(\.dismiss) private var dismiss
    @AppStorage("dimWhileSteered") private var dim = true
    @AppStorage("saveEverything") private var saveEverything = false
    @State private var path: [String] = ProcessInfo.processInfo.arguments.contains("-demoGuide") ? ["guide"]
        : ProcessInfo.processInfo.arguments.contains("-demoSigns") ? ["signs"] : []

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    LabeledContent("Version", value: "\(Guide.appVersion) (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? Guide.build))")
                        .accessibilityIdentifier("versionLine")
                    NavigationLink { HowItWorksView() } label: { Label("How it works", systemImage: "book") }
                        .accessibilityIdentifier("howItWorks")
                    NavigationLink { WhatsNewView() } label: { Label("What's new", systemImage: "sparkles") }
                        .accessibilityIdentifier("whatsNew")
                    NavigationLink { SignsView() } label: { Label("Signs in this app", systemImage: "info.circle") }
                        .accessibilityIdentifier("signs")
                }
                if let remote {
                    Section {
                        Toggle("Save every photo here too", isOn: Binding(get: { remote.saveEverything }, set: { remote.saveEverything = $0 }))
                            .tint(Theme.main)
                        Toggle("Shutter sound", isOn: Binding(get: { remote.shutterSound }, set: { remote.shutterSound = $0 }))
                            .tint(Theme.main)
                            .accessibilityIdentifier("shutterSound")
                        Picker("After each photo", selection: Binding(get: { remote.afterPhoto }, set: { remote.afterPhoto = $0 })) {
                            ForEach(AfterPhoto.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .accessibilityIdentifier("afterPhoto")
                        Toggle("Warning sounds", isOn: Binding(get: { remote.warningSounds }, set: { remote.warningSounds = $0 }))
                            .tint(Theme.main)
                            .accessibilityIdentifier("warningSounds")
                    } footer: {
                        Text("Every photo is always saved in the iPhone's Photos. With this on, it is saved here as well. Each photo the iPhone takes blinks the picture white here; with Shutter sound on it also clicks. After each photo: \"Keep it open\" leaves the new photo over the live picture until you press Close — zoom in to check it is sharp, and use the arrows for the photos before it; \"Show for 2 s\" shows it briefly (tap it to hide it). Not during a time-lapse. Warning sounds play once when the iPhone's battery drops to 15 % or it gets hot.")
                    }
                    if remote.connected {
                        Section {
                            Button("Disconnect from the iPhone") { remote.disconnect(); dismiss() }
                        }
                    }
                } else {
                    Section {
                        Toggle("Dim the iPhone while steered", isOn: $dim).tint(Theme.main)
                    } footer: {
                        Text("The picture on the iPhone gets darker while the iPad or Mac is in charge.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            .navigationDestination(for: String.self) { $0 == "signs" ? AnyView(SignsView()) : AnyView(HowItWorksView()) }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("settingsDone") } }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 560)
        #endif
    }
}

struct WhatsNewView: View {
    var body: some View {
        List(Guide.releases) { r in
            Section {
                ForEach(r.lines, id: \.self) { Text($0).font(.subheadline) }
            } header: {
                Text("\(r.version) · \(r.date)")
            }
        }
        .navigationTitle("What's new")
    }
}

struct HowItWorksView: View {
    var body: some View {
        List {
            // 0.6.2: the first line opens the course (a practice screen in the browser).
            Link("Course: learn it with a practice screen", destination: URL(string: "https://claude.ai/artifact/VcrZxU55H27WWyqH76GFNB")!)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.mainWords)
                .accessibilityIdentifier("guide-course")
            ForEach(Guide.parts) { part in
            Section(part.title) {
                if let pic = part.picture { GuidePicture(name: pic) }
                ForEach(Array(part.lines.enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1)").font(.caption.weight(.bold)).foregroundStyle(Theme.mainWords)
                            .frame(width: 18, height: 18).background(Theme.main, in: Circle())
                        Text(line).font(.subheadline)
                    }
                }
            }
            }
        }
        .navigationTitle("How it works")
    }
}

/// A picture of the real screen; light or dark to match. A tap shows it bigger.
struct GuidePicture: View {
    let name: String
    @Environment(\.colorScheme) private var scheme
    @State private var big = false

    var body: some View {
        if let img = image {
            img.resizable().scaledToFit()
                .frame(maxHeight: 220)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .onTapGesture { big = true }
                .sheet(isPresented: $big) {
                    NavigationStack {
                        img.resizable().scaledToFit().padding()
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { big = false } } }
                    }
                    #if os(macOS)
                    .frame(minWidth: 900, minHeight: 650)
                    #endif
                }
        }
    }

    private var image: Image? {
        let n = "guide-\(name)-\(scheme == .dark ? "dark" : "light")"
        #if os(iOS)
        return UIImage(named: n).map(Image.init(uiImage:))
        #else
        return NSImage(named: n).map(Image.init(nsImage:))
        #endif
    }
}

struct SignsView: View {
    var body: some View {
        List(Guide.signs) { s in
            HStack(spacing: 12) {
                Group {
                    if let sym = s.symbol {
                        Image(systemName: sym).foregroundStyle(s.colour.map(Theme.named) ?? .primary)
                    } else {
                        Circle().fill(Theme.named(s.colour)).frame(width: 16, height: 16)
                    }
                }
                .frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).font(.subheadline.weight(.semibold))
                    Text(s.meaning).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Signs in this app")
    }
}
