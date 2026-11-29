# AMS Camera Companion

(Called AMS Photo Companion until 0.2; the name under the icon is "AMS Camera". Bundle id and the link between devices are unchanged.)

One app for iPhone, iPad and Mac. The iPhone is the camera; the iPad or Mac shows its live picture and steers it
(zoom, focus, brightness, timer, burst, Live Photo, video, time-lapse, Pro values). The two link directly over
Apple's peer-to-peer Wi-Fi — no network needed.

- `Core/` — the rules (messages, picture checks, camera ladders, guide texts). `swift test --package-path Core`.
- `App/` — the screens and the camera. `xcodegen generate`, then open `AMSPhotoCompanion.xcodeproj`.
- `Docs/SPEC.md` — the full specification.
- `Tools/release.sh <build>` — archive and upload to TestFlight (iPhone/iPad and Mac).
- Demo mode for tests and guide pictures: launch with `-demo` (plus `-demoLooking`, `-demoPro`, `-demoPhotos`, `-demoSharp`, `-demoCountdown`, `-demoSteered`, `-demoSettings`, `-demoGuide`, `-demoSigns`).
