import PhotoCore
import SwiftUI

// 0.6 on the remote: marks over the live picture, the strip under it, the Sort page.

/// Marks over the live picture (size = the picture): ghost, watched box, followed box, steadiness meter.
struct Overlay06: View {
    let model: RemoteModel
    let size: CGSize

    var body: some View {
        let s = model.state
        ZStack(alignment: .topLeading) {
            if let g = model.ghost, let img = PlatformImage.load(g) {
                img.resizable().scaledToFit()
                    .frame(width: size.width, height: size.height)
                    .opacity(model.ghostOpacity)
                    .accessibilityIdentifier("ghostImage")
            }
            if s.mode == .photo, let w = s.motionWatch {
                BoxMark(box: w.box, size: size, colour: Theme.motion, dashed: true, label: "Movement")
                    .accessibilityIdentifier("motionBox")
            }
            if let t = s.tracking {
                BoxMark(box: t, size: size, colour: .white, dashed: false, label: nil)
                    .accessibilityIdentifier("trackBox")
            }
            if let st = s.steadiness {
                VStack(alignment: .trailing, spacing: 3) {
                    Capsule().fill(.white.opacity(0.25)).frame(width: 60, height: 4)
                        .overlay(alignment: .leading) {
                            Capsule().fill(st >= StillRules.stillEnough ? Theme.level : .white).frame(width: 60 * st, height: 4)
                        }
                    Text(StillRules.word(st)).font(.caption2.weight(.semibold))
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.white)
                .frame(width: size.width, height: size.height, alignment: .topTrailing)
                .padding(10)
                .frame(width: size.width, height: size.height, alignment: .topTrailing)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stillMeter")
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

struct BoxMark: View {
    let box: Box
    let size: CGSize
    let colour: Color
    let dashed: Bool
    let label: String?
    var body: some View {
        let r = CGRect(x: box.x * size.width, y: box.y * size.height, width: box.w * size.width, height: box.h * size.height)
        ZStack(alignment: .topLeading) {
            Rectangle().stroke(colour, style: StrokeStyle(lineWidth: 2, dash: dashed ? [7, 4] : []))
                .frame(width: r.width, height: r.height)
            if let label {
                Text(label).font(.caption2.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(colour, in: Capsule())
                    .offset(x: 4, y: -9)
            }
        }
        .offset(x: r.minX, y: r.minY)
    }
}

/// Drag a box on the live picture (movement shutter).
struct DrawLayer: View {
    let model: RemoteModel
    let size: CGSize
    @State private var start: CGPoint?
    @State private var now: CGPoint?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.white.opacity(0.001)
            if let a = start, let b = now {
                let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
                Rectangle().stroke(Theme.motion, style: StrokeStyle(lineWidth: 2, dash: [7, 4]))
                    .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 6)
            .onChanged { v in start = v.startLocation; now = v.location }
            .onEnded { v in
                let a = v.startLocation, b = v.location
                start = nil; now = nil
                guard size.width > 0, size.height > 0 else { return }
                let box = Box(x: Double(min(a.x, b.x) / size.width), y: Double(min(a.y, b.y) / size.height),
                              w: Double(abs(a.x - b.x) / size.width), h: Double(abs(a.y - b.y) / size.height)).clamped
                model.drawingMotion = false
                model.send(.motionWatch(MotionWatch(box: box, sensitivity: model.state.motionWatch?.sensitivity ?? 2)))
            })
        .accessibilityIdentifier("motionDrawLayer")
    }
}

/// The strip under the picture: says what to do, and has the stop buttons, ghost and blur sliders, the bin line.
struct Strip06: View {
    @Bindable var model: RemoteModel
    @State private var blurValue = BlurRules.standard

    var body: some View {
        let s = model.state
        let rows = VStack(spacing: 6) {
            if model.drawingMotion {
                row("Drag a box where something will move", symbol: "figure.walk.motion", tint: Theme.motion, id: "motionHint") {
                    small("Cancel", id: "motionCancel") { model.drawingMotion = false }
                }
            }
            if s.mode == .photo, let w = s.motionWatch {
                row("Takes a photo when something moves in the box", symbol: "figure.walk.motion", tint: Theme.motion, id: "motionRow") {
                    Menu {
                        Picker("Sensitivity", selection: Binding(get: { w.sensitivity }, set: { model.send(.motionWatch(MotionWatch(box: w.box, sensitivity: $0))) })) {
                            ForEach([1, 2, 3], id: \.self) { Text(MotionRules.title($0)).tag($0) }
                        }
                    } label: {
                        Text(MotionRules.title(w.sensitivity)).font(.footnote.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Theme.motion.opacity(0.3), in: Capsule())
                    }
                    .accessibilityIdentifier("motionSensitivity")
                    small("Stop", id: "motionStop") { model.send(.motionWatch(nil)) }
                }
            }
            if model.following && s.tracking == nil {
                row("Tap what focus should follow", symbol: "scope", tint: .white, id: "followHint") {
                    small("Cancel", id: "followCancel") { model.following = false }
                }
            }
            if s.tracking != nil {
                row("Focus follows the white box", symbol: "scope", tint: .white, id: "followRow") {
                    small("Stop following", id: "stopFollowing") { model.send(.stopTracking) }
                }
            }
            if model.ghost != nil {
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle")
                    Text("Ghost").font(.footnote.weight(.semibold))
                    Slider(value: $model.ghostOpacity, in: 0.05...0.9).tint(.white).frame(maxWidth: 220)
                        .accessibilityIdentifier("ghostSlider")
                    Text("\(Int((model.ghostOpacity * 100).rounded())) %").font(.footnote.monospacedDigit())
                    Spacer()
                    small("Ghost off", id: "ghostOff") { model.clearGhost() }
                }
            }
            if s.mode == .photo, (s.kind ?? .normal) == .normal, let b = s.blur, s.blurAvailable == true {
                HStack(spacing: 8) {
                    Image(systemName: "camera.aperture")
                    Text("Blur").font(.footnote.weight(.semibold))
                    Slider(value: $blurValue, in: 0...1) { editing in
                        if !editing { model.send(.blur(blurValue)) }
                    }
                    .tint(.white).frame(maxWidth: 220)
                    .accessibilityIdentifier("blurSlider")
                    Text("\(Int((blurValue * 100).rounded())) %").font(.footnote.monospacedDigit())
                    Spacer()
                }
                .onAppear { blurValue = b }
            }
            if let n = s.binned, n > 0 {
                row(BinRules.lineHere(n), symbol: "trash", tint: .white, id: "binnedLine") {
                    small("Delete on iPhone", id: "deleteBinned") { model.send(.deleteBinned) }
                    small("Keep them", id: "keepBinned") { model.send(.keepBinned) }
                }
            }
        }
        let photo = s.mode == .photo
        if model.drawingMotion || (photo && s.motionWatch != nil) || model.following || s.tracking != nil || model.ghost != nil
            || (photo && s.blur != nil && s.blurAvailable == true && (s.kind ?? .normal) == .normal) || (s.binned ?? 0) > 0 {
            rows
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(Color(white: 0.11))
        }
    }

    private func row<T: View>(_ text: String, symbol: String, tint: Color, id: String, @ViewBuilder buttons: () -> T) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).font(.footnote.weight(.semibold)).foregroundStyle(tint)
            Spacer()
            buttons()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }

    private func small(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.bordered).controlSize(.small).tint(.white)
            .accessibilityIdentifier(id)
    }
}

/// Keep or bin: one photo big, Keep or Bin (or swipe).
struct SortPage: View {
    let model: RemoteModel
    @Environment(\.dismiss) private var dismiss
    @State private var queue: [RemoteModel.Received] = []
    @State private var index = 0
    @State private var started = false
    @State private var drag: CGFloat = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                if index < queue.count {
                    let p = queue[index]
                    Text("\(index + 1) of \(queue.count)").font(.headline.monospacedDigit())
                        .accessibilityIdentifier("sortCounter")
                    (PlatformImage.load(p.url) ?? Image(systemName: "photo"))
                        .resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(x: drag).rotationEffect(.degrees(Double(drag) / 30))
                        .overlay(alignment: .top) {
                            if drag != 0 {
                                Text(drag > 0 ? "Keep" : "Bin").font(.title3.weight(.bold))
                                    .padding(.horizontal, 12).padding(.vertical, 4)
                                    .background(.black.opacity(0.6), in: Capsule())
                            }
                        }
                        .gesture(DragGesture()
                            .onChanged { drag = $0.translation.width }
                            .onEnded { v in
                                let w = v.translation.width
                                withAnimation(.snappy) { drag = 0 }
                                if w < -80 { bin() } else if w > 80 { keep() }
                            })
                    Text("Swipe left to bin, right to keep").font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 14) {
                        Button { bin() } label: { Label("Bin", systemImage: "trash").font(.headline).frame(minWidth: 110) }
                            .buttonStyle(.bordered).controlSize(.large).tint(.white)
                            .keyboardShortcut(.leftArrow, modifiers: [])
                            .accessibilityIdentifier("sortBin")
                        Button { keep() } label: { Label("Keep", systemImage: "checkmark").frame(minWidth: 110) }
                            .buttonStyle(MainButtonStyle())
                            .keyboardShortcut(.rightArrow, modifiers: [])
                            .accessibilityIdentifier("sortKeep")
                    }
                } else {
                    ContentUnavailableView(queue.isEmpty ? "No photos to sort" : "All sorted", systemImage: "checkmark.circle",
                                           description: Text("Binned photos are removed here; the iPhone offers to delete them."))
                        .accessibilityIdentifier("sortDone")
                }
            }
            .padding(12)
            .navigationTitle("Sort")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("sortFinish")
                }
            }
            .onAppear {
                guard !started else { return }
                started = true
                queue = model.photos.filter { !model.kept.contains($0.id) }
            }
        }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 560)
        #endif
    }

    private func keep() {
        guard index < queue.count else { return }
        model.kept.insert(queue[index].id)
        index += 1
    }

    private func bin() {
        guard index < queue.count else { return }
        model.bin(queue[index])
        index += 1
    }
}
