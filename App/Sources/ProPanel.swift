import PhotoCore
import SwiftUI

/// The Pro panel: ISO, shutter speed, white balance, focus and RAW. Each has Auto; changes apply at once.
struct ProPanel: View {
    static let width: CGFloat = 300
    @Bindable var model: RemoteModel
    @Binding var shown: Bool

    var body: some View {
        let m = model.state.manual
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pro").font(.headline).foregroundStyle(Theme.pro)
                Spacer()
                Button("Done") { shown = false }
                    .buttonStyle(MainButtonStyle(colour: Theme.pro))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("proDone")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    row("ISO", value: ProRules.isoText(m.iso), auto: m.isoAuto, autoSet: { model.send(.iso($0 ? nil : m.iso)) }) {
                        Slider(value: Binding(get: { log(Double(m.iso)) }, set: { v in
                            let iso = Float(exp(v).rounded()); model.state.manual.iso = iso; model.state.manual.isoAuto = false; model.send(.iso(iso))
                        }), in: log(Double(m.isoRange.lowerBound))...log(Double(max(m.isoRange.upperBound, m.isoRange.lowerBound + 1))))
                    }
                    let stops = ProRules.shutterStops(in: m.shutterRange)
                    row("Shutter speed", value: ProRules.shutterText(m.shutter), auto: m.shutterAuto, autoSet: { model.send(.shutterSpeed($0 ? nil : m.shutter)) }) {
                        Slider(value: Binding(get: { Double(stops.firstIndex(where: { $0 >= m.shutter * 0.999 }) ?? 0) }, set: { v in
                            let s = stops[min(max(Int(v.rounded()), 0), stops.count - 1)]
                            model.state.manual.shutter = s; model.state.manual.shutterAuto = false; model.send(.shutterSpeed(s))
                        }), in: 0...Double(max(stops.count - 1, 1)), step: 1)
                    }
                    row("White balance", value: ProRules.kelvinText(m.kelvin), auto: m.whiteBalanceAuto, autoSet: { model.send(.whiteBalance($0 ? nil : m.kelvin)) }) {
                        Slider(value: Binding(get: { Double(m.kelvin) }, set: { v in
                            let k = Float(v); model.state.manual.kelvin = k; model.state.manual.whiteBalanceAuto = false; model.send(.whiteBalance(k))
                        }), in: Double(ProRules.kelvinRange.lowerBound)...Double(ProRules.kelvinRange.upperBound), step: 50)
                    }
                    Button { model.pickingWhite = true; shown = false } label: {
                        Label("Pick white: tap something white in the picture", systemImage: "eyedropper")
                            .font(.footnote)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.pro)
                    .accessibilityIdentifier("pickWhite")
                    row("Focus", value: ProRules.focusText(m.lensPosition), auto: m.focusAuto, autoSet: { model.send(.manualFocus($0 ? nil : m.lensPosition)) }) {
                        Slider(value: Binding(get: { Double(m.lensPosition) }, set: { v in
                            let p = Float(v); model.state.manual.lensPosition = p; model.state.manual.focusAuto = false; model.send(.manualFocus(p))
                        }), in: 0...1)
                    }
                    if model.state.rawAvailable {
                        Toggle(isOn: Binding(get: { model.state.raw }, set: { model.send(.raw($0)) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("RAW")
                                Text("Kept on the iPhone; this screen gets the normal copy.").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .tint(Theme.pro)
                        .accessibilityIdentifier("rawToggle")
                    }
                    Button("All automatic") { model.send(.allAuto) }
                        .buttonStyle(MainButtonStyle(colour: Theme.pro))
                        .accessibilityIdentifier("allAuto")
                }
            }
        }
        .padding(14)
        .frame(width: ProPanel.width)
        .frame(maxHeight: .infinity)
        .background(.regularMaterial)
        .accessibilityIdentifier("proPanel")
    }

    private func row<S: View>(_ title: String, value: String, auto: Bool, autoSet: @escaping (Bool) -> Void,
                              @ViewBuilder slider: () -> S) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(auto ? "Auto" : value).font(.subheadline.monospacedDigit()).foregroundStyle(auto ? Color.secondary : Theme.pro)
            }
            HStack(spacing: 8) {
                Toggle("Auto", isOn: Binding(get: { auto }, set: autoSet))
                    .toggleStyle(.button)
                    .tint(Theme.pro)
                    .controlSize(.small)
                slider().tint(Theme.pro).opacity(auto ? 0.5 : 1)
            }
        }
    }
}
