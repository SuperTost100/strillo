# Scope of the first version

Strillo, called Urlo in the mockups, is a Mac notes app that keeps Tost's notes in sight and interrupts him until he acts. Tost agreed to the points below on 2026-12-10.

## What it does

- **Notes with a time** take over every display when they're due.
- **Notes without a time** stay visible and interrupt once a day, when he first unlocks the Mac.
- **The interruption** reads the note aloud, louder each time. Its main button is "Do it now", and the other way out is picking a new time.
- **Exceptions:** it waits during calls and screen sharing, and an emergency shortcut always closes it.
- **Storage:** notes live in Apple Reminders, so they reach the iPhone as normal notifications.
- **Adding a note:** one sentence dictated with Wispr Flow becomes a note with a deadline and an importance. His example is "scrivere a club entro domani alle 2. Molto importante."

## Decided after UX round 1

- Notes are stickies on top of the desktop.
- "Do it now" shrinks the note to a timer, which asks after 25 minutes whether he has finished.
- A deadline ("entro domani alle 2") yells early: 5, 2 and 1 hours before when it's very important, 1 hour before when it isn't. After that it yells every 10 minutes.

## Decided after UX round 2

- **The notes should overwhelm him.** "I must feel overwhelmed therefore I complete those." Stickies stay on top of every window, and the menu has no "Hide notes" command.
- **Sleep:** no yelling while he sleeps. A yell that would land at night comes the evening before.
- **Deadlines and exact times:** "entro domani alle 9" yells early, "domani alle 9" yells at 9:00.
- **"Just a note"** marks a note that stays visible and never interrupts.

## Decided after UI round 1

- **Look:** Face. Notes are characters that get angry as time runs out, and the yell is a mouth that fills the screen.
- **Calm notes fade back.** "Chill tasks, which are not imminent, should be less prominent." The overwhelm comes from the urgent notes only.
- **Sleep:** quiet from midnight to 8:00. A yell that would land then comes at 23:00 the evening before. The hours can be changed in the settings.

## Decided after UI round 2

- Notes that can wait share one sleeping note in the corner.
- The font and the colors stay as they are. `mockups/app/` is the reference for building.
- **Public:** "this should be a public repo and a public tool. It's just useful. Why gatekeep it?" Nothing in the app may assume one person's language, voice or setup.

## Decided before building

- The name is Strillo.
- The iPhone app and the iPhone shortcut come later, because they aren't a priority.

## Changed on 2026-12-10, after testing 0.0.1 dev

- **The sleeping note is closed until it's clicked.** "The notes that can wait are too prominent and cannot be moved." It's now a small face with a number, which opens into the list and can be dragged anywhere.
- **The voice is a furious sergeant**, made on the Mac by a model that takes a 2 GB download. Without the download, Strillo uses the Mac's own voice, distorted. Tost chose it from four samples because the first voice was "not that aggressive".

## Changed on 2026-12-12, after testing 0.0.3 dev

- **Note titles, the yell and headings use SF Pro Rounded**, the Mac's own rounded font, instead of Bricolage Grotesque, which looked "so ai". Tost chose it in UI round 3 over Anton and Permanent Marker. Colors, faces and buttons stay as they are.

## What the checks on 2026-12-10 showed

Six sentences were tested on Tost's Mac (macOS 27.2).

| Reader | Read correctly | Got wrong |
| --- | --- | --- |
| `NSDataDetector`, Apple's date finder | His example, as tomorrow at 14:00, and "venerdì mattina" | "Entro il 18 alle 23:59" became today, and "fra un'ora" wasn't found |
| Apple's on-device model | "Molto importante" and most titles | His example became 02:00, "comprare il latte" got an invented time, and one title was reworded |

The date has to come from code rather than from the model, and the add box has to show what it understood so it can be corrected.

`EventKit` has no setting for the iPhone's urgent alarms, so an app can't turn them on through Reminders.
