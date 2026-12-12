# Design spec

How the app looks and moves. `mockups/app/` shows every screen, and `mockups/app/style.css` has the exact values.

## Signature moment

When a note is due, the app's mouth fills the screen and shouts it. Each time it's ignored, the face gets redder and the voice louder. The buttons never move, so they're always easy to click.

## Note sizes

A note's urgency sets its size, color and face.

| Time left | Look | Color | Width |
| --- | --- | --- | --- |
| More than 24 hours, or no time | A line in the sleeping note, which is a small face until it's clicked | Grey | 62 px closed, 236 px open |
| 24 hours or less | Small note, no face | Blue `#8fbdff` | 196 px |
| 3 hours or less | Annoyed face | Amber `#ffb340` | 310 px |
| 30 minutes or less, or late | Angry face | Red `#ff5242` | 470 px |
| Being done now | Smiling face and a timer | Green `#86dba6` | 300 px |

While one note is being done, all the others move into the sleeping note.

## Type

- **SF Pro Rounded** for note titles, the yell and headings. It's the system font's rounded design, so the app doesn't ship a font file.
- **The system font** for everything else, with tabular figures for times.

## Color

Text on notes is `#1f1014` in both themes, because notes keep their colors in dark mode. Panels are white in light mode and `#261a1f` in dark mode. The mouth is `#33060d`.

## Motion

- A note changes size in 350 ms, easing out.
- The mouth opens in 320 ms. From the second yell, the teeth and tongue tremble.
- A finished note pops and shrinks away in 420 ms.
- Reduce Motion turns all of it off.
