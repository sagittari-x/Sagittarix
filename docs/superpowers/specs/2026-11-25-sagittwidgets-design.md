# SagittWidgets — design

Date: 2026-11-25 · Status: awaiting approval · Mockups: Figma “SagittWidgets — prototypy” (approved 2026-11-25)

## Why

The state of the Sagittarix ecosystem should be visible on the Windows desktop without opening an app: progress and tasks, a quick reaction (also on the Dom's side), the current phrase with the option to redraw it, and simply the mood of the desktop. The widgets should look like Sagittarix, stand out on the desktop and — what Rainmeter lacks — snap to the desktop's icon grid instead of moving freely.

## Goals

- 7 widgets from the mockups: Phrase 4×2, Progress 2×2, Tasks 3×3, Dom link 3×2, Slideshow 2×3, Panic 1×1, Timer 2×1 (sizes in icon grid cells).
- Each in full and neutral mode; a “hide everything” keyboard shortcut.
- Dragging with snapping to the icon grid; positions remembered.
- Style from `sagittarix_core`: the accent chosen in the app (`sagittarixAccent`), Dom = `domAccent`, Panic = `#FF6B81`, `FrostedPanel` glass, `NeonTitle`, `NeonPulse`, particles as in `SagittarixBackdrop`.
- Phrase reroll works both with the app open and closed, without losing data.

## Out of scope

- A 3D mascot — a separate app in a different technology, later.
- Android (home screen widgets) — later; this project is Windows.
- A widget look editor, custom skins, third-party widgets.
- Velvet (a mockup, no data).

## What must not break (anti-goals)

- A widget never overwrites an app's data: puppy/kitty keep their whole state in memory and save it as a whole, so a direct write by a widget while the app is open would be overwritten or would overwrite the app's.
- Panic/safeword takes the same path as in the app and always wins — it is visible in neutral mode too.
- No explicit content in neutral mode (phrase hidden, tasks as numbers, slide covered, the “Notes” icon).
- It does not eat battery or CPU: animations stop when they make no sense.

## Constraints

- One database `%APPDATA%\Sagittarix\sagittarix.db` (SQLite WAL); app data is key/value documents of components (`puppy`, `kitty`, `dom`, `browser`) through `openSagittarixComponent`.
- The repo's rule: every app writes only to its own data; only the core changes the `sagittarix_*` tables.
- Flutter + `sagittarix_core` (by the path `../sagittarix_core`), `window_manager` is already in the core.

## Approaches

| Approach | For | Against |
|---|---|---|
| **A. One Flutter window over the whole desktop, clipped to the shape of the widgets** (chosen) | One Flutter engine (~80–120 MB in total), one animation loop, grid and snapping calculated in one place, dragging between cells without moving windows | The window has to be clipped by hand to the widgets' rectangles (`SetWindowRgn`) so that clicks next to them reach the desktop |
| B. A separate window for each widget (`desktop_multi_window`) | Natural window dragging | Every window is a separate Flutter engine: 7 widgets ≈ 7× the memory; state sync between engines |
| C. Rainmeter / native WinUI | The lightest | The whole theme and database logic a second time outside the core; the author chose Flutter on `sagittarix_core` |

The author left the choice of technology to me; I take **A** — the most efficient in Flutter and the simplest for grid snapping.

## Design

### App

A new folder `SagittWidgets/` (Flutter, Windows), dependent on `../sagittarix_core` like the other apps. A new dependency is `win32` (FFI to a few WinAPI functions — no C++ to write).

### Window

- One frameless, transparent window over the whole work area of the primary monitor, with no taskbar icon.
- Kept at the very bottom (above the wallpaper, under other windows) and resistant to Win+D — attached to the desktop layer the way Rainmeter does it (“On Desktop”).
- The window region = the union of the widgets' rectangles (`SetWindowRgn`), updated after every layout change; outside the widgets, clicks reach the desktop and icons.
- During a drag the region covers the whole screen, to draw the grid.

### Grid

- The cell size is read from the system: the spacing of desktop icons (`SystemParametersInfo` / `IconSpacing`, `IconVerticalSpacing`) × DPI scaling; at 100% this is usually ~76 px.
- A widget takes `n × cell` minus a 4 px margin on each side.
- Dragging: the grid appears around the cursor, the target cell glows, on release the widget jumps in (spring 200 ms). Cell taken → it jumps to the nearest free one.
- Positions are saved in cells (column, row), not in pixels — the layout survives a DPI change.

### Data

- Reading: the widgets open the components `puppy`/`kitty`/`dom`/`browser` read-only and refresh when the database changes (a cheap `PRAGMA data_version` check every ~2 s).
- Which app to show: a widget detects by itself which components have data; with both puppy and kitty, a choice in the widget's menu.
- Own settings (layout, mode, chosen sources) in a new component `widgets`.

### Actions (writing)

> Refined during planning (details in the plan, section “Design refinements”):
> - a widget never writes `current_phrase_id` itself. It draws a phrase and sends a request with the chosen id, and the app applies it right away or at startup.
> - “Open the app” with the app running = a `focus` request, because the apps have no second-instance lock.
> - the Dom's buttons only open Sagitt.Dom for now.
> - old `panic` requests (> 10 s) are skipped.
>
> The description below is the original one.

- **Phrase reroll:** the widget saves a request in its own component `widgets` (`request: reroll_phrase, app: puppy, id, time`).
  - App open → it carries out the request by the usual path (`_pickPhrase` without the current one) and saves the state as always.
  - App closed → the widget draws by itself with the same function, moved to the core, and saves `current_phrase_id`.
  - “Open” = the app refreshes a presence marker in the database every few seconds.
  - It needs small changes in puppy and kitty: the presence marker, request handling, a shared draw function in the core.
- **Tasks, slides, “Open puppy”:** open the app in the right place (a launch argument); the widget does not write.
- **Dom (check-in, order, trance):** through the same command outbox as Sagitt.Dom (`dom_commands` in the core).
- **Panic:** the same path as the panic button in the sub's app; it does not go through the request queue.

### Look and motion

As in Figma: `FrostedPanel` glass + a white 10% border + an accent glow in full mode; `NeonTitle` for numbers and the phrase; the main button filled with the accent and with `NeonPulse`. Motion follows the “Motion spec” panel: particles, hover, phrase crossfade with a flash, XP bar, timer ring, slide crossfade, snapping.

Animations stand still when: `sagittarixMotion` is off, the system has reduced animations, a full-screen app or a game is in the foreground, the laptop is on battery, neutral mode is on (no particles and no glow). Particles are refreshed at a lower rate (~30 fps).

### Neutral mode and hiding

- A switch in the tray menu and a global “hide everything” shortcut (Ctrl+Alt+H by default, changeable).
- Neutral: content as in the mockups; Panic unchanged.

### Startup

A tray icon (mode, hide, layout, close); an option to start with Windows.

## Left to the builder

- The exact technique of attaching to the desktop layer (WorkerW/Progman) and resistance to Win+D, an Explorer restart, multiple monitors (at first: the primary monitor).
- The loading order and handling a missing database (an empty widget state with a link to the app).
- Tests: grid and snapping logic, the request queue and the phrase draw — unit tests; the window — by hand.
