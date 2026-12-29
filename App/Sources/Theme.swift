import SwiftUI

/// Each colour means ONE thing in the whole app (see Signs in this app).
enum Theme {
    /// Lens and focus: the chosen lens, the focus square, "Locked" (white since 0.2; yellow means main buttons only).
    static let lens = Color.white
    /// Flash on.
    static let flash = Color(red: 0.96, green: 0.62, blue: 0.10)
    /// Timed shooting: timer, countdown, time-lapse.
    static let timer = Color(red: 1.00, green: 0.45, blue: 0.15)
    /// Recording a video.
    static let record = Color(red: 0.95, green: 0.20, blue: 0.20)
    /// Too bright (stripes).
    static let bright = Color(red: 1.00, green: 0.35, blue: 0.70)
    /// Sharp (sharpness marks).
    static let sharp = Color(red: 0.25, green: 0.62, blue: 1.00)
    /// Straight (level).
    static let level = Color(red: 0.25, green: 0.82, blue: 0.40)
    /// Pro, set by hand.
    static let pro = Color(red: 0.62, green: 0.42, blue: 0.95)
    /// Movement shutter (0.6): the watched box and its words. Indigo; nothing else is indigo.
    static let motion = Color(red: 0.36, green: 0.36, blue: 0.92)
    /// 0.8: the three headings of the right side. Heading colours only tell the groups apart.
    static let groupShot = Color(red: 0.98, green: 0.73, blue: 0.09)
    static let groupSelf = Color(red: 0.36, green: 0.84, blue: 0.48)
    static let groupTools = Color(red: 0.70, green: 0.52, blue: 1.00)
    /// Main buttons: Connect, Save to Photos — Kodak yellow with Kodak red words (0.2).
    static let main = Color(red: 0.98, green: 0.73, blue: 0.09)
    static let mainWords = Color(red: 0.86, green: 0.14, blue: 0.16)

    static func named(_ name: String?) -> Color {
        switch name {
        case "lens": .primary
        case "flash": flash
        case "timer": timer
        case "record": record
        case "bright": bright
        case "sharp": sharp
        case "level": level
        case "pro", "proPurple": pro
        case "main": main
        default: .gray
        }
    }
}

/// A full-colour main button (never grey).
struct MainButtonStyle: ButtonStyle {
    var colour: Color = Theme.main
    var words: Color? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(words ?? (colour == Theme.main ? Theme.mainWords : .white))
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(colour.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
    }
}

/// A small dark pill over the live picture.
struct Pill: View {
    let text: String
    var symbol: String? = nil
    var tint: Color = .white
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(.black.opacity(0.6), in: Capsule())
    }
}
