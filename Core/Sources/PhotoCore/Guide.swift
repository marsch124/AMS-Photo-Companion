import Foundation

/// The single source for the version the app shows, "What's new", "How it works" and "Signs in this app".
public enum Guide {
    public static let appVersion = "0.6.2"
    public static let build = "8"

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
        Release(version: "0.6.2 (build 8)", date: "8 Dec 2026", lines: [
            "New: How it works starts with a line, \u{201C}Course: learn it with a practice screen\u{201D}, that opens this app\u{2019}s course in the browser. Before: the guide began with the first part. Now: tap the first line and a practice screen opens where you try every part without touching your own settings or photos.",
            "Nothing else changes. Your settings and photos are untouched.",
        ]),
        Release(version: "0.6.1 (build 7)", date: "1 Dec 2026", lines: [
            "Changed: on the Mac, the app\u{2019}s file is now called \u{201C}AMS Camera Companion\u{201D} with spaces, like your other apps, so Finder, Alfred and Spotlight show it that way. Before: AMSPhotoCompanion.",
            "Nothing else changes: your settings and the name on the iPhone and iPad stay the same.",
        ]),
        Release(version: "0.6 (build 6)", date: "29 Nov 2026", lines: [
            "New: Hold-still meter. The Photo kinds (HDR, Focus stack, Night) have a switch \"Wait until still\", on at first. A small meter shows how still the iPhone is, from its gyroscope, with one word under it: Still, Nearly still or Moving.",
            "New: with the switch on, a series waits until the meter says Still. It waits at most 3 seconds, then goes ahead anyway. While it waits the screen says \"Hold still…\". Before: the series started at once.",
            "New: Line up shots (no stand). A switch, on at first. The iPhone lines up each shot of a series with the first one before it merges, so HDR, Focus stack and Night also work held in the hand. Before: you needed a stand.",
            "New: Movement shutter, for birds and animals. On the iPad or Mac, drag a box on the live picture where something will move. When something moves inside the box, the iPhone takes the photo.",
            "New: you choose how little movement counts: Big movement, Normal or Smallest movement. After each photo it waits 3 seconds before it watches again. A Stop button ends it.",
            "New: the watched box is drawn dashed in indigo, with the words \"Drag a box where something will move\" before you draw it.",
            "New: Follow focus. Tap Follow, then tap a person or an animal (\"Tap what focus should follow\"). Focus and brightness stay on it while it moves. A white box shows what is followed; \"Stop following\" ends it.",
            "New: Say where to stand. The iPhone looks for faces and says out loud \"Step left\", \"Step right\", \"Step back\", \"Come closer\" or \"Lower the iPhone or step back\". When everyone fits it says \"You're in\" (one person) or \"All 2 in\" (two, and so on).",
            "New: the same words show on the iPad or Mac, in a pill over the live picture; green when everyone is in. Left and right are the people's own sides when they face the iPhone.",
            "New: Ghost. On the iPad or Mac, pick an earlier photo and choose \"Use as ghost\". It shows see-through over the live picture, so you can take the same view again later.",
            "New: a slider sets how see-through the ghost is (35 % at first). \"Ghost off\" takes it away.",
            "New: Keep or bin. A Sort screen on the iPad or Mac shows one photo big with Keep and Bin; swipe right to keep, left to bin. It counts, for example \"3 of 12\".",
            "New: Bin removes the copy on the iPad or Mac and tells the iPhone. The iPhone and the iPad then show \"3 photos binned on the iPad\" with two buttons: \"Delete on iPhone\" and \"Keep them\".",
            "New: \"Delete on iPhone\" makes the iPhone ask once to confirm (Apple's own question) before the photos go. \"Keep them\" forgets the list and keeps every photo. Before: nothing was ever deleted on the iPhone from here.",
            "New: Video frame rate. A new choice in Video mode: 24 (film look), 30 (normal), 60 (smooth), 120 and 240 (slow motion). Before: one frame rate.",
            "New: 120 and 240 are slow motion: the video plays 4× or 8× slower, and has no sound. Only the rates the iPhone's lens can do are offered; 30 is always there.",
            "New: \"Steady video\" switch: the iPhone's own stabilisation, for smoother video.",
            "New: Background blur. A \"Blur\" button for normal photos, with a strength slider (light to strong). Where the iPhone has depth (dual camera) it uses that; otherwise it blurs behind an outline of the people.",
            "Good to know: without depth, only people are sharp; a pet or a plant on its own is blurred too. Blur is off for HDR, Focus stack, Night and video.",
            "Good to know: the live picture sent to the iPad or Mac never goes above 30 pictures a second, even when the iPhone films at 60, 120 or 240.",
            "Good to know: the iPhone and the iPad or Mac should both run 0.6. An older iPhone simply lacks the new buttons.",
            "Nothing else changed.",
            "Updated: How it works (new parts \"Steady shots\", \"Background blur\", \"Movement shutter\", \"Follow focus\", \"Say where to stand\", \"Ghost\", \"Keep or bin\" and \"Video\"; changed \"Photo kinds\"), Signs in this app (new signs for the steadiness meter, the movement box, the follow box, the framing pill and the ghost) and the specification.",
        ]),
        Release(version: "0.5 (build 5)", date: "29 Nov 2026", lines: [
            "New: Light cue. The Timer menu has \"Light blinks before the shot\". During a countdown the iPhone's light (the back torch) blinks once each second and twice in the last second. Only with the back lenses. Off at first.",
            "New: Photo kinds. A new button \"Kind\" in the column (Normal, HDR, Focus stack, Night), only in Photo mode. Before: one kind of photo only.",
            "New: HDR takes 3 shots (2 stops darker, as metered, 2 stops brighter) and merges them, so neither sky nor shadows are lost.",
            "New: Focus stack takes 5 shots focused from near to far around where it is focused and merges them, so a close-up is sharp front to back.",
            "New: Night takes 8 shots of up to 1/4 second each and merges them, so there is much less grain. Before: no Night mode.",
            "New: the merging happens on the iPhone; only the merged photo is saved (in the iPhone's Photos, plus a copy on the remote). While it runs the live screen says \"HDR 2 of 3\" and then \"HDR: merging…\".",
            "Good to know: keep the iPhone still, on a stand, for HDR, Focus stack and Night. Burst, Live Photo, RAW and flash are off for these kinds.",
            "New: Show each photo. Every new photo shows big over the live picture for 2 seconds; tap it to hide it. Not during a time-lapse. Settings has a switch \"Show each photo for 2 s\", on at first. Before: the photo only went into the column.",
            "New: Say \"cheese\". A new button \"Hands-free\" has two switches. \"Say cheese\": the iPhone listens (on the iPhone; nothing leaves it) and takes the photo when it hears \"cheese\" as the last word. The first time it asks for the microphone and speech on the iPhone. Photo mode only; not while a video records. After a shot, \"cheese\" is ignored for 3 seconds.",
            "New: Raise a hand. An open hand held up in front of the iPhone for about half a second starts a 3-second timer (with the light cue, if it is on). Then hands are ignored for 6 seconds.",
            "New: more grids in Helpers. Before: one grid (thirds) on or off. Now: Thirds, Golden (lines at 38 % and 62 %), Cross (a small cross in the centre) and Off.",
            "New: the colour of the sharpness marks in Helpers: Blue (as before, still the first choice), White, Red or Yellow.",
            "New: Setups. A button \"Setups\" in the column: tap one to apply it (mode, kind, flash, timer, burst, Live Photo, RAW, shape, zoom and brightness). \"Save current as…\" (Cancel and Save) keeps what you have now; \"Edit setups…\" renames, deletes (swipe) and reorders (drag).",
            "New: three setups to start with: Close-up, Night and Portrait. They are kept in iCloud, so the iPad and the Mac share them.",
            "New: two remotes at once. An iPad and a Mac can be connected to the same iPhone together; both see the picture and both can steer. The iPhone says \"Steered by iPad and Mac\". Before: one remote only.",
            "New: warning sounds. The iPad or Mac plays a warning sound and shows a note when the iPhone's battery reaches 15 % (and is not charging) or the iPhone gets hot. Settings has a switch \"Warning sounds\", on at first.",
            "New: white from a tap. The Pro panel has a button \"Pick white\"; then tap something white or grey in the picture and the white balance is set from it. White balance then shows as set by hand; Auto puts it back.",
            "Good to know: the iPhone and the iPad or Mac should both run 0.5. An older iPhone simply lacks the new buttons.",
            "Nothing else changed.",
            "Updated: How it works (parts \"Connect\", \"Taking pictures\", \"Photo kinds\", \"Hands-free\", \"Setups\", \"Helpers\", \"Pro\", \"Your photos\", \"On the iPhone\" and \"Good to know\"), Signs in this app (new signs for Kind, \"HDR 2 of 3\", Hands-free, Pick white, the big photo and the warning note) and the specification.",
        ]),
        Release(version: "0.4 (build 4)", date: "29 Nov 2026", lines: [
            "New: on the iPad or Mac, each time the iPhone really takes a photo, the remote plays a short camera shutter sound. Before: no sound on the remote.",
            "New: at the same moment the live picture blinks white for about a fifth of a second, so you see the shot was taken.",
            "New: a burst gives one click and one blink per photo (10 for a burst of 10). A time-lapse gives one per photo.",
            "New: starting or stopping a video does not click or blink.",
            "New: Settings on the iPad or Mac has a switch \"Shutter sound\", on at first. Off: the blink stays, the sound is gone. It is kept on that device only.",
            "Same as before: the iPhone makes its own shutter sound itself; nothing changes there.",
            "Good to know: it works best when the iPhone also runs 0.4. With an older iPhone the click and blink come a moment later, when the photo arrives.",
            "Updated: How it works (part \"Your photos\"), Signs in this app (new sign \"White blink\") and the specification.",
        ]),
        Release(version: "0.3 (build 3)", date: "29 Nov 2026", lines: [
            "Changed: the app is now called AMS Camera Companion. Before: AMS Photo Companion. The name under the icon is now \"AMS Camera\" (before: \"AMS Photo\").",
            "Changed: the reason is that the app works the iPhone's camera from the iPad or Mac; the photos just go into Photos. Nothing else changes: the same settings, the same link between your devices.",
            "Changed: the Deck Mate key and page are still called \"Photo\".",
            "New: hold the round shutter button for half a second and the shot is taken after a 3-second countdown, whatever the timer is set to. It counts for that one shot only.",
            "Changed: a quick press works as before (before and now: it follows the timer setting, Off, 3 s or 10 s).",
            "New: the words \"Hold: 3 s timer\" in orange (the timer colour) under the shutter button say so on the screen.",
            "New: the words are hidden while a video or time-lapse runs and while a countdown is on.",
            "New: it works on the iPad or Mac remote and on the iPhone alone.",
            "New: in Video and Time-lapse, holding the shutter starts it after 3 s. Holding while it runs just stops it.",
            "New: a press during the countdown cancels it.",
            "New: on the Stream Deck, holding the Shutter key starts the 3-second timer (link amsphoto://shutter/3). A small white dot on the key means \"hold does something else\"; that is Deck Mate's own sign.",
            "Changed: the keys .5×, 1× and 2× on the Deck Mate page now show a lens drawing (an outer ring with an inner ring; smaller for .5×, bigger for 2×). Before: words only.",
            "Changed: the Shape key now shows a frame drawing (a 16:9 and a 1:1 frame over each other). Before: words only. That is 4 keys with a drawing, 11 still with words.",
            "Changed: the iPhone and the iPad or Mac must both run 0.3, because there is a new message between them. Update both.",
            "Updated: How it works (parts \"Connect\", \"Taking pictures\" and \"Stream Deck\", new names), Signs in this app (Orange now includes the hold timer), the pictures of the live screen and the specification.",
        ]),
        Release(version: "0.2 (build 2)", date: "29 Nov 2026", lines: [
            "New: picture shapes. A button \"4:3\" in the right column (under Live Photo and Burst, above Helpers) changes the shape: 4:3 → 16:9 → 1:1. The word under the symbol is the shape.",
            "New: 4:3 is the camera's own full picture (before: always 4:3). 16:9 and 1:1 are cut from the middle.",
            "New: the live picture on the iPad or Mac and on the iPhone shows the parts that will be cut off darkened, so you frame exactly.",
            "New: photos, burst, time-lapse and Live Photos are cut to the shape on the iPhone before they are saved in Photos and sent to the iPad or Mac.",
            "New: videos are always 16:9; the shape button is hidden in Video.",
            "New: RAW files stay the full 4:3 picture (1 file); the normal copy (1 file) is cut.",
            "New: the shape follows the picture. An upright picture in 16:9 is tall (9:16).",
            "New: AMS Photo Companion can be steered from the Stream Deck (AMS Deck Mate) on the Mac. The shape button is a key there too.",
            "New: a Deck Mate page \"Photo\" with 15 keys comes up by itself when AMS Photo Companion is in front on the Mac. Keys: Shutter, Photo, Video, Time-lapse, Timer (Off → 3 s → 10 s), .5×, 1×, 2×, Zoom in, Zoom out, Brighter, Darker, Lock, Shape (4:3 → 16:9 → 1:1) and Photos.",
            "New: a key \"Photo\" on Life › Money & home (a place that was free) opens the app.",
            "Changed: new look in Kodak colours. App icon before: plum tile with white lines (1.9 thick). Now: Kodak yellow tile with thin black lines (0.9).",
            "Changed: the main buttons (Connect, Save to Photos, Disconnect, Done in Pro…) before: indigo with white words. Now: Kodak yellow with Kodak red words.",
            "Changed: the numbered circles in How it works are now yellow with red numbers.",
            "Changed: yellow now means only \"main button\". Before, yellow also marked the chosen lens, the focus square and \"Locked\" (3 places). Now these 3 are white.",
            "Changed: the chosen lens button is a white circle with a dark number and ×; the focus square is white; \"Locked\" is white.",
            "Changed: Burst and Live Photo, when switched on, show a light circle behind them (before: yellow).",
            "Updated: How it works (new part \"Stream Deck\", changed parts \"The live picture\" and \"Taking pictures\"), Signs in this app (2 new signs, 3 changed) and the specification.",
        ]),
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
            "Open AMS Camera on the iPhone and on the iPad or Mac.",
            "Keep them close, with Wi-Fi and Bluetooth on. No Wi-Fi network is needed.",
            "Tap Connect beside your iPhone in the list.",
            "Next time it connects by itself.",
            "An iPad and a Mac can be connected to the same iPhone together.",
        ]),
        Part(title: "The live picture", picture: "remote", lines: [
            "The iPhone's picture is on the left, a quarter of a second behind.",
            "Tap the picture to set focus and brightness there (white square, if you like).",
            "Press and hold to lock them; tap again to unlock.",
            "Pinch, the lens buttons or the slider change the zoom.",
            "The sun slider makes the picture brighter or darker.",
        ]),
        Part(title: "Taking pictures", picture: "shooting", lines: [
            "The big shutter takes the photo, or starts and stops a video or time-lapse.",
            "The switch under it chooses Photo, Video or Time-lapse (one photo every 2 s up to every 5 min).",
            "Flash, Timer, Burst and Live Photo are above it; the Timer menu can blink the iPhone's light before the shot.",
            "Hold the shutter for a 3 s timer, just for that shot; a big orange countdown shows, press again to cancel.",
            "The shape button (4:3, 16:9, 1:1) cuts the picture; the darkened parts are cut off.",
        ]),
        Part(title: "Photo kinds", picture: "kinds", lines: [
            "The Kind button (Photo mode only) chooses Normal, HDR, Focus stack or Night.",
            "HDR merges 3 shots so neither sky nor shadows are lost.",
            "Focus stack merges 5 shots so a close-up is sharp front to back.",
            "Night merges 8 short shots for much less grain.",
            "The screen says \"HDR 2 of 3\", then \"merging…\"; see Steady shots for holding still.",
            "Only the merged photo is saved; Burst, Live Photo, RAW and flash are off.",
        ]),
        Part(title: "Steady shots", picture: "steady", lines: [
            "Wait until still is a switch in Kind; it is on at first.",
            "The meter says Still, Nearly still or Moving, from the iPhone's gyroscope.",
            "HDR, Focus stack and Night wait for Still, at most 3 s; the pill says \"Hold still…\".",
            "Line up shots (no stand) is on at first.",
            "It lines each shot up with the first one, so a series works held in the hand.",
        ]),
        Part(title: "Background blur", picture: "blur", lines: [
            "The Blur button, for normal photos, blurs what is behind.",
            "The slider sets how much, from light to strong.",
            "With a dual camera it uses depth; otherwise it blurs behind an outline of the people.",
            "Without depth, only people stay sharp.",
            "Off for HDR, Focus stack, Night and video.",
        ]),
        Part(title: "Hands-free", picture: nil, lines: [
            "The Hands-free button has two switches, both off at first.",
            "Say cheese: the iPhone listens and takes the photo at the word \"cheese\".",
            "The first time, the iPhone asks for the microphone and speech.",
            "Raise a hand: an open hand held up for half a second starts a 3 s timer.",
            "Photo mode only; not while a video records.",
        ]),
        Part(title: "Movement shutter", picture: "movement", lines: [
            "Drag a box on the live picture where something will move.",
            "When something moves inside it, the iPhone takes the photo; good for birds and animals.",
            "Choose Big movement, Normal or Smallest movement.",
            "After each photo it waits 3 s; the Stop button ends it.",
            "The box is dashed and indigo.",
        ]),
        Part(title: "Follow focus", picture: "follow", lines: [
            "Tap Follow, then tap a person or an animal.",
            "Focus and brightness stay on it while it moves.",
            "A white box shows what is followed.",
            "Stop following ends it.",
        ]),
        Part(title: "Say where to stand", picture: "framing", lines: [
            "Switch on Say where to stand; the iPhone looks for faces.",
            "It says out loud \"Step left\", \"Step right\", \"Step back\", \"Come closer\" or \"Lower the iPhone or step back\".",
            "Left and right are the people's own sides, facing the iPhone.",
            "When all fit it says \"You're in\" or \"All 2 in\".",
            "The same words show on the iPad or Mac; the pill turns green.",
        ]),
        Part(title: "Setups", picture: "setups", lines: [
            "Setups saves how the camera is set, for one tap later.",
            "Tap a setup to apply it: mode, kind, flash, timer, shape, zoom and more.",
            "Save current as… keeps what you have now.",
            "Edit setups… renames, deletes by swipe and reorders by drag.",
            "Close-up, Night and Portrait come first; iCloud shares them with your iPad and Mac.",
        ]),
        Part(title: "Ghost", picture: "ghost", lines: [
            "Open Photos, pick an earlier photo and choose Use as ghost.",
            "It shows see-through over the live picture.",
            "Use it to take the same view again later.",
            "The slider sets how strong it is (35 % at first).",
            "Ghost off takes it away.",
        ]),
        Part(title: "Stream Deck", picture: nil, lines: [
            "On the Mac, the Photo page comes up by itself when AMS Camera Companion is in front.",
            "Its 15 keys: Shutter (hold it for a 3 s timer), Photo, Video, Time-lapse, Timer, .5×, 1×, 2×, Zoom in, Zoom out, Brighter, Darker, Lock, Shape and Photos.",
            "The key \"Photo\" on Life › Money & home opens the app.",
            "Nothing happens when no iPhone is connected.",
        ]),
        Part(title: "Helpers", picture: "helpers", lines: [
            "Open the Helpers menu and switch on what you want.",
            "Grid can be Thirds, Golden (38 % and 62 %), Cross or Off; Level turns green when straight.",
            "Points show what is sharp: blue, or white, red or yellow if you choose.",
            "Pink stripes show what is too bright.",
            "The small graph shows dark to bright.",
        ]),
        Part(title: "Pro", picture: "pro", lines: [
            "Pro opens a panel on the right; Done closes it.",
            "Set ISO, shutter speed, white balance and focus by hand.",
            "Each one has Auto; changes apply at once.",
            "Pick white: tap it, then tap something white or grey in the picture.",
            "RAW only appears on iPhones that can.",
            "All automatic puts everything back.",
        ]),
        Part(title: "Video", picture: "video", lines: [
            "In Video mode, choose 24 (film look), 30 (normal) or 60 (smooth).",
            "120 and 240 are slow motion: they play 4× or 8× slower, with no sound.",
            "Only rates your iPhone's lens can do are offered.",
            "Steady video turns on the iPhone's stabilisation.",
        ]),
        Part(title: "Your photos", picture: "photos", lines: [
            "Every photo is saved in the iPhone's Photos.",
            "Each shot clicks and blinks the picture white here; Settings › Shutter sound turns the click off.",
            "A full copy appears on the iPad or Mac right away.",
            "The Photos page shows this session; tap one to see it big.",
            "Each new photo shows big for 2 s; tap to hide (Settings can turn it off).",
            "Save to Photos or Share from there; a setting can save every photo here too.",
        ]),
        Part(title: "Keep or bin", picture: "sort", lines: [
            "The Sort screen on the iPad or Mac shows one photo big.",
            "Keep (swipe right) or Bin (swipe left); it counts, like \"3 of 12\".",
            "Bin removes the copy here and tells the iPhone.",
            "Both devices say \"3 photos binned on the iPad\".",
            "Delete on iPhone asks once to confirm; Keep them keeps every photo.",
        ]),
        Part(title: "On the iPhone", picture: "iphone", lines: [
            "Alone, the iPhone is a normal camera with its own shutter.",
            "When steered, the picture dims and says \"Steered by iPad\" (or \"iPad and Mac\").",
            "It shows the countdown, recording time and photos taken.",
            "Disconnect gives the iPhone back to you.",
        ]),
        Part(title: "Good to know", picture: nil, lines: [
            "Keep the app open on the iPhone; Apple stops the camera otherwise.",
            "Plug the iPhone in for long sessions; it gets warm.",
            "Night here means 8 merged shots; Apple's own Night mode and Photographic Styles stay in its Camera.",
            "RAW and 48 MP only on iPhones that have them.",
            "Videos stay in the iPhone's Photos.",
            "At 15 % battery or when hot, the remote plays a warning sound.",
        ]),
    ]

    public static let signs: [Sign] = [
        Sign(symbol: "bolt.fill", colour: nil, name: "Flash", meaning: "Off, Auto or On; amber when on."),
        Sign(symbol: "timer", colour: nil, name: "Timer", meaning: "Waits 3 or 10 seconds before the photo."),
        Sign(symbol: "square.stack.3d.up", colour: nil, name: "Burst", meaning: "10 photos in a row; a light circle behind it when on."),
        Sign(symbol: "livephoto", colour: nil, name: "Live Photo", meaning: "A photo with a moment of movement; a light circle behind it when on."),
        Sign(symbol: "aspectratio", colour: nil, name: "Shape", meaning: "4:3, 16:9 or 1:1; the dark parts are cut off."),
        Sign(symbol: "square.grid.3x3", colour: nil, name: "Helpers", meaning: "Opens the menu with grid, level and the other helpers."),
        Sign(symbol: "slider.horizontal.3", colour: nil, name: "Pro", meaning: "Opens ISO, shutter speed, white balance and focus."),
        Sign(symbol: "circle", colour: nil, name: "Shutter ring", meaning: "Takes the photo, or starts and stops video and time-lapse."),
        Sign(symbol: "viewfinder", colour: nil, name: "White square", meaning: "Where focus and brightness are set."),
        Sign(symbol: "lock.fill", colour: nil, name: "Locked", meaning: "White; focus and brightness are held until you tap again."),
        Sign(symbol: "camera.lens", colour: nil, name: "White circle with ×", meaning: "The lens in use, for example 2×."),
        Sign(symbol: "battery.50", colour: nil, name: "Battery", meaning: "The iPhone's charge; a plug means it is charging."),
        Sign(symbol: "thermometer.medium", colour: nil, name: "Heat", meaning: "Warm or Hot; when hot the picture gets less sharp."),
        Sign(symbol: "record.circle", colour: nil, name: "Recording", meaning: "A video is being recorded; the time runs beside it."),
        Sign(symbol: nil, colour: "pro", name: "Purple dot", meaning: "Something is set by hand in Pro."),
        Sign(symbol: nil, colour: "lens", name: "White", meaning: "Lens and focus: chosen lens, focus square, Locked."),
        Sign(symbol: nil, colour: "flash", name: "Amber", meaning: "Flash is on."),
        Sign(symbol: nil, colour: "timer", name: "Orange", meaning: "Timed shooting: timer, \"Hold: 3 s timer\" under the shutter, countdown, time-lapse."),
        Sign(symbol: nil, colour: "record", name: "Red", meaning: "A video is being recorded."),
        Sign(symbol: nil, colour: "bright", name: "Pink", meaning: "Stripes on parts that are too bright."),
        Sign(symbol: nil, colour: "sharp", name: "Blue", meaning: "Points on sharp edges."),
        Sign(symbol: nil, colour: "level", name: "Green", meaning: "The iPhone is straight."),
        Sign(symbol: nil, colour: "proPurple", name: "Purple", meaning: "Pro: set by hand."),
        Sign(symbol: nil, colour: "main", name: "Yellow", meaning: "Main buttons (Kodak yellow with red words), like Connect and Save to Photos."),
        Sign(symbol: "camera", colour: nil, name: "Kind", meaning: "How a photo is made: Normal, HDR, Focus stack or Night; the symbol shows the kind."),
        Sign(symbol: "circle.lefthalf.filled", colour: nil, name: "Half-filled circle", meaning: "Kind HDR: 3 shots merged."),
        Sign(symbol: "square.stack.3d.down.right", colour: nil, name: "Stack", meaning: "Kind Focus stack: 5 shots merged."),
        Sign(symbol: "moon.stars", colour: nil, name: "Moon", meaning: "Kind Night: 8 shots merged."),
        Sign(symbol: "text.line.first.and.arrowtriangle.forward", colour: nil, name: "\"HDR 2 of 3\"", meaning: "A merged photo is being taken: the shot it is on; then \"merging…\". Keep the iPhone still."),
        Sign(symbol: "hand.raised", colour: nil, name: "Hands-free", meaning: "Say cheese and Raise a hand; a light circle behind it when either is on."),
        Sign(symbol: "eyedropper", colour: nil, name: "Pick white", meaning: "White eyedropper: waiting for your tap on something white or grey in the picture."),
        Sign(symbol: "photo", colour: nil, name: "Big photo", meaning: "The photo just taken, shown big for 2 seconds; tap to hide."),
        Sign(symbol: "exclamationmark.triangle", colour: nil, name: "Warning note", meaning: "Battery at 15 % or the iPhone is hot; the remote also plays a sound."),
        Sign(symbol: "camera.shutter.button", colour: nil, name: "White blink", meaning: "The live picture flashes white: a photo was just taken."),
        Sign(symbol: "rectangle.dashed", colour: nil, name: "Darkened bands", meaning: "Cut off by the chosen shape."),
        Sign(symbol: "gauge.with.dots.needle.33percent", colour: nil, name: "Steadiness meter", meaning: "How still the iPhone is: Still, Nearly still or Moving. A series waits for Still."),
        Sign(symbol: "viewfinder.rectangular", colour: nil, name: "Indigo dashed box", meaning: "The Movement shutter is watching this box; something moving in it takes the photo."),
        Sign(symbol: "person.crop.rectangle", colour: nil, name: "White solid box", meaning: "Follow focus: focus and brightness stay on what is inside it."),
        Sign(symbol: "figure.stand", colour: nil, name: "Green framing pill", meaning: "Say where to stand: everyone is in. Other colours show what to do, like Step left."),
        Sign(symbol: "square.on.square.dashed", colour: nil, name: "See-through photo", meaning: "The ghost: an earlier photo shown faintly over the live picture."),
    ]
}
