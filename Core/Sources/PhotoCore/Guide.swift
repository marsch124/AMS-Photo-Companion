import Foundation

/// The single source for the version the app shows, "What's new", "How it works" and "Signs in this app".
public enum Guide {
    public static let appVersion = "0.1"
    public static let build = "1"

    public struct Release: Identifiable, Sendable {
        public let version: String
        public let date: String
        public let lines: [String]
        public var id: String { version }
    }

    /// One part of How it works: a picture of the real screen (light and dark) and a few one-sentence lines.
    /// `picture` is the asset name without "-light"/"-dark"; the lines are numbered to match circles on busy pictures.
    public struct Part: Identifiable, Sendable {
        public let title: String
        public let picture: String?
        public let lines: [String]
        public var id: String { title }
    }

    /// One mark or colour that means something, with its meaning in a few plain words.
    public struct Sign: Identifiable, Sendable {
        /// An SF Symbol name, or nil when the sign is a colour.
        public let symbol: String?
        /// A colour name from Theme (e.g. "shutter", "pro") when the sign is a colour.
        public let colour: String?
        public let name: String
        public let meaning: String
        public var id: String { name }
    }

    public static let releases: [Release] = [
        Release(version: "0.1 (build 1)", date: "29 Nov 2026", lines: [
            "New: one app on iPhone, iPad and Mac. The iPhone is the camera; the iPad or Mac shows its live picture and steers everything.",
            "New: the devices link straight to each other, like AirDrop. No Wi-Fi network is needed; Wi-Fi and Bluetooth must be on and the devices close together. The iPad or Mac finds the iPhone by itself and reconnects to the last one.",
            "New: a page \"Looking for your iPhone…\" with two steps and a list of iPhones found, each with a Connect button.",
            "New: the live picture fills the left of the iPad or Mac screen, about a quarter of a second behind the real thing.",
            "New: tap the picture to set focus and brightness at that point (yellow square). Press and hold to lock them (yellow \"Locked\"); tap again to unlock.",
            "New: pinch or use the zoom slider to zoom. Lens buttons .5, 1×, 2 and 5 show only what your iPhone has; the chosen one is yellow.",
            "New: a \"Brighter / darker\" slider from −3 to +3.",
            "New: battery pill (\"iPhone 82%\", \"Battery low\" under 20 %, a plug while charging) and heat pill (\"Warm\", \"Hot\"). When hot, the live picture gets less sharp so the iPhone can keep going.",
            "New: Flash (Off, Auto, On), Timer (Off, 3 s, 10 s), Burst (10 photos in a row) and Live Photo (only on iPhones that can).",
            "New: the big shutter. White ring for photos, red for video, orange for time-lapse. The switch under it chooses Photo, Video or Time-lapse.",
            "New: timer countdown as a big orange number in the middle of both screens. Press the shutter again to cancel.",
            "New: Video. The shutter starts and stops it; a red pill shows \"Recording 0:42\". The video is saved in the iPhone's Photos and is not sent to the iPad.",
            "New: Time-lapse every 2 s, 5 s, 10 s, 30 s, 1 min or 5 min. The pill shows \"Time-lapse · 12 taken · next in 3 s\".",
            "New: Helpers menu with five switches: Grid, Level, Sharpness marks, Too-bright stripes and Brightness graph.",
            "New: the level line turns green and says \"Straight\" within 1°; otherwise it shows the degrees.",
            "New: Pro panel with ISO, Shutter speed, White balance (2500 to 9000 K), Focus (Very close to Far) and RAW, each with its own Auto switch. Changes apply at once. \"All automatic\" resets everything. A purple dot on the Pro button shows that something is set by hand.",
            "New: every photo is saved in the iPhone's Photos and a full copy shows up on the iPad or Mac right away, with a small picture in the column that opens Photos.",
            "New: a Photos page with this session's photos, a big view, \"Save to Photos\" and Share.",
            "New: Settings with version, How it works, What's new, Signs in this app, \"Save every photo here too\" (iPad and Mac, off at first) and \"Dim the iPhone while steered\" (iPhone, on at first).",
            "New: on the iPhone, alone: the camera full screen with its own shutter and lens buttons. When steered: a dimmed picture, the label \"Steered by iPad\" (or Mac), the countdown, the recording time, the photos taken and a Disconnect button.",
            "New: no account, nothing leaves your two devices.",
            "Limits: the app must stay open on the iPhone, or Apple stops the camera. The iPhone screen stays awake; plug it in for long sessions.",
            "Limits: no Night mode and no Photographic Styles; Apple keeps them for its own Camera app.",
            "Limits: RAW and 48 MP only on iPhones that have them. RAW stays on the iPhone; the iPad or Mac gets the normal copy.",
        ]),
    ]

    public static let parts: [Part] = [
        Part(title: "Connect", picture: "connect", lines: [
            "Open AMS Photo on the iPhone and on the iPad or Mac.",
            "Keep them close, with Wi-Fi and Bluetooth on. No Wi-Fi network is needed.",
            "Tap Connect beside your iPhone in the list.",
            "Next time it connects by itself.",
        ]),
        Part(title: "The live picture", picture: "remote", lines: [
            "The iPhone's picture is on the left, a quarter of a second behind.",
            "Tap the picture to set focus and brightness there.",
            "Press and hold to lock them; tap again to unlock.",
            "Pinch, the lens buttons or the slider change the zoom.",
            "The sun slider makes the picture brighter or darker.",
        ]),
        Part(title: "Taking pictures", picture: "shooting", lines: [
            "The big shutter takes the photo, or starts and stops a video or time-lapse.",
            "The switch under it chooses Photo, Video or Time-lapse.",
            "Flash, Timer, Burst and Live Photo are above it.",
            "A timer shows a big orange countdown; press the shutter to cancel.",
            "Time-lapse takes one photo every 2 s up to every 5 min.",
        ]),
        Part(title: "Helpers", picture: "helpers", lines: [
            "Open the Helpers menu and switch on what you want.",
            "Grid shows thirds; Level turns green when straight.",
            "Blue points show what is sharp.",
            "Pink stripes show what is too bright.",
            "The small graph shows dark to bright.",
        ]),
        Part(title: "Pro", picture: "pro", lines: [
            "Pro opens a panel on the right; Done closes it.",
            "Set ISO, shutter speed, white balance and focus by hand.",
            "Each one has Auto; changes apply at once.",
            "RAW only appears on iPhones that can.",
            "All automatic puts everything back.",
        ]),
        Part(title: "Your photos", picture: "photos", lines: [
            "Every photo is saved in the iPhone's Photos.",
            "A full copy appears on the iPad or Mac right away.",
            "The Photos page shows this session; tap one to see it big.",
            "Save to Photos or Share from there.",
            "A setting can save every photo on the iPad or Mac too.",
        ]),
        Part(title: "On the iPhone", picture: "iphone", lines: [
            "Alone, the iPhone is a normal camera with its own shutter.",
            "When steered, the picture dims and says \"Steered by iPad\".",
            "It shows the countdown, recording time and photos taken.",
            "Disconnect gives the iPhone back to you.",
        ]),
        Part(title: "Good to know", picture: nil, lines: [
            "Keep the app open on the iPhone; Apple stops the camera otherwise.",
            "Plug the iPhone in for long sessions; it gets warm.",
            "No Night mode and no Photographic Styles.",
            "RAW and 48 MP only on iPhones that have them.",
            "Videos stay in the iPhone's Photos.",
        ]),
    ]

    public static let signs: [Sign] = [
        Sign(symbol: "bolt.fill", colour: nil, name: "Flash", meaning: "Off, Auto or On; amber when on."),
        Sign(symbol: "timer", colour: nil, name: "Timer", meaning: "Waits 3 or 10 seconds before the photo."),
        Sign(symbol: "square.stack.3d.up", colour: nil, name: "Burst", meaning: "10 photos in a row."),
        Sign(symbol: "livephoto", colour: nil, name: "Live Photo", meaning: "A photo with a moment of movement; yellow when on."),
        Sign(symbol: "square.grid.3x3", colour: nil, name: "Helpers", meaning: "Opens the menu with grid, level and the other helpers."),
        Sign(symbol: "slider.horizontal.3", colour: nil, name: "Pro", meaning: "Opens ISO, shutter speed, white balance and focus."),
        Sign(symbol: "circle", colour: nil, name: "Shutter ring", meaning: "Takes the photo, or starts and stops video and time-lapse."),
        Sign(symbol: "viewfinder", colour: nil, name: "Yellow square", meaning: "Where focus and brightness are set."),
        Sign(symbol: "lock.fill", colour: nil, name: "Locked", meaning: "Focus and brightness are held until you tap again."),
        Sign(symbol: "camera.lens", colour: nil, name: "Lens button with ×", meaning: "The lens in use, for example 2×."),
        Sign(symbol: "battery.50", colour: nil, name: "Battery", meaning: "The iPhone's charge; a plug means it is charging."),
        Sign(symbol: "thermometer.medium", colour: nil, name: "Heat", meaning: "Warm or Hot; when hot the picture gets less sharp."),
        Sign(symbol: "record.circle", colour: nil, name: "Recording", meaning: "A video is being recorded; the time runs beside it."),
        Sign(symbol: nil, colour: "pro", name: "Purple dot", meaning: "Something is set by hand in Pro."),
        Sign(symbol: nil, colour: "lens", name: "Yellow", meaning: "Lens and focus: lens buttons, focus square, Locked."),
        Sign(symbol: nil, colour: "flash", name: "Amber", meaning: "Flash is on."),
        Sign(symbol: nil, colour: "timer", name: "Orange", meaning: "Timed shooting: timer, countdown, time-lapse."),
        Sign(symbol: nil, colour: "record", name: "Red", meaning: "A video is being recorded."),
        Sign(symbol: nil, colour: "bright", name: "Pink", meaning: "Stripes on parts that are too bright."),
        Sign(symbol: nil, colour: "sharp", name: "Blue", meaning: "Points on sharp edges."),
        Sign(symbol: nil, colour: "level", name: "Green", meaning: "The iPhone is straight."),
        Sign(symbol: nil, colour: "proPurple", name: "Purple", meaning: "Pro: set by hand."),
        Sign(symbol: nil, colour: "main", name: "Indigo", meaning: "Main buttons, like Connect and Save to Photos."),
    ]
}
