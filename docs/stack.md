# Stack

Proposed on 2026-12-10, waiting for Tost's yes.

| Part | Choice | Why |
| --- | --- | --- |
| App | Native Swift, with SwiftUI and AppKit | It has to float above full-screen apps and cover every display |
| Storage | Apple Reminders through `EventKit` | Notes reach the iPhone with no server and no account |
| Reading dates | `NSDataDetector` plus our own rules | It read the example sentence correctly, and the on-device model didn't |
| Importance | A list of words per language | Free, instant and predictable |
| Voice | `AVSpeechSynthesizer` | Built in, with an Italian voice already installed |
| Calls | `kAudioDevicePropertyDeviceIsRunningSomewhere` | It tells when another app uses the microphone, without recording anything |
| Adding from iPhone | An Apple Shortcut | No iPhone app to build or review |

## Not tested yet

- Whether the Shortcut can set the date by itself. If it can't, the Mac sets it when it next wakes.
- Whether screen sharing without a microphone can be detected.
