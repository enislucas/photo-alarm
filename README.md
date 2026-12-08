# Photo Alarm

An iPhone alarm that only stops when you take a photo of a chosen thing in your house (or of a cat).

## How it works

- **Setup:** add a "thing to photograph" and take 3 to 5 photos of it in the app: a few angles, daylight and lamp light. Pick something far from your bed that never moves (security camera, sink, kettle).
- **Morning:** the alarm rings like Apple's own alarm, through silent mode and Focus (AlarmKit, iOS 26). Tap **Photo**, walk to the thing, take the photo. The phone compares it with the setup photos (Vision feature prints, all on the phone) and the alarm stops when it matches.
- **The cat:** "Any cat" needs no setup photos; Apple's animal detector looks for a cat. Any cat counts, even a picture of one.
- **Stop without the photo:** iOS always shows its own Stop control, so the app cannot remove it. Instead, unless the photo was taken, the alarm **rings again one minute later**.
- **Volume:** iOS does not let any app block the volume buttons. While the photo screen is open, the app plays its own alarm and keeps pushing the volume back to full.

## Install without a Mac

1. GitHub builds the app on a cloud Mac every time code is pushed (Actions tab, *Build the iPhone app*). Download the `PhotoAlarm-ipa` artifact and unzip it to get `PhotoAlarm.ipa`.
2. On Windows, install **Sideloadly** (sideloadly.io) and iTunes (from Apple, not the Microsoft Store version).
3. Connect the iPhone by USB, trust the computer, open Sideloadly, drop in `PhotoAlarm.ipa`, enter your Apple ID, Start.
4. On the iPhone: Settings › General › VPN & Device Management › trust your Apple ID. On iOS 16 and later also turn on Settings › Privacy & Security › Developer Mode.
5. With a free Apple ID the app works for 7 days; then install it again the same way (your alarms and photos stay).

## Build on a Mac instead

`brew install xcodegen && xcodegen generate`, open `PhotoAlarm.xcodeproj`, choose your team, run on the iPhone.

## Files

| | |
|---|---|
| `PhotoAlarm/Sources/AlarmService.swift` | AlarmKit: scheduling, ringing state, re-ring |
| `PhotoAlarm/Sources/Intents.swift` | the Stop and Photo buttons on the alarm |
| `PhotoAlarm/Sources/Matcher.swift` | photo comparison and the cat detector |
| `PhotoAlarm/Sources/Ringer.swift` | in-app alarm sound and volume push |
| `PhotoAlarm/Sources/Views.swift` | the screens |
| `Widget/` | lock-screen / Dynamic Island view |
| `project.yml` | XcodeGen project definition |
