# AMS Photo Companion — Specification

Version 0.1 (build 1), 29 Nov 2026. One native app for iPhone, iPad and Mac. The iPhone is the camera; the iPad or Mac shows the live picture and steers everything. Icons inside the app are Apple's SF Symbols.

## 1. Roles
- iPhone = camera. iPad and Mac = remote. The same app runs on all three; the device decides its role.
- The iPhone can also be used alone as a simple camera.
- No account, no server. Nothing leaves the two devices.

## 2. The link
- Direct, over Apple's peer-to-peer Wi-Fi (like AirDrop). No Wi-Fi network needed. Wi-Fi and Bluetooth on, devices close together.
- Bonjour service `_amsphoto._tcp` (declared in NSBonjourServices); protocol version 1.
- iPhone advertises; iPad/Mac browses and lists iPhones found.
- Frames: 1 byte kind, 4 bytes length (big-endian), payload. Kinds: message (JSON), video config (H.264 SPS/PPS), video frame, overlay, photo. Largest accepted payload 200 MB (RAW-sized).
- First message from each side: hello (protocol version, device name, role).
- Reconnect: the remote remembers the last iPhone and reconnects by itself when it is found again. A lost link returns the remote to "Looking for your iPhone…".
- Live picture: H.264, about 0.25 s lag. When the iPhone reports Hot or Too hot, the live picture is lowered (less sharp) to keep going.
- The iPhone must keep the app open (Apple stops the camera otherwise) and keeps its screen awake. Plugging in is advised for long sessions.

## 3. iPad / Mac screen (layout "right column")
### 3.1 Not connected
- Page "Looking for your iPhone…".
- Step 1: Open AMS Photo on the iPhone. Step 2: Keep both close, with Wi-Fi and Bluetooth on; no network needed.
- List of iPhones found; each row has a full-colour indigo "Connect" button.

### 3.2 Live picture (left)
- Black around the picture; picture keeps its aspect ratio.
- Top-left pills: battery ("iPhone 82%"; "Battery low" under 20 %; a plug while charging) and heat ("Warm" = fair, "Hot" = serious, "Too hot" = critical; none when cool).
- Tap: focus and brightness at that point; yellow square. The tap is turned into the sensor point for the picture's rotation (0/90/180/270).
- Long-press: lock focus and brightness; yellow pill "Locked"; tap again unlocks.
- Pinch zooms; zoom slider between min and max zoom of the iPhone.

### 3.3 Under the picture
- Lens buttons: .5 (only with an ultra-wide lens), 1×, 2 (a crop of the main lens, always), then each telephoto (e.g. 5). Sorted, no doubles. The selected one is yellow and shows the ×: ".5", "1×", "2", "5". Selected = the biggest button not above the zoom (tolerance 0.05).
- Zoom slider.
- "Brighter / darker" slider with a sun; −3 … +3, number shown like "+0.7", "0", "−1.3".

### 3.3b Right column, top to bottom (each sign with a small word under it)
1. Flash — bolt; Off / Auto / On; amber when on. Hidden or greyed when the iPhone has no flash.
2. Timer — Off / 3 s / 10 s; orange when set.
3. Burst — 10 photos in a row.
4. Live Photo — yellow when on; only when the iPhone can.
5. Helpers — menu with five switches: Grid, Level, Sharpness marks, Too-bright stripes, Brightness graph.
6. Shutter — big, white ring (photo); red (video); orange (time-lapse).
7. Mode switch: Photo · Video · Time-lapse.
8. Pro — purple button; a purple dot on it whenever anything is set by hand.
9. Last photo — small picture; opens the Photos page.

### 3.4 Helpers (over the picture)
Defaults: Brightness graph on, Too-bright stripes on, Grid off, Level off, Sharpness marks off. (Matches OverlaySet defaults: graph on, stripes on, peaking off.) The iPhone only works out the checks that are on.
- Grid: thirds, thin white lines.
- Level: a line; green with the word "Straight" when the iPhone is within 1° of straight (|tilt| < 1); otherwise it shows the degrees. Tilt = distance to the nearest of 0/90/180/270, −45…45. Lying flat (gravity in the screen plane < 0.3 g): no level.
- Sharpness marks: blue points on sharp edges.
- Too-bright stripes: pink stripes on parts that are burnt white (zebra level 245 of 255).
- Brightness graph: small graph at bottom-left, dark to bright.

### 3.5 Pro panel
Slides in from the right; "Done" closes it; every change applies at once. Each value has an Auto switch (on at first).
- ISO: slider within the iPhone's range (default range 32–3200; text "ISO 100").
- Shutter speed: steps 1/8000 … 1/2, 1 s (full and third stops: 8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000, 800, 640, 500, 400, 320, 250, 200, 160, 125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8, 6, 5, 4, 3, 2, then 0.5 and 1 s), limited to what the camera can do. Text "1/250", "0.5 s", "1 s".
- White balance: slider in Kelvin 2500–9000 K (shown in steps of 50, e.g. "5500 K"; default 5500).
- Focus: slider "Very close" (<0.15), "Close" (<0.45), "Middle" (<0.8), "Far".
- RAW: switch, only on iPhones that can. RAW stays on the iPhone; the iPad/Mac gets the normal copy. 48 MP only on iPhones that have it.
- "All automatic": sets ISO, shutter, white balance and focus back to Auto.
- The purple dot on the Pro button shows when not all four are Auto.

### 3.6 Taking pictures
- Photo: shutter takes it (after the timer if set). Timer values 0 / 3 / 10 s. Countdown = big orange number in the middle of both screens; tapping the shutter again cancels it ("cancel countdown").
- Burst: 10 photos in a row; each is saved and copied.
- Live Photo: only when the iPhone supports it.
- Video: shutter starts, again stops. Red pill "Recording 0:42" (clock "0:42", "1:05:09"). The video is saved in the iPhone's Photos and is not sent to the iPad.
- Time-lapse: choose "every 2 s", "every 5 s", "every 10 s", "every 30 s", "every 1 min", "every 5 min" (default every 5 s). The shutter starts and stops it. Orange pill "Time-lapse · 12 taken · next in 3 s".
- The Timer applies to photos only.

### 3.7 Photos
- Every photo is saved in the iPhone's Photos; a full copy is sent to the iPad/Mac right away (thumbnail in the column). A short note "Saved in the iPhone's Photos" shows for a few seconds.
- Photos page: this session's photos only; tap one to open it big; full-colour indigo "Save to Photos" and Share.
- Session copies live in the app's own folder on the iPad/Mac. A new session starts when the app is connected afresh; old copies are cleared then unless saved.

## 4. iPhone screen
- Alone: camera picture full screen, its own shutter and lens buttons, the line "Open AMS Photo on your iPad or Mac to steer this iPhone." and Settings.
- Steered: picture dimmed (if "Dim the iPhone while steered" is on), big label "Steered by iPad" (or "Steered by Mac"), the timer countdown, "Recording 0:42", photos taken count, and a "Disconnect" button.
- Screen stays awake while the app is open.

## 5. Settings
Gear with the word "Settings". Contains:
- Version line "Version 0.1 (1)".
- How it works (parts: Connect, The live picture, Taking pictures, Helpers, Pro, Your photos, On the iPhone, Good to know; each one picture, day and night, and a few one-sentence lines).
- What's new (every version, newest first).
- Signs in this app.
- "Save every photo here too" — iPad/Mac; off at first; also saves each incoming copy to Photos on that device.
- "Dim the iPhone while steered" — iPhone; on at first.
Edit pages have Cancel and Save/Done; on the Mac Escape is Cancel.

## 6. Colours (each means ONE thing)
- Yellow: lens and focus (lens buttons, focus square, Locked).
- Amber: flash on.
- Orange: timed shooting (timer, countdown, time-lapse).
- Red: recording a video.
- Pink: too bright.
- Blue: sharp.
- Green: straight (level).
- Purple: Pro / set by hand.
- Indigo: main buttons (Connect, Save to Photos).
Main buttons are always full colour, never grey. Works by day and by night.

## 7. Camera state shown by the remote (defaults)
Lenses 1 and 2; zoom 1 (min 1, max 10); mode Photo; flash Off; timer 0; burst off; Live Photo off; RAW off; brighter/darker 0 (range −3…3); not locked; all Pro values Auto (ISO 100, shutter 1/125, 5500 K, focus 0.5 when taken by hand); time-lapse interval 5 s; battery unknown until sent; heat Cool; picture aspect 3:4.
Commands from the remote: shutter, cancel countdown, set zoom, focus point, lock, brighter/darker, mode, flash, timer, burst, Live Photo, RAW, ISO, shutter speed, white balance, manual focus, all automatic, time-lapse interval, helpers, request key frame.

## 8. Stored where
- Photos and videos: the iPhone's Photos.
- Session copies of photos: the iPad/Mac, in the app's own folder.
- Settings: on each device, in the app's own settings.
- The last iPhone for reconnecting: on the iPad/Mac.
- No account, no cloud, no analytics; no data leaves the two devices.

## 9. Permissions
- Camera (iPhone).
- Microphone (iPhone, for video sound).
- Photos, add only (iPhone; iPad/Mac for "Save to Photos" and "Save every photo here too").
- Local network (both) with Bonjour service `_amsphoto._tcp`.

## 10. Limits
- The app must stay open on the iPhone.
- No Night mode and no Photographic Styles (Apple keeps them for its own Camera).
- RAW and 48 MP only on iPhones that have them.
- Videos stay on the iPhone.
- Live picture is about 0.25 s behind; lowered when the iPhone is hot.

## 11. Tests
- Rule tests in Core (PhotoCore): lens buttons and labels, zoom selection and clamping, shutter stops and text, ISO/Kelvin/brighter-darker/focus texts, timers and time-lapse intervals, burst count, clock text, tap point rotation, level tilt and "Straight" at < 1°, wire frames, parameter sets, video frames, photo file encoding.
- One screen test that finds things by their identifier.
- Apple's run after each push is the safety net.

## 12. Version
0.1 (build 1), 29 Nov 2026. What's new and How it works are in Settings and come from `Guide.swift`.
