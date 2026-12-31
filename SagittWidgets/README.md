# SagittWidgets

Sagittarix widgets on the Windows desktop. The app is the base, and every widget is a module added and removed in the settings panel. Design: `../docs/superpowers/specs/2026-11-25-sagittwidgets-design.md` and `../docs/superpowers/specs/2026-12-30-sagittwidgets-modules-design.md`.

## Use

- The widgets sit on the desktop's icon grid. Drag a widget: the grid appears, and on release the widget jumps to the nearest free cell. Esc cancels. Each screen size keeps its own layout, so moving widgets over Remote Desktop leaves the big monitor alone.
- Menu of the icon next to the clock: `Settings…`, `STOP`, `Neutral mode`, `Hide all` (also Ctrl+Alt+H from any app), `Quit`.
- Settings panel (`Settings…` or the right mouse button on a widget): adding and removing widgets, the settings of each one, autostart, animations, the hide shortcut, the data source, laying everything out again. Changes work right away; X or Esc closes the panel.
- STOP stops Edge, Mantra and Spiral, silences Inspection until the end of the day (at least 12 hours) and sends `panic` to puppy/kitty. It resets nothing.
- Neutral mode also turns on by itself when `neutral_mode` is on in puppy/kitty.
- A widget writes nothing into the data of other apps: it leaves requests (`reroll`, `panic`, `focus`) in its own component `widgets`, and the apps pick them up.
- Animations stand still when motion is turned off in the system, with a full-screen app and on battery.

## A new module

One file in `lib/modules/` with a `WidgetModule` description (identifier, name, size in cells, settings, look) and one entry in `lib/modules/all.dart`. The panel shows its settings by itself. A module keeps its own data in `ModuleData` (key `module:<id>`). Anything that runs by itself for some time inherits from `RunningState`: it waits while the widgets are hidden and ends on STOP. Do not change the identifier, because it is in saved layouts.

Installer: `powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1`.

## Desktop layer

One Flutter window over the work area of the primary monitor (`lib/win/desktop_window.dart`):

- while the settings panel is open it becomes an ordinary window with the keyboard, and during an Inspection call it is above other windows, but without the keyboard (`WindowLayer`),
- frameless, transparent (`window_manager`), `WS_EX_TOOLWINDOW` (not on the taskbar) and `WS_EX_NOACTIVATE` (a click does not bring it above other windows),
- the window's owner is `Progman`, so Win+D does not hide it,
- `SetWindowRgn` clips the window to the widgets' rectangles, so clicks next to them reach the desktop,
- after an Explorer restart (the old `Progman` disappears) the window is attached again.

Checked 2026-11-25 (Windows 11, 100%): the window lies under other windows, survived Win+D (`Shell.Application.ToggleDesktop`), alpha and rounded corners work, icon grid reported by the system: 110×80 px.
To check by hand: Explorer restart, 150% scaling.
