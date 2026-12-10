# Stack

How Strillo is built. Agreed with Tost on 2026-12-10.

| Part | Choice | Why |
| --- | --- | --- |
| App | Native Swift, with SwiftUI and AppKit | It has to float above full-screen apps and cover every display |
| Storage | Apple Reminders through `EventKit` | Notes reach the iPhone with no server and no account |
| Reading sentences | Our own rules for Italian and English, in `Core` | Apple's date finder missed "fra un'ora", and the on-device model got dates wrong |
| Voice | `AVSpeechSynthesizer` | It's built in, and it uses the best voice the user has downloaded |
| Calls | Core Audio's list of the processes using the microphone | It tells a call from dictation, without recording anything or asking for a permission |
| Project file | XcodeGen, from `project.yml` | The Xcode project stays out of git |

## Where things are

- `Core` has the sentence reader and the rules for when to yell. `cd Core && swift test` tests it.
- `App` has the windows, the voice and the connection to Reminders.
- `scripts/build.sh` builds `build/Strillo.app`.

## Checking a change without disturbing anyone

Both commands need a debug build, from `scripts/build.sh Debug`, and use made-up notes.

- `build/Strillo.app/Contents/MacOS/Strillo --rehearse` goes through the whole app with invisible windows and prints what's on the screen after each step. The terminal needs Accessibility access, because it presses the real buttons.
- `build/Strillo.app/Contents/MacOS/Strillo --snapshot <folder>` draws every screen to a PNG.

`Strillo --demo --mute` works in any build. It shows made-up notes and never speaks.

## Not tested yet

- Whether screen sharing without a microphone can be detected.
