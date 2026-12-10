# Scope of the first version

Urlo (working name) is a Mac notes app that keeps Tost's notes in sight and interrupts him until he acts. Tost agreed to the points below on 2026-12-10.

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

## Still open

- Whether stickies stay on top of the windows or step aside to the screen edge.
- Whether an exact time ("domani alle 9") yells at that time instead of early.
- Whether a note can be marked so it never interrupts.

## What the checks on 2026-12-10 showed

Six sentences were tested on Tost's Mac (macOS 27.2).

| Reader | Read correctly | Got wrong |
| --- | --- | --- |
| `NSDataDetector`, Apple's date finder | His example, as tomorrow at 14:00, and "venerdì mattina" | "Entro il 18 alle 23:59" became today, and "fra un'ora" wasn't found |
| Apple's on-device model | "Molto importante" and most titles | His example became 02:00, "comprare il latte" got an invented time, and one title was reworded |

The date has to come from code rather than from the model, and the add box has to show what it understood so it can be corrected.

`EventKit` has no setting for the iPhone's urgent alarms, so an app can't turn them on through Reminders.
