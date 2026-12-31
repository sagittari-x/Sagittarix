# SagittWidgets: base, modules and the settings panel — design

Date: 2026-12-30 · Status: approved 2026-12-30 · Extends: `2026-11-25-sagittwidgets-design.md`

## Why

The author wants to focus on the widgets: the app should be only a base, and every widget a module that can be added and removed. The menu of the icon next to the clock should open a wider panel where settings are easy to change. On top of that, new widgets in the tone of a trainer/owner, useful also when Puppy and Kitty are not on the computer.

## Goals

- The base knows no specific widget. A new widget = one file and one entry in the list of modules.
- Settings panel: adding and removing widgets, the settings of each one, general settings.
- Six new modules that work on their own: Edge, Permission, Denial, Inspection, Mantra, Spiral.
- STOP always at hand, also without the Stop widget and without Puppy/Kitty.

## Out of scope

- Widgets downloaded separately, by other authors, custom skins.
- Two copies of the same widget.
- Lock, Verdict and Marks (they need Puppy or Kitty): the next stage.
- Changes in Puppy, Kitty, Dom and Browser.

## What must not break

- The current layout stays after an update. **Note:** version 1.0.0 saves the layout only after the first drag, so an existing installation may have no saved layout at all. Such an installation gets the seven current widgets, not an empty desktop.
- A widget still writes nothing into the data of other apps.
- STOP always wins and never costs anything.
- There is no explicit content in neutral mode.

## Approaches

**Modules**

| Approach | For | Against |
|---|---|---|
| **A. All modules in one program, switched on in the panel** (my proposal) | One process, shared data and animations, a small installer | A new widget needs a new version of the program |
| B. Every widget installed separately | Real independence | Flutter cannot load code into a finished program, so every widget would be a separate process (the current one takes about 150 MB) |

**Panel**

| Approach | For | Against |
|---|---|---|
| **A. The panel in the same window, which comes to the front for that time and accepts the keyboard** (my proposal) | One copy of the settings, changes visible on the widgets right away | While the panel is open, the widgets are above other windows too |
| B. A separate process with the settings | An ordinary Windows window | Each process keeps the settings in memory and saves the whole, so they would overwrite each other |
| C. An extended menu next to the clock | The least work | It has no room for sliders, lists or texts; the author wants a wider panel |

## Design

### Base

The desktop window, the grid and dragging, the menu next to the clock, the panel, neutral mode, hiding, reading the apps' data, STOP.

### Module

It describes itself: identifier, name, a one-sentence description, icon, size in cells, what it needs (nothing / Puppy or Kitty / Dom / Browser), color, a list of settings and its look. The identifiers of the seven current widgets stay as they are in the saved layouts.

- An added module goes to the nearest free place. When there is no room, the panel says so plainly and changes nothing.
- A removed module stops working in the background. Its settings and counters stay.
- A fresh installation starts with an empty desktop and the panel open.

### Menu next to the clock

`Settings…` · `STOP` · `Neutral mode` · `Hide all` · `Quit`. The data source, autostart and tidying move to the panel. The right mouse button on a widget: `Settings…` and `Remove`.

### Settings panel

The layout sketch is approved together with this document; the look is the same as in the other Sagittarix apps (dark glass, accent).

- **Widgets:** on the left a list of modules with a switch and the size, on the right the settings of the chosen one. This list replaces a separate gallery.
- **General:** autostart, neutral mode, animations, the hide shortcut (changeable), the data source (Puppy/Kitty), `Tidy up the layout` (lays out the added widgets again, adds and removes nothing).
- Changes work right away, without a “Save” button. The panel can be moved; X or Esc closes it. After closing, the window goes back under other windows and gives the keyboard back.
- STOP is in the panel too.

### New modules

| Module | What it does | Settings (default) |
|---|---|---|
| Edge 3×2 | Alternates “go” and “hands off” at random intervals. The “I'm on the edge” button counts an edge and forces a break. It ends after the time or the goal. | length 5–60 min (20), go up to 90 s (60), break from 10 s (20), goal 1–15 (5) |
| Permission 2×2 | The question “May I cum?” and a random answer: no / edges first / ruin it / yes. “No” locks the question. | chance of “yes” 0–100% (10), lock 1–12 h (4) |
| Denial 2×2 | Days since the last orgasm and the record. Confessing needs a confirmation and resets the counter. | none |
| Inspection 2×2 | A call at a random time, to be confirmed in time. Counts passed and missed ones, without penalties. | hours (18–23), calls per day 1–6 (3), time 20–180 s (60), texts |
| Mantra 3×2 | Hold and repeat aloud; a counter up to the full set. | repetitions 5–100 (20), hold 2–10 s (3), texts |
| Spiral 3×3 | A spiral with sentences in the middle. The first time it is turned on, a flicker warning, as in the core's trance. | tempo 1–10 (4), end after 5–60 min (15), texts |

- The built-in texts are in English, explicit, in the owner's tone. Your own lists are edited in the panel.
- Neutral mode: names and content covered, Inspection is silent.
- An Inspection call appears above other windows but does not take the keyboard. At first only “You're being called” is visible; the order appears after `Report`.
- Inspection is also silent in full screen and when the widgets are hidden. Calls missed then do not count.
- Hiding the widgets pauses Edge, Mantra and Spiral.
- With animations turned off the spiral stands still, and the sentences still change.

### STOP

Stops Edge, Mantra and Spiral on the spot, silences Inspection until the end of the day (and for at least 12 hours, because midnight may be close) and sends `panic` to Puppy/Kitty when there is one to send to. It works from the widget, the menu and the panel. It resets nothing and counts nothing as a failure.

## Left to the builder

- How to recognize an existing 1.0.0 installation without a saved layout.
- The technique of bringing the window to the front and giving the keyboard back after the panel closes.
- The split into files and tests: the list of modules, keeping the layout after an update, adding and removing, time and draw logic, STOP.

## Checking and release

Tests locally. GitHub Actions builds the program, because the author's computer has no build tools. The panel, the keyboard and the window order have to be checked on a built version. Release: `widgets-v1.1.0`.
