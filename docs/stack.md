# Stack

How Strillo is built. Agreed with Tost on 2026-12-10.

| Part | Choice | Why |
| --- | --- | --- |
| App | Native Swift, with SwiftUI and AppKit | It has to float above full-screen apps and cover every display |
| Storage | Apple Reminders through `EventKit` | Notes reach the iPhone with no server and no account |
| Reading sentences | Our own rules for Italian and English, in `Core` | Apple's date finder missed "fra un'ora", and the on-device model got dates wrong |
| The sergeant's voice | [Qwen3-TTS](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-0.6B-Base-8bit) (Apache-2.0), run by [mlx-audio-swift](https://github.com/Blaizzy/mlx-audio-swift) (MIT) | It copies an angry recording, in Italian and English, on the Mac itself and for free |
| The voice without the download | `AVSpeechSynthesizer`, distorted | It's built in, so Strillo yells from the first minute |
| Calls | Core Audio's list of the processes using the microphone | It tells a call from dictation, without recording anything or asking for a permission |
| Project file | XcodeGen, from `project.yml` | The Xcode project stays out of git |

## The sergeant's voice

- The model is a 2 GB download that the user starts from the menu. It needs a Mac with 16 GB of memory, because it takes about 7.5 GB while it works.
- A yell takes a few seconds to make, so Strillo records each note's three yells when the note is added. A separate process does it (`Strillo --make-yells`), so the memory is free again afterwards.
- The model imitates `App/Resources/Sergeant.wav`. Some takes come out calm, so each line is recorded twice and the louder one stays.
- MLX runs only on Apple silicon, so the app does too.

## Where things are

- `Core` has the sentence reader and the rules for when to yell. `cd Core && swift test` tests it.
- `App` has the windows, the voice and the connection to Reminders.
- `scripts/build.sh` builds `build/Strillo.app`. It needs Apple's Metal compiler, which `xcodebuild -downloadComponent MetalToolchain` installs.

## Checking a change without disturbing anyone

These commands need a debug build, from `scripts/build.sh Debug`, and use made-up notes.

- `build/Strillo.app/Contents/MacOS/Strillo --rehearse` goes through the whole app with invisible windows and prints what's on the screen after each step. The terminal needs Accessibility access, because it presses the real buttons.
- `build/Strillo.app/Contents/MacOS/Strillo --snapshot <folder>` draws every screen to a PNG.
- `build/Strillo.app/Contents/MacOS/Strillo --yells <folder> <title>...` makes the yells for those titles and saves them without playing them. It downloads the voice first if it's missing.

`Strillo --demo --mute` works in any build. It shows made-up notes and never speaks.

## Not tested yet

- Whether screen sharing without a microphone can be detected.
