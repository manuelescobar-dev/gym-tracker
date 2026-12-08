# Gym Tracker

A minimal interval timer for iOS, built with SwiftUI.

- **Home**: one ring with the time left in the current phase. Its color shows the phase (warmup, work, rest, recovery, cooldown). Play/pause, stop, settings.
- **Configure**: countdown, warmup, exercise, rest, sets, cycles, recovery interval and cooldown.
- Each phase has its own tone, with ticks in the last 3 seconds. The tones are made in code, play over your music, and keep going when the phone is locked.

## Develop

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`:

```sh
xcodegen generate
open GymTracker.xcodeproj
```

Tests:

```sh
xcodebuild test -scheme GymTracker -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```
