# AMS Camera Companion — Specification

Version 0.5 (build 5), 29 Nov 2026. (Called AMS Photo Companion until 0.2; name under the icon "AMS Camera", before "AMS Photo". Bundle id, settings and the link between devices are unchanged.) One native app for iPhone, iPad and Mac. The iPhone is the camera; the iPad or Mac shows the live picture and steers everything. Icons inside the app are Apple's SF Symbols.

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
- Step 1: Open AMS Camera on the iPhone. Step 2: Keep both close, with Wi-Fi and Bluetooth on; no network needed.
- List of iPhones found; each row has a full-colour Kodak yellow "Connect" button with Kodak red words.

### 3.2 Live picture (left)
- Black around the picture; picture keeps its aspect ratio.
- Top-left pills: battery ("iPhone 82%"; "Battery low" under 20 %; a plug while charging) and heat ("Warm" = fair, "Hot" = serious, "Too hot" = critical; none when cool).
- Tap: focus and brightness at that point; white focus square (optional). The tap is turned into the sensor point for the picture's rotation (0/90/180/270).
- Long-press: lock focus and brightness; white pill "Locked"; tap again unlocks.
- Pinch zooms; zoom slider between min and max zoom of the iPhone.

### 3.3 Under the picture
- Lens buttons: .5 (only with an ultra-wide lens), 1×, 2 (a crop of the main lens, always), then each telephoto (e.g. 5). Sorted, no doubles. The selected one is a white circle with a dark number and shows the ×: ".5", "1×", "2", "5". Selected = the biggest button not above the zoom (tolerance 0.05).
- Zoom slider.
- "Brighter / darker" slider with a sun; −3 … +3, number shown like "+0.7", "0", "−1.3".

### 3.3b Right side (0.8: two columns under three headings)
0.8 replaces the single column described below (kept for the history of each button). The side is 184 pt wide (`SideColumn.width`), dark (white 0.07), and scrolls if the window is lower than its content (about 560 pt in Photo mode).
- Three groups, each a heading and then its buttons two by two (cells 84 pt wide, 4 pt apart, 12 pt between rows, 8 pt under the heading, 18 pt under the group). A heading = its word in bold caption in the group's colour, then a 1 pt line in that colour at half strength to the right edge. Heading colours only tell the groups apart (`Theme.groupShot` yellow, `groupSelf` green, `groupTools` purple).
  - **Shot**: Kind, Shape, Burst, Live, Blur, Frame rate (Video), Interval (Time-lapse), Flash. Each shows only when it did before (mode, what the iPhone can do).
  - **By itself**: Timer, Hands-free, Movement, Follow.
  - **Tools**: Helpers, Setups, Pro, Settings.
- Buttons keep their look: sign (title3) in a 34 × 22 pt box, word (caption2) directly under it; the light capsule behind the sign when on; their colours as before.
- Pro: sign `slider.horizontal.3` on a purple capsule (34 × 22), the word "Pro" in bold under it; a white dot with a purple middle at the top right of the capsule when anything is set by hand or RAW is on. Opens and closes the Pro panel as before (identifier `proButton`).
- At the bottom, pushed down by the spare height: the last photo (42 pt square, yellow frame, word "Photos" under it; opens Photos) 10 pt from the left with its middle level with the shutter ring, and the shutter (70 pt ring, "Hold: 3 s timer" under it) in the middle of the room to its right.
- Under them the mode switch as ONE row: Photo · Video · Time-lapse, each a capsule 22 pt high with 7 pt at the sides, 2 pt apart; the chosen one bold on a light capsule.
- Mac: the menus use `.columnMenu()` as in 0.7.
- Text size: the words on this side grow with the device's text size only up to "xLarge"; the mode words and "Photos" stay on one line and shrink to 70 % at most.
- Limit: the window should be at least about 560 pt wide (the lens buttons and sliders under the picture need about 370 pt beside the 184 pt side). A narrower iPad split view (a third of the screen) cuts the edges; that was already so with the single column below about 460 pt.

The single column of 0.1–0.7:
0.7 sizes: the column is 86 pt wide (`SideColumn.width`; 92 before). Each button = the sign (title3) in a box 34 × 22 pt (28 high before) with the word (caption2) directly under it, no gap (2 pt before), the whole label 80 pt wide; 3 pt between buttons (10 before); 6 pt above and below the column (12 before). That is about 38 pt per button (53 before). Mode switch: three rows 78 × 20 pt, 1 pt apart (80 × 22, 4 apart before). Spacers around the shutter at least 2 pt (4 before). Sign and word sizes are unchanged. The column scrolls if the window is lower than its content; in Photo mode with every button showing it needs about 780 pt.
0.7 Mac: the menus in the column (Flash, Timer, Kind, Hands-free, Frame rate, Time-lapse interval, Helpers, Setups) use `.columnMenu()` = `.menuStyle(.button)`, `.buttonStyle(.plain)`, no menu arrow, so they show the same sign-above-word label as the plain buttons. Before, the Mac drew them as grey pull-down boxes with sign and word side by side. iPad unchanged.
0.5 additions to the column: "Kind" (3.6f), "Hands-free" (3.6h) and "Setups" (3.6j) are new buttons, each with a small word under it; Kind and Hands-free only in Photo mode.
1. Flash — bolt; Off / Auto / On; amber when on. Hidden or greyed when the iPhone has no flash.
2. Timer — Off / 3 s / 10 s; orange when set.
3. Burst — 10 photos in a row; light circle behind it when on.
4. Live Photo — light circle behind it when on; only when the iPhone can.
4b. Shape — symbol `aspectratio`, the shape as word under it ("4:3", "16:9", "1:1"); cycles 4:3 → 16:9 → 1:1; hidden in Video (see 3.6b).
5. Helpers — menu with five switches: Grid, Level, Sharpness marks, Too-bright stripes, Brightness graph.
6. Shutter — big, white ring (photo); red (video); orange (time-lapse). Under it the words "Hold: 3 s timer" (see 3.6c).
7. Mode switch: Photo · Video · Time-lapse.
8. Pro — purple button; a purple dot on it whenever anything is set by hand.
9. Last photo — small picture; opens the Photos page.

### 3.4 Helpers (over the picture)
Defaults: Brightness graph on, Too-bright stripes on, Grid off, Level off, Sharpness marks off. (Matches OverlaySet defaults: graph on, stripes on, peaking off.) The iPhone only works out the checks that are on.
- Grid (0.5: four choices, before only thirds on/off): Thirds (thin white lines), Golden (lines at 38 % and 62 % of width and height), Cross (a small cross in the centre), Off. Default Off.
- Sharpness-mark colour (0.5): Blue (default), White, Red, Yellow.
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
- Pick white (0.5): button; see 3.6l.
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
- Timer menu (0.5): next to Off, 3 s and 10 s, a switch "Light blinks before the shot" (see 3.6e).

### 3.6a2 The space bar (0.9)
- On the Mac and on an iPad with a keyboard, Space does what one tap on the shutter does (`RemoteModel.spaceShutter` → `shutter`): a photo, or start/stop of a video or time-lapse. Never the hold (3 s timer).
- A held key takes one photo: on the Mac a repeated key signal is ignored; on the iPad a signal counts only 0.6 s or more after the one before (`ShootRules.freshPress`, `keyGap`), so two presses faster than that count once. Limit: an iPad whose keyboard is set to wait longer than 0.6 s before a held key repeats takes one more photo (or bins one more) when the key is held that long.
- Space and Delete (3.6g) do nothing while a sheet (Settings, Photos, Setups, a name box) lies over the screen (`Front.covered`). Not connected: the note "Connect your iPhone first".
- Under the shutter ring the key "space" is drawn when a keyboard is there.

### 3.6b Picture shapes (0.2)
- Shapes: 4:3 (the camera's own full picture), 16:9 and 1:1 (cut from the middle). The button cycles 4:3 → 16:9 → 1:1 → 4:3.
- The shape follows the picture: an upright picture in 16:9 is tall (9:16); in 1:1 it is square either way.
- The live picture on the iPad/Mac and the iPhone darken the parts that will be cut off.
- Photos, burst, time-lapse and Live Photos are cut on the iPhone before they are saved in Photos and sent to the iPad/Mac.
- Videos are always 16:9; the button is hidden in Video.
- RAW stays the full 4:3 picture; the normal copy is cut.

### 3.6c Hold the shutter (0.3)
- A quick press works as before: it follows the Timer setting (Off, 3 s, 10 s).
- Holding the round shutter button for 0.5 s takes the shot after a 3-second countdown, whatever the Timer is set to; just for that shot (`ShootRules.holdTimer` = 3). It sends `Command.timedShutter(Int)`.
- In Video and Time-lapse, holding starts it after 3 s. Holding while it runs only stops it. A press during the countdown cancels it.
- Under the button the words "Hold: 3 s timer" (caption, semibold, orange = the timer colour; identifier `shutterHoldHint`). Hidden while a video or time-lapse runs and while a countdown is on.
- Works on the iPad/Mac remote and on the iPhone alone (its own shutter).
- Accessibility: the shutter is one button ("Take photo" / "Start" / "Stop") with the action "3-second timer" for the hold.
- Both devices must run 0.3: `timedShutter` is a new message (see section 7).

### 3.6d Shutter click and blink (0.4)
- iPad/Mac remote only. Each time the iPhone actually takes a photo, the remote plays a short shutter sound and the live picture blinks white. A burst gives one click and blink per photo; a time-lapse one per photo. Video start/stop: none. The iPhone's own shutter sound is unchanged.
- Trigger: the iPhone's "will capture" moment. The camera state has a new optional counter `clicks`, raised at that moment. Older iPhones do not send it; the remote then falls back to the photos-taken count (the click comes when the photo arrives).
- Sound: iOS = system sound 1108. Mac = the system "Grab" screenshot shutter sound, falling back to "Tink" if it is missing.
- Setting: "Shutter sound" in Settings (iPad/Mac), key `shutterSound`, on at first, kept on that device only. Off = blink only.
- Blink: a white layer, 0.85 opacity, fading out over 0.2 s, over the live picture. Not shown in the demo mode used for the guide pictures.
- Both devices should run 0.4 for the exact moment; `clicks` is optional so older iPhones still connect.

### 3.6e Light cue (0.5)
- Timer menu switch "Light blinks before the shot" (`Command.lightCue(Bool)`), off at first.
- During a countdown the iPhone's back torch blinks once each second and twice in the last second. A cue for smiling, not a flash.
- Only with the back lenses (the front camera has no torch). Hidden or off when `torchAvailable` is false. Applies to every countdown: Timer, hold timer and Raise a hand.

### 3.6f Photo kinds (0.5)
- Button "Kind" (symbol of the chosen kind, short word under it), only in Photo mode: Normal (camera), HDR (`circle.lefthalf.filled`), Focus stack (`square.stack.3d.down.right`, word "Stack"), Night (`moon.stars`). Sent as `Command.photoKind`.
- HDR: 3 shots at −2, 0, +2 stops (`SeriesRules.hdrBiases`), merged so neither sky nor shadows are lost.
- Focus stack: 5 shots (`stackCount`), focused near to far around where it is focused: lens positions centred on the current focus, span ±0.16 (`stackSpan`; 0 = closest, 1 = far), kept inside 0…1 by shifting. Merged so a close-up is sharp front to back.
- Night: 8 shots (`nightCount`), each as long as allowed but at most 1/4 s (`nightLongest` = 0.25 s); the ISO is lowered so the brightness stays, kept inside the iPhone's ISO range. Merged: much less grain.
- All merged on the iPhone; only the merged photo is saved (iPhone Photos, plus the copy to the remote). Cut to the picture shape as usual.
- Progress: while it runs the live screen shows "HDR 2 of 3" (`SeriesProgress.text`, kind title, shots taken of total), then "HDR: merging…". The same on the iPhone's screen.
- Keep the iPhone still (a stand). Burst, Live Photo, RAW and flash are off for these kinds (`PhotoKind.isSeries`).
- Not available in Video and Time-lapse.

### 3.6g After each photo (0.5; 0.7: stays open, zoom, flick)
- Settings › "After each photo" (`AfterPhoto`, key `afterPhoto`, kept on that device): "Keep it open" (`stay`, chosen at first), "Show for 2 s" (`brief`), "Don't show" (`off`). Before 0.7 there was one switch "Show each photo for 2 s" (key `showEachPhoto`): if it was off, the choice starts as "Don't show"; otherwise as "Keep it open" (`AfterPhoto.stored`).
- Never during a time-lapse. For a burst: each photo takes the place of the one before; the last one stays.
- Show for 2 s: as 0.5 — big over the live picture for 2 seconds; a tap hides it.
- Keep it open: the photo covers the live picture (not the column, the strip or the bottom bar, so the shutter, lenses and brightness stay usable) until the yellow "Close" button, top right (red words, 28 pt high; Escape on the Mac). A new photo replaces it and starts at the whole photo. It closes by itself when the link to the iPhone drops.
- It also closes by itself at the moment the live picture is needed: a countdown, a video recording, a time-lapse or a series (HDR, Focus stack, Night) starts (only the start counts, so the photo a timer or a series ends with stays), or Pick white, Follow or the Movement box is switched on.
- With the Pro panel open (300 pt on the right of the picture) the open photo is drawn left of it; Escape then closes Pro first and the photo with the next press.
- The big view (`PhotoViewer`, also used in Photos, see 3.7):
  - Zoom from 1 (whole photo) to 12× (`ViewerRules.maxZoom`): pinch; the − and + buttons at the bottom (each press ×1.5, `ViewerRules.step`); double tap = whole photo ↔ real size (one dot of the photo = one dot of the screen, at least 2×); on the Mac the scroll wheel or two fingers on the trackpad while the pointer is over the photo.
  - Between − and + the words "Whole photo" or the zoom with one decimal ("2.3×").
  - Drag moves a zoomed photo; its edge never comes inside the view (`ViewerRules.clampOffset`). Zooming keeps the middle of the view in the middle.
  - Arrows at the left edge (newer) and right edge (older), 40 pt dark circles, shown only when there is such a photo; the left and right arrow keys do the same; with the whole photo showing, a sideways flick of 60 pt or more does too (flick left = older).
  - Pill at the top "2 of 7" (1 = newest), only with two photos or more.
  - Zoom and position are kept from photo to photo (to compare one spot across shots); a brand-new photo resets them.
  - The file is read off the main thread, turned upright: first a copy of at most 1600 dots on the long side, 0.15 s later the full one, capped at 6048 dots on the long side (a 48-megapixel photo is shown as about 27). One photo is read at a time (`PhotoDecoder`); a photo stepped past before its turn is skipped. The photo before stays on show until the new one is read. A file that cannot be read shows "This photo cannot be shown here. It is in the iPhone's Photos."
- Only the iPad/Mac side changed in 0.7; no new message, any iPhone version from 0.6 works.
- 0.9 Bin in the open photo: a "Bin" button (trash sign, the word, and the key ⌫ when a keyboard is there; white on a dark capsule with a white outline, 28 pt high) sits 12 pt left of Close. It calls `RemoteModel.binAndStep`: the copy on this device is removed and `binPhotos` is sent, as in Sort (3.6s) — the iPhone lists the photo and asks before deleting. Then `ViewerRules.afterBin(index:count:)` picks the photo shown next: the next older one (it now has the binned one's place); after the oldest, the one before it; none left = the open photo closes. Key: Delete (⌫), no modifier. No question is asked first, because nothing is deleted on the iPhone until "Delete" is pressed there or "Delete on iPhone" in the strip; "Keep them" takes the photo off that list (its copy on the iPad/Mac does not come back in this session).
  - Bin does nothing (the photo stays) when the key is only held down (Mac: repeated key signals are ignored), when the press comes within 0.6 s (`ShootRules.keyGap`) of the Bin before or of this photo coming on show — so a second press, or a burst photo that slipped in, never bins a photo not yet seen — and when the iPhone is not connected (note "Not binned: the iPhone is not connected"; in the big photo from Photos the button is then grey).
  - While Photos or Settings lies over the open photo, its Delete and arrow keys rest, so the page's own keys win.
  - The strip under the picture says "1 photo binned here" on the iPad and Mac (`BinRules.lineHere`; before 0.9 the Mac also said "on the iPad"). The iPhone's own line is unchanged.
  - A note ("Photo taken" …) sits 84 pt up while a photo is open, above the zoom bar and the "Nothing sharp found" pill.
  - In a view narrower than 460 pt (Pro open on an upright iPad) the "2 of 7" pill moves to the top left, clear of Bin and Close.
- 0.9 Sharpness marks on the open photo: the button "Sharpness" (half-filled triangle + the word) in the bottom bar, right of the zoom buttons behind a thin line. On = words in the marks' colour on a light capsule; the choice is kept (`viewerSharp`, this device). The marks use the colour chosen in Helpers (`peakColour`, blue at first) and mean the same as on the live picture: a sharp edge.
  - How: the copy on show is drawn grey at up to 1920 dots on the long side (`SharpFinder`), `Analysis.stillSharp` looks for a brightness jump over `edgeLevel` (the live picture's rule) at that size and sets a mark in a mask half as wide and high (960) where any of the four fine points is an edge. So a slightly soft photo gets few marks. Found off the main thread, one photo at a time, again for the quick small copy and for the full one; while it works the triangle is a small spinner. Marks of another copy are never drawn over a photo.
  - The marks are drawn over the photo with the same size and position, so they zoom and move with it. Shown smaller than the marks were found, they are smoothed so thin lines do not drop out; otherwise they are drawn as crisp points.
  - Fewer marks than 1 point in 5 000 (`Analysis.nothingSharp`): no marks, and a pill "Nothing sharp found" just above the bottom bar.
- 0.9 Keys are shown inside their buttons when a keyboard is there (`Keys.present`: always on the Mac; on the iPad when a hardware keyboard is connected).

### 3.6h Hands-free (0.5)
- Button "Hands-free" with two switches, both off at first: "Say cheese" (`Command.cheese(Bool)`) and "Raise a hand" (`Command.raiseHand(Bool)`). The button shows a light capsule when either is on (like Burst and Live Photo). Photo mode only; nothing happens while a video records.
- Say cheese: the iPhone listens (speech recognition on the iPhone; nothing leaves it) and takes the photo when the heard words end in "cheese" (`CheeseRules.heard`; "cheeses" too; "cheesecake" does not count). After a shot, "cheese" is ignored for 3 s (`CheeseRules.pause`). The first time the iPhone asks for microphone and speech; when refused, `cheeseAvailable` is false and the switch says so.
- Raise a hand: an open hand held up in front of the iPhone (at least 4 fingers pointing up from their knuckle, all tips above the wrist, each tip 1.15 times farther from the wrist than its knuckle; `HandRules.isRaisedOpenHand`) seen in 3 checks in a row (`seenInARow`, about half a second) starts a 3-second timer (with the light cue, if on). Then hands are ignored for 6 s (`HandRules.pause`).

### 3.6j Setups (0.5)
- Button "Setups" in the column. Tapping a setup applies: mode, kind, flash, timer, burst, Live Photo, RAW, shape, zoom and brightness.
- Menu: the setups, "Save current as…" (a page with a name field, Cancel and Save) and "Edit setups…" (rename, delete by swipe, reorder by drag; Done).
- Three at the start: Close-up, Night, Portrait.
- Kept in iCloud (key-value store), so the iPad and the Mac share them. The remote sends the single commands one by one; the iPhone needs nothing new.

### 3.6i Two remotes at once (0.5)
- An iPad and a Mac can be connected to the same iPhone together. Both see the live picture and both can steer; the last command counts.
- The iPhone says "Steered by iPad and Mac" (before: one name). The camera state field `remotes` lists the names of the connected remotes. An older iPhone accepts one remote only.

### 3.6k Warning sounds (0.5)
- The iPad/Mac plays a warning sound and shows a note when the iPhone's battery reaches 15 % (and is not charging), and when the iPhone gets hot (Heat serious or critical). Once per event; again after the cause has gone and come back.
- Settings switch "Warning sounds" (iPad/Mac), on at first, kept on that device.

### 3.6l Pick white (0.5)
- Pro panel button "Pick white" (white eyedropper). After pressing it, the next tap in the picture is used (`Command.whiteAt(x:y:)`, 0…1 from top left of the upright picture).
- The iPhone averages the colour of the tapped patch and sets new white balance gains that make it grey (`WhiteRules.gains`): the smallest gain is 1, none above the camera's maximum gain; nothing happens when the patch is too dark (any channel at or under 0.04).
- White balance then shows as set by hand (purple dot on Pro); its Auto switch puts it back.

### 3.6m Hold-still meter (0.6)
- Switch "Wait until still" (`Command.holdStill(Bool)`), in the Kind menu, on at first. Camera state: `holdStill`, `steadiness`, `waitingForStill`.
- The meter reads the gyroscope: turning speed (length of the rotation vector, radians per second) at or above `StillRules.shaky` = 0.35 reads 0; no turning reads 1; in between it is 1 - speed / 0.35 (`StillRules.steadiness`).
- Smoothed: the new reading counts 0.25, the old value 0.75 (`StillRules.smoothed`), so one jolt does not jump the meter.
- Word under the meter: Still at 0.8 or more (`stillEnough`), Nearly still from 0.5, otherwise Moving (`StillRules.word`).
- HDR, Focus stack and Night wait until the meter reads at least 0.8, at most `longestWait` = 3 s; then they go ahead anyway. While waiting the pill says "Hold still…" (`waitingForStill`).
- Shown on the iPad/Mac and on the iPhone. Meaning of the mark: the steadiness meter (Signs).

### 3.6n Handheld merges (0.6)
- Switch "Line up shots (no stand)" (`Command.alignShots(Bool)`), on at first; camera state `alignShots`.
- Before merging, the iPhone lines each shot of a series up with the first one, so HDR, Focus stack and Night work held in the hand. Before 0.6 a stand was needed.
- Off = the shots are merged as taken (the 0.5 behaviour, for a stand).

### 3.6o Movement shutter (0.6)
- On the iPad/Mac the live picture takes a drag: "Drag a box where something will move". The box (`Box`, 0...1 from top left of the upright picture, at least 5 % wide and high, kept inside the picture) is sent as `Command.motionWatch(MotionWatch?)`; nil stops watching. Camera state `motionWatch`.
- Sensitivity (`MotionWatch.sensitivity`, normal = 2): 1 "Big movement", 2 "Normal", 3 "Smallest movement" (`MotionRules.title`).
- The iPhone compares two small grey pictures of the box. A pixel counts as changed when its brightness moves by more than `pixelStep` = 28 (of 255). The photo is taken when the changed share of the box reaches 12 % (Big), 5 % (Normal) or 2 % (Smallest) (`MotionRules.share`).
- After each shot, movement is ignored for `pause` = 3 s. A Stop button ends the watch.
- The box is drawn dashed in indigo on the live picture (iPad/Mac and iPhone). Photo mode only.

### 3.6p Follow focus (0.6)
- Button "Follow", then "Tap what focus should follow". The tap point (0...1, upright picture) is sent as `Command.track(x:y:)`; `Command.stopTracking` ("Stop following") ends it.
- The iPhone keeps focus and brightness on the tapped person or animal while it moves. Camera state `tracking` holds the followed box, or nil.
- Drawn as a white solid box on the live picture.

### 3.6q Framing guide (0.6)
- Switch "Say where to stand" (`Command.framingGuide(Bool)`). The iPhone looks for faces and speaks the hint out loud; the same words show in a pill on the iPad/Mac (camera state `framingGuide`, `framing` = `FramingHint`: people, text, allIn).
- Rules (`FramingRules.hint`), boxes in the upright picture as seen from the iPhone (not mirrored): the nearest edge margin is `margin` = 6 %.
  - Nobody: "Nobody in the picture".
  - Faces at both edges: "Step back". Faces at the picture's left edge: "Step left". At the right edge: "Step right" (left and right are the people's own sides when they face the iPhone).
  - A face at the top edge: "Lower the iPhone or step back".
  - Group narrower than half of `smallest` (25 % of the width) and the biggest face under 6 % wide: "Come closer".
  - Otherwise "You're in" (1 person) or "All 2 in" (n people). The pill is green when `allIn`.

### 3.6r Ghost (0.6)
- On the iPad/Mac, in Photos: pick an earlier photo and "Use as ghost". It shows see-through over the live picture (this device only, no command to the iPhone).
- Slider for the strength, 35 % at first. "Ghost off" removes it. Use: repeat the same view later.

### 3.6s Keep or bin (0.6)
- A Sort screen on the iPad/Mac: one photo big, buttons Keep and Bin (swipe right = Keep, left = Bin), a count like "3 of 12".
- Bin removes the iPad/Mac copy and sends `Command.binPhotos([file names])`. The iPhone keeps the list without doubles, order kept (`BinRules.adding`), and shows it in the state field `binned`.
- iPhone and iPad show "N photos binned on the iPad" (`BinRules.line`; "1 photo binned on the iPad") with "Delete on iPhone" (`Command.deleteBinned`; the iPhone asks once more with Apple's own confirmation) and "Keep them" (`Command.keepBinned`: forgets the list, keeps the photos).
- Keep leaves everything as it was.

### 3.6t Video frame rate and steady video (0.6)
- Choice in Video mode (`Command.frameRate(Int)`): 24 "Film look.", 30 "Normal video.", 60 "Smooth movement.", 120 and 240 slow motion (`FrameRateRules.all`).
- 120 and 240 play at 30, so 4x and 8x slower (`slowFactor`), no sound. Titles "120 slow-mo", "240 slow-mo".
- Only the rates the lens can do are offered (`FrameRateRules.available(maxRate:)`; 30 always there). Camera state `frameRate`, `frameRates`.
- The live picture to the iPad/Mac never goes above 30 a second: every n-th frame is sent, n = rate / 30, at least 1 (`previewEvery`).
- Switch "Steady video" (`Command.stabilize(Bool)`): the iPhone's own video stabilisation; camera state `stabilize`.

### 3.6u Background blur (0.6)
- Button "Blur" for normal photos, with a strength slider 0...1 (`Command.blur(Double?)`; nil = off; 0.5 at first, `BlurRules.standard`). Camera state `blur`, `blurAvailable`.
- With depth (dual camera): the lens opening it imitates goes from f/8 (light) to f/1.4 (strong): 8 - strength x 6.6 (`BlurRules.aperture`).
- Without depth: a person outline is cut out and the rest blurred with a radius of strength x width / 60 pixels, at least 2 (`BlurRules.radius`). Only people blur then.
- Off for HDR, Focus stack, Night and video.

### 3.7 Photos
- Every photo is saved in the iPhone's Photos; a full copy is sent to the iPad/Mac right away (thumbnail in the column). A short note "Saved in the iPhone's Photos" shows for a few seconds.
- Photos page: this session's photos only; tap one to open it big; full-colour Kodak yellow "Save to Photos" (red words) and Share.
- 0.9: the big photo there has the same "Bin" button top right on the photo (`BinButton`; same rule and key as 3.6g; after the last photo the page closes; grey while the iPhone is not connected) and the Sharpness button.
- 0.7: the big photo there is the same view as 3.6g (zoom, move, arrows, "2 of 7"); the title is the name of the photo on show, and Save to Photos, Share and "Use as ghost" act on that photo.
- Session copies live in the app's own folder on the iPad/Mac. A new session starts when the app is connected afresh; old copies are cleared then unless saved.

## 4. iPhone screen
- Alone: camera picture full screen, its own shutter and lens buttons, the line "Open AMS Camera on your iPad or Mac to steer this iPhone." and Settings.
- Steered: picture dimmed (if "Dim the iPhone while steered" is on), big label "Steered by iPad" (or "Steered by Mac"), the timer countdown, "Recording 0:42", photos taken count, and a "Disconnect" button.
- Screen stays awake while the app is open.

## 5. Settings
Gear with the word "Settings". Contains:
- Version line "Version 0.9 (11)".
- How it works (parts: Connect, The live picture, Taking pictures, Photo kinds, Steady shots, Background blur, Hands-free, Movement shutter, Follow focus, Say where to stand, Setups, Ghost, Stream Deck, Helpers, Pro, Video, Your photos, Keep or bin, On the iPhone, Good to know; each one picture, day and night, and a few one-sentence lines).
- What's new (every version, newest first).
- Signs in this app.
- "Save every photo here too" — iPad/Mac; off at first; also saves each incoming copy to Photos on that device.
- "Dim the iPhone while steered" — iPhone; on at first.
- "After each photo" — iPad/Mac; Keep it open (at first) / Show for 2 s / Don't show (0.7; before: the switch "Show each photo for 2 s"; see 3.6g).
- "Warning sounds" — iPad/Mac; on at first (0.5; see 3.6k).
- "Shutter sound" — iPad/Mac; on at first (key `shutterSound`, this device only); off = blink only, no sound (0.4).
Edit pages have Cancel and Save/Done; on the Mac Escape is Cancel.

## 6. Colours (each means ONE thing)
- Kodak yellow: main buttons only (Connect, Save to Photos, Disconnect, Done in Pro…), with Kodak red words. Also the app icon tile (thin black lines, 0.9) and the numbered circles in How it works (yellow with red numbers).
- White: lens and focus (chosen lens circle, focus square, Locked).
- Amber: flash on.
- Orange: timed shooting (timer, countdown, time-lapse).
- Red: recording a video.
- Pink: too bright.
- Blue: sharp.
- Green: straight (level); also the framing pill when everyone is in (0.6).
- Indigo dashed box: the Movement shutter is watching (0.6). White solid box: Follow focus (0.6).
- Purple: Pro / set by hand.
Main buttons are always full colour, never grey. Works by day and by night.

## 7. Camera state shown by the remote (defaults)
Lenses 1 and 2; zoom 1 (min 1, max 10); mode Photo; flash Off; timer 0; burst off; Live Photo off; RAW off; brighter/darker 0 (range −3…3); not locked; all Pro values Auto (ISO 100, shutter 1/125, 5500 K, focus 0.5 when taken by hand); time-lapse interval 5 s; battery unknown until sent; clicks (optional, shutter counter) none; heat Cool; picture aspect 3:4; picture shape 4:3.
Commands from the remote: shutter, cancel countdown, set zoom, focus point, lock, brighter/darker, mode, flash, timer, burst, Live Photo, RAW, ISO, shutter speed, white balance, manual focus, all automatic, time-lapse interval, helpers, picture shape, timed shutter (seconds; 0.3), request key frame; 0.5: `photoKind(PhotoKind)`, `lightCue(Bool)`, `cheese(Bool)`, `raiseHand(Bool)`, `whiteAt(x, y)`.
Camera state 0.5, all optional, so older iPhones simply lack them: `kind` (PhotoKind), `series` (SeriesProgress: kind, taken, total, merging), `lightCue`, `torchAvailable`, `cheese`, `cheeseAvailable`, `raiseHand`, `remotes` (names). A missing field means: kind Normal, no series, light cue off, no torch, cheese and hand off, one remote. iPhone and iPad/Mac must run the same version.

0.6 commands: `holdStill(Bool)`, `alignShots(Bool)`, `motionWatch(MotionWatch?)`, `track(x, y)`, `stopTracking`, `framingGuide(Bool)`, `frameRate(Int)`, `stabilize(Bool)`, `blur(Double?)`, `binPhotos([String])`, `deleteBinned`, `keepBinned`.
Camera state 0.6, all optional: `holdStill`, `steadiness`, `waitingForStill`, `alignShots`, `motionWatch`, `tracking`, `framingGuide`, `framing`, `frameRate`, `frameRates`, `stabilize`, `blur`, `blurAvailable`, `binned`. A missing field means: all off, no list. Both devices must run 0.6.

## 8. Stored where
- Setups (0.5): iCloud key-value store, shared by the iPad and the Mac.
- Photos and videos: the iPhone's Photos.
- Session copies of photos: the iPad/Mac, in the app's own folder.
- Settings: on each device, in the app's own settings.
- The last iPhone for reconnecting: on the iPad/Mac.
- No account, no analytics; no photo or sound leaves the devices (setups only go through your own iCloud).

## 9. Permissions
- Speech recognition and Microphone (iPhone, for "Say cheese", 0.5).
- Camera (iPhone).
- Microphone (iPhone, for video sound).
- Photos, add only (iPhone; iPad/Mac for "Save to Photos" and "Save every photo here too").
- Local network (both) with Bonjour service `_amsphoto._tcp`.

## 10. Limits
- The app must stay open on the iPhone.
- Night is 8 merged shots (0.5), not Apple's own Night mode; no Photographic Styles (Apple keeps them for its own Camera).
- RAW and 48 MP only on iPhones that have them.
- Videos stay on the iPhone.
- Live picture is about 0.25 s behind; lowered when the iPhone is hot; never above 30 a second (0.6).
- Handheld merges (0.6) line shots up; a moving subject still blurs in a merge.
- Slow motion (120, 240) has no sound; only people blur without depth.
- Delete on iPhone always asks once more (Apple's own confirmation).

## 11. Tests
- Rule tests in Core (PhotoCore): lens buttons and labels, zoom selection and clamping, shutter stops and text, ISO/Kelvin/brighter-darker/focus texts, timers and time-lapse intervals, burst count, clock text, tap point rotation, level tilt and "Straight" at < 1°, wire frames, parameter sets, video frames, photo file encoding.
- 0.5: kinds (counts, focus stack positions, night exposure), cheese words, raised open hand, white gains, series text, wire fields.
- 0.6: still meter and words, movement share by sensitivity, framing hints, frame rates and slow-motion factor, blur aperture and radius, bin list, wire fields.
- 0.7: the big view (zoom limits, fit, real size and double tap, how far a photo may be moved, neighbours, flick, zoom words) and the stored "After each photo" choice.
- One screen test that finds things by their identifier; 0.7 adds one for the open photo (Close, older/newer, zoom in, "2 of 3").
- Apple's run after each push is the safety net.

## 12. Version
0.8 (build 10), 29 Dec 2026 (the right side in two columns under the headings Shot, By itself, Tools; Photos beside the shutter; modes in one row; iPad/Mac side only). 0.7 (build 9), 29 Dec 2026 (tighter right column, Mac menus look like the other buttons, a new photo stays open with zoom and arrows; iPad/Mac side only). 0.6.2 (build 8), 8 Dec 2026 (0.6.2: the first line of How it works, "Course: learn it with a practice screen" (`guide-course`), opens https://claude.ai/artifact/VcrZxU55H27WWyqH76GFNB in the browser). 0.6.1 (build 7), 1 Dec 2026 (0.6.1: Mac only, the app file is now "AMS Camera Companion.app", before AMSPhotoCompanion.app; module and executable keep the old joined name). 0.6 (build 6), 29 Nov 2026. What's new and How it works are in Settings and come from `Guide.swift`.

## 13. Stream Deck and amsphoto:// links (0.2)
- Deck Mate page "Photo" (15 keys) comes up by itself when AMS Camera Companion is in front on the Mac. Keys: Shutter, Photo, Video, Time-lapse, Timer (Off → 3 s → 10 s), .5×, 1×, 2×, Zoom in, Zoom out, Brighter, Darker, Lock, Shape (4:3 → 16:9 → 1:1), Photos.
- A key "Photo" on Life › Money & home opens the app.
- The keys use links starting with `amsphoto://`:
  - `amsphoto://shutter`
  - `amsphoto://shutter/3` (0.3; the held Shutter key: a 3-second timer just for this shot). Only timer values 3 or 10 are accepted; any other value is a plain shutter.
  - `amsphoto://mode/photo`, `amsphoto://mode/video`, `amsphoto://mode/timelapse`
  - `amsphoto://timer/next` (Off → 3 s → 10 s)
  - `amsphoto://zoom/0.5`, `zoom/1`, `zoom/2`, `zoom/5`, `zoom/in` (×1.25), `zoom/out` (÷1.25)
  - `amsphoto://brighter` (+1/3), `amsphoto://darker` (−1/3)
  - `amsphoto://lock` (on/off)
  - `amsphoto://aspect/next`, `aspect/4:3`, `aspect/16:9`, `aspect/1:1`
  - `amsphoto://flash/next`
  - `amsphoto://photos`, `amsphoto://settings`
- A link does nothing when no iPhone is connected, except `photos` and `settings`.

## 13b. Deck Mate pictures (0.3)
- The Shutter key: holding it = 3-second timer (`amsphoto://shutter/3`); a small white dot on the key means "hold does something else" (Deck Mate's own sign).
- The .5×, 1× and 2× keys show a lens drawing: an outer ring with an inner ring, smaller for .5×, bigger for 2×. The Shape key shows a frame drawing (16:9 and 1:1 frames over each other). Before 0.3 these 4 keys showed words only.
- They are own PNG pictures `picture:photo-lens-05`, `picture:photo-lens-1`, `picture:photo-lens-2` and `picture:photo-shape` in Deck Mate's Pictures folder.

## 0.6 (29 November 2026)
- New: hold-still meter (3.6m); handheld merges (3.6n); movement shutter (3.6o); follow focus (3.6p); framing guide (3.6q); ghost (3.6r); keep or bin (3.6s); video frame rate and steady video (3.6t); background blur (3.6u).
- New: 12 commands and 14 optional camera state fields (section 7).
- Updated: How it works (new parts Steady shots, Background blur, Movement shutter, Follow focus, Say where to stand, Ghost, Keep or bin, Video; changed Photo kinds), Signs (5 new), this specification.
- New guide pictures: steady, blur, movement, follow, framing, ghost, sort, video (each -light and -dark).
- Version 0.6 (build 6).

## 0.5 (29 November 2026)
- New: light cue (3.6e); photo kinds HDR, Focus stack, Night with the button "Kind" (3.6f); show each photo for 2 s (3.6g); Say cheese and Raise a hand under "Hands-free" (3.6h); setups (3.6j); two remotes at once (3.6i); warning sounds (3.6k); Pick white (3.6l).
- New: Helpers grid Thirds / Golden / Cross / Off (before: thirds on/off) and sharpness-mark colour Blue / White / Red / Yellow (before: blue only).
- New: commands `photoKind`, `lightCue`, `cheese`, `raiseHand`, `whiteAt(x, y)`; optional camera state fields `kind`, `series`, `lightCue`, `torchAvailable`, `cheese`, `cheeseAvailable`, `raiseHand`, `remotes`.
- New: Settings switches "Show each photo for 2 s" and "Warning sounds", both on at first.
- New: permissions Speech recognition and Microphone for "Say cheese".
- Updated: How it works (new parts Photo kinds, Hands-free, Setups; changed Connect, Taking pictures, Helpers, Pro, Your photos, On the iPhone, Good to know), Signs (9 new), this specification.
- Version 0.5 (build 5).

## 0.4 (29 November 2026)
- New: shutter click and white blink on the iPad/Mac remote for every photo the iPhone really takes (burst: each photo; time-lapse: each photo; video: none). See 3.6d.
- New: Settings switch "Shutter sound" (iPad/Mac, on at first, key `shutterSound`, this device only); off = blink only.
- New: camera state field `clicks` (optional); older iPhones fall back to the photos-taken count.
- Updated: How it works (Your photos), Signs (new "White blink"), this specification.
- Version 0.4 (build 4).

## 0.3 (29 November 2026)
- Changed: name AMS Photo Companion → AMS Camera Companion; under the icon "AMS Photo" → "AMS Camera". Reason: the app works the iPhone's camera from the iPad or Mac; photos just go into Photos. Bundle id, settings, link unchanged. The Deck Mate key and page are still "Photo".
- New: hold the shutter 0.5 s = 3-second timer for that shot, whatever the Timer setting (a quick press: unchanged). Words "Hold: 3 s timer" under the shutter (hidden while recording/time-lapse runs or a countdown is on). iPad/Mac and iPhone alone. Video/Time-lapse: hold starts after 3 s, hold while running stops. Accessibility action "3-second timer".
- New: Stream Deck: hold the Shutter key = `amsphoto://shutter/3` (3 or 10 accepted, else plain shutter); `Command.timedShutter(Int)`.
- Changed: Deck Mate keys .5×, 1×, 2× and Shape show drawings (4 keys; before words only; 11 keys still words).
- Changed: iPhone and iPad/Mac must both run 0.3 (new message).
- Updated: How it works (Connect, Taking pictures, Stream Deck), Signs (Orange includes the hold timer), the live-screen guide pictures, this specification.
- Version 0.3 (build 3).

## 0.2 (29 November 2026)
- New: picture shapes. Button "4:3" (symbol aspectratio, shape word under it) in the right column, under Live Photo/Burst, above Helpers; cycles 4:3 → 16:9 → 1:1 (before: always 4:3). 16:9 and 1:1 are cut from the middle.
- New: darkened bands on the live picture (iPad/Mac and iPhone) show what is cut off.
- New: photos, burst, time-lapse and Live Photos are cut to the shape on the iPhone before saving and sending. Videos always 16:9 (button hidden in Video). RAW stays full 4:3, the normal copy is cut. The shape follows the picture (upright 16:9 = 9:16).
- New: Stream Deck page "Photo" with 15 keys, shown by itself when the app is in front on the Mac; key "Photo" on Life › Money & home opens the app; amsphoto:// links (section 13); "Shape" is a Stream Deck key.
- Changed: Kodak look. App icon: plum tile with white lines (1.9) → Kodak yellow tile with thin black lines (0.9). Main buttons: indigo with white words → Kodak yellow with Kodak red words. Numbered circles in How it works: yellow with red numbers.
- Changed: yellow means only "main button" (before also chosen lens, focus square, Locked: 3 uses). These 3 are now white. Burst and Live Photo when on: light circle behind them (before: yellow).
- Updated: How it works (new part "Stream Deck"; changed "The live picture" and "Taking pictures"), Signs in this app (new "Shape" and "Darkened bands"; "White square", "Locked", "White circle with ×", "White", "Yellow" changed; "Indigo" removed), this specification.
- Version 0.2 (build 2).

## 0.9.1 (build 12), 31 Dec 2026 — the setup name box

The only typed field (a setup's name, sheets Save setup and Rename) shows the word Name and a framed box (`SeenBox`, `App/Sources/SeenBox.swift`), with "For example Evening light" while empty, on iPhone, iPad and Mac.
