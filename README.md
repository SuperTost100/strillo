<p align="center">
  <img src="docs/assets/icon.png" width="80" height="80" alt="">
</p>

<h1 align="center">Strillo</h1>

<p align="center">
  A Mac notes app that keeps your notes on screen and yells at you when it's time.<br>
  Say what you have to do in one sentence, and Strillo won't let you forget it.
</p>

<p align="center">
  <a href="https://github.com/SuperTost100/strillo/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/SuperTost100/strillo/ci.yml?branch=main&label=checks"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-ff5242"></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#documentation">Documentation</a>
</p>

<img alt="Strillo yelling across the whole screen: an angry face whose open mouth holds the note &quot;Write to the club&quot;, due in 24 minutes, with the buttons Do it now, Later and Already done" src="docs/screenshots/yell.png">

## What it does

**Add a note in one sentence.** Press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>N</kbd> and say or type something like "write to the club by tomorrow at 14, very important". Strillo reads the time, whether it's a deadline and whether it's important, in English or Italian, and shows what it understood before you save.

**Keep your notes in sight.** Notes float above every window, and they grow and get angrier as their time gets closer: blue within a day, amber within 3 hours, red within 30 minutes. Notes that can wait sleep inside a small face you can drag anywhere.

**Get yelled at.** When a note is due, a furious sergeant reads it aloud and Strillo covers every display until you pick Do it now, Later or Already done. A deadline yells an hour early, or 5, 2 and 1 hours early if it's important, then every 10 minutes.

**Finish what you start.** Do it now turns the note into a timer and calms every other note. After 25 minutes Strillo asks whether you've finished.

**Be left alone when it matters.** Strillo stays quiet from midnight to 8:00, waits while another app uses the microphone for a call, and asks about notes without a time only once a day. <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>Esc</kbd> closes any yell.

<table>
  <tr>
    <td width="50%"><img alt="A red note with an angry face: Write to the club, 13:43, 24 min left" src="docs/screenshots/note-urgent.png"></td>
    <td width="50%"><img alt="A green note with a smiling face timing Write to the club: 24:41, asks if you've finished at 25:00" src="docs/screenshots/doing.png"></td>
  </tr>
  <tr>
    <td>A note 24 minutes before its time.</td>
    <td>The same note after Do it now.</td>
  </tr>
</table>

## Install

There's no download yet, because the app isn't signed with a Developer ID, so you build it yourself. You need a Mac with Apple silicon, macOS 15 or later, Xcode and [Homebrew](https://brew.sh).

```bash
git clone https://github.com/SuperTost100/strillo.git
cd strillo
brew install xcodegen                           # makes the Xcode project from project.yml
xcodebuild -downloadComponent MetalToolchain    # the voice model needs Apple's Metal compiler
scripts/build.sh                                # builds build/Strillo.app, signed to run on this Mac only
open build/Strillo.app
```

Move `build/Strillo.app` to Applications if you want to keep it.

### First launch

Strillo lives in the menu bar and has no Dock icon. The welcome window asks for access to Reminders, offers to open Strillo when the Mac starts and lets you hear a yell.

The sergeant's voice is a 2 GB download that you start from the menu, and it needs a Mac with at least 16 GB of memory. Until then, and on smaller Macs, Strillo yells with the Mac's own voice, distorted.

To look around without touching your reminders, start it with made-up notes and no sound:

```bash
build/Strillo.app/Contents/MacOS/Strillo --demo --mute
```

## Your data

Your notes are reminders in a list called Strillo in Apple Reminders, and you can pick another list in Settings. Strillo makes the list in your default Reminders account, so the notes reach your iPhone when that account is iCloud. Strillo has no server, no account and no analytics.

- **Voice download:** the [Qwen3-TTS model](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-0.6B-Base-8bit) comes from Hugging Face, only when you start the download. Every yell is then made on your Mac.
- **Calls:** Strillo reads which apps are using the microphone from macOS. It never records or listens.

## Develop

```bash
(cd Core && swift test)                               # the sentence reader and the yell schedule
scripts/build.sh Debug                                # a debug build, which adds the test modes below
build/Strillo.app/Contents/MacOS/Strillo --snapshot shots   # draws every screen to PNG files
```

The other test modes are in [How Strillo is built](docs/stack.md#checking-a-change-without-disturbing-anyone).

## Documentation

| Read this                                    | To learn                                         |
| -------------------------------------------- | ------------------------------------------------ |
| [How Strillo is built](docs/stack.md)        | The parts, the voice model and the test modes    |
| [What Strillo does](docs/scope.md)           | The decisions behind each feature                |
| [Design spec](mockups/design-spec.md)        | Sizes, colors, type and motion                   |

## License

Strillo is under the [MIT license](LICENSE). The voice model it downloads, Qwen3-TTS, is under Apache-2.0, and [mlx-audio-swift](https://github.com/Blaizzy/mlx-audio-swift), which runs it, is under MIT.
