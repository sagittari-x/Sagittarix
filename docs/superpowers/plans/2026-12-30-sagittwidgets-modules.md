# SagittWidgets: modules and the settings panel — plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** SagittWidgets as a base with no knowledge of specific widgets, with modules added in the settings panel, six new modules and STOP in the base.

**Architecture:** Every widget is one file in `lib/modules/` with a `WidgetModule` description; `lib/modules/all.dart` is the only list. `LayoutController` holds what is on the desktop. The panel is drawn by the same window, which changes its layer for that time (`WindowLayer`). Modules get the base's services (STOP, hiding, full screen, summons) through `WidgetsHost`.

**Tech Stack:** Flutter 3.47.7, `sagittarix_core`, `window_manager`, `tray_manager`, `hotkey_manager`, dart:ffi. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-30-sagittwidgets-modules-design.md`

## Global Constraints

- UI texts in English, code comments in English.
- The identifiers of the seven current modules stay unchanged: `phrase`, `progress`, `tasks`, `domLink`, `slideshow`, `panic`, `timer`. New: `edge`, `permission`, `denial`, `inspection`, `mantra`, `spiral`.
- A widget does not write into the data of other apps. A module's settings and counters: the key `module:<id>` in the component `widgets`.
- STOP resets nothing and counts nothing as a failure.
- Neutral mode: no explicit content.
- The panel window cannot have dropdown lists or dialogs outside its own rectangle: the window region will cut them off.
- Tests on a temporary database; do not run the real app on the data from `%APPDATA%\Sagittarix`.

## Review Focus

1. Zero widgets on the desktop → the window must not cover the whole desktop (today an empty list means “the whole window”). Test in Task 2.
2. Update from 1.0.0 without a saved layout → seven widgets. Test in Task 1.
3. The computer wakes from sleep → an overdue Inspection call does not fire hours later. Test in Task 5.
4. A smaller screen → a widget with no room does not disappear from the list of added ones. Test in Task 1.
5. An Inspection call under other windows → it has to be visible, but without taking the keyboard and without explicit content on top. Test in Task 5, the window in Task 6.

## Files

| File | Role |
|---|---|
| `lib/modules/module.dart` | `WidgetModule`, `ModuleNeed`, `NumberSetting`, `TextsSetting`, `ModuleData`, `ModuleContext`, `WidgetsHost` |
| `lib/modules/all.dart` | the list of modules, the layout from 1.0 |
| `lib/modules/<id>.dart` | one module each (the current ones moved from `lib/ui/widgets/`) |
| `lib/layout_controller.dart` | added widgets: add / remove / place / tidy |
| `lib/ui/desktop.dart` | canvas + panel + summons; union of the regions |
| `lib/ui/settings_panel.dart` | settings panel |
| `lib/win/autostart.dart` | the autostart entry (from `tray.dart`) |

### Task 1: Modules, storage and layout

**Interfaces — Produces:**
- `class WidgetModule { String id, name, about; IconData icon; int cols, rows; ModuleNeed need; Color? color; bool alwaysFull; List<ModuleSetting> settings; Widget Function(ModuleContext) build; }`
- `ModuleData.number(NumberSetting) → int`, `.texts(TextsSetting) → List<String>`, `operator [](String)`, `put(String, Object?)`
- `LayoutStore extends ChangeNotifier`: `module(String id) → ModuleData`, `fromV1`, `motion`, `hideKey`, `stoppedAt`
- `LayoutController(LayoutStore, GridSpec)`: `placements`, `isAdded(id)`, `add(WidgetModule) → bool`, `remove(id)`, `place(Placement)`, `tidy()`, `set grid`
- core: `Future<int?> sagittarixComponentVersion(String id)`

- [ ] Tests (`test/layout_controller_test.dart`): unique ids; 1.0.0 without a layout → 7 widgets; fresh installation → 0; an unknown id in the saved data skipped; `add` without room → `false` and nothing changes; `remove` leaves `module:<id>`; a smaller screen and back → the widget returns; `tidy` does not change the set of widgets.
- [ ] Implementation, moving the seven widgets, old tests switched to the new names, `flutter test` green, commit.

### Task 2: Region, STOP, menu

**Interfaces — Produces:** `Desktop` calls `onRegion(List<Rect>? rects)`: `null` = the whole window, an empty list = nothing. `WidgetsHost.stop()`, `stopped` (Listenable), `hidden`, `quiet()`, `summon(String?)`.

- [ ] Tests: empty desktop → `[]`, not `null`; dragging → `null`; `stop()` sends `panic`, saves `stoppedAt`, notifies the modules.
- [ ] Menu: `Settings…`, `STOP`, `Neutral mode`, `Hide all`, `Quit`. The right mouse button on a widget shows `Settings` and `Remove` on it. Commit.

### Task 3: Panel

- [ ] Tests: the switch adds and removes; no room → the message `No room on the desktop`; the slider saves; texts: empty → defaults; Esc and X close; `Tidy up the layout`; region = widgets + panel.
- [ ] Settings of the current modules from the approved sketch: Phrase text size 12–28 (19), Today rows 3–8 (5), Slideshow every 4–60 s (8). Commit.

### Task 4: Edge, Permission, Denial, Mantra, Spiral

- [ ] Logic tests: Edge (interval ranges, an edge forces a break, goal and time end it, pause when hidden, STOP), Permission (0% never “yes”, 100% always, the lock survives a restart), Denial (calendar days, record), Mantra (too short a hold does not count, STOP does not reset), Spiral (warning once, end after the time, without animations the sentences change).
- [ ] Every module in both modes and without data, with no exception (the existing test will cover the new ones). Commit.

### Task 5: Inspection

- [ ] Tests: the number and range of times, a window across midnight, the same plan after a restart, an old time (> 60 s) skipped, silence in neutral mode / when hidden / in full screen / after STOP, on top first only the summons itself, the content after a click, “Done” and no answer counted. Commit.

### Task 6: The window on a built version

- [ ] Version 1.1.0 in `pubspec.yaml`. A temporary branch with a workflow: the real program on a Windows runner, a real mouse and keyboard. Check: a fresh start opens the panel; typing in the panel; Esc gives the keyboard back to the previous window; the widgets go back to the bottom; Win+D; a summons on top without taking the keyboard; update 1.0.0 → 1.1.0.

### Task 7: Release

- [ ] Tag `widgets-v1.1.0`, release notes, publication after checking, removing the test branch.
