# SagittWidgets Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new app `SagittWidgets/` (Flutter, Windows): 7 Sagittarix widgets on the desktop, snapping to the icon grid, in full and neutral mode.

**Architecture:** One transparent Flutter window over the whole work area, attached to the desktop layer and clipped (`SetWindowRgn`) to the widgets' rectangles. Data read from the Sagittarix database read-only (a new core API, without registering components). The apps publish a “snapshot” about themselves in their own component, and a widget sends them requests (`reroll`, `panic`, `focus`) through its own component `widgets` — nobody writes into someone else's data.

**Tech Stack:** Flutter/Dart (SDK ^3.13.5 like the core), `sagittarix_core` (`../sagittarix_core`), `sqlite3`, `window_manager` (already in the core), new: `win32` + `ffi`, `tray_manager`, `hotkey_manager`, `launch_at_startup`.

**Spec:** `docs/superpowers/specs/2026-11-25-sagittwidgets-design.md` (mockups: Figma “SagittWidgets — prototypy”).

## Global Constraints

- Platform: Windows. The primary monitor at first.
- Grid cell = desktop icon spacing × DPI (at 100% usually ~76 px); widget = `n × cell − 2 × 4 px`.
- Sizes: Phrase 4×2, Progress 2×2, Tasks 3×3, Dom link 3×2, Slideshow 2×3, Panic 1×1, Timer 2×1.
- Colors: accent = the app's `accent_color` (default `0xFF8B5CF6`); Dom = `0xFFE11D48`; Panic = `0xFFFF6B81`. Glass: background `0xFF0B0A12` @ 62% + white 5%, border white 10% (full: accent 40% + accent glow α .2, blur 30), blur 22, radius 20 (1×1: 16).
- A widget never writes to the components `puppy`/`kitty`/`dom`/`browser` and never opens them through `openSagittarixComponent` (that registers the component = a write).
- Panic takes the same path as in the app (`_doPanic`) and is visible in both modes.
- Neutral mode = the widgets' switch **or** the app's `neutral_mode`; no particles and no glow.
- The “hide everything” shortcut: Ctrl+Alt+H by default.
- Animations stand still when: `sagittarixMotion == false`, the system has animations turned off, a full-screen window is in the foreground, on battery power, in neutral mode. Particles ~30 fps.
- UI texts in English (as in the apps), code comments in English.

## Design refinements (they came out of the code)

1. **Reroll without writing into someone else's data.** The widget draws a phrase itself (a shared function in the core) from the list in the snapshot and sends a `reroll` request with the chosen `phraseId`. The app applies it right away if it is running, or at the next start. Until then the widget shows the phrase it drew.
2. **“Open the app”:** the apps have no second-instance lock, and two copies writing the same database lose data. If the app is running (snapshot refreshed < 75 s ago), the widget sends a `focus` request. If not, it starts the `exe` from the snapshot.
3. **Dom link:** the buttons open or activate Sagitt.Dom (`focus`). Sending commands from the widget is a separate stage, because the Dom's outbox lives in the memory of its app.
4. **Tasks:** the task in progress (`task`) + the queue from the Dom (`queue`) as to do, today's entries from `recent` as done, the header `doneToday / dailyGoal`, all from `SubStatus`. No new task logic.
5. **Slideshow:** the first shared collection `SharedCollections.list(owner: 'browser')`, images only, `previewUrl`. The badge shows the position (`7/40`), not “new”.

## Review Focus

1. A click on a widget while the app is already running → a second copy must not start (data loss). Test in Task 3 (`isRunning`) and Task 9.
2. An old `panic` waiting in the queue must not fire hours later when the app starts → `panic` requests older than 10 s are skipped. Test in Task 3.
3. Several rerolls with the app closed → only the newest is applied. Test in Task 3.
4. A DPI or resolution change → saved positions off the screen or overlapping → clamping to the grid and moving to a free cell. Test in Task 5.
5. No database, no app or a snapshot from an older version → an empty widget state, no exception. Test in Task 2 and Task 3.

---

### Task 1: Spike — a window on the desktop layer with a region (the project's risk)

First the proof that the idea works. No widget UI.

**Files:**
- Create: `SagittWidgets/` (`flutter create --platforms=windows --org com.sagittarix --project-name sagitt_widgets SagittWidgets`), `pubspec.yaml` with `sagittarix_core: {path: ../sagittarix_core}`, `win32`, `ffi`
- Create: `SagittWidgets/lib/win/desktop_window.dart`
- Modify: `SagittWidgets/lib/main.dart`

**Interfaces:**
- Produces (`desktop_window.dart`):
  - `Future<void> attachToDesktop()`: a frameless, transparent window with no taskbar icon, over the work area of the primary monitor, attached to the desktop layer (WorkerW/Progman, like Rainmeter's “On Desktop”), resistant to Win+D.
  - `void setRegion(List<Rect> rects)`: window region = the union of the rectangles (physical pixels); `[]` = the whole window.
  - `Size iconCell()`: desktop icon spacing in physical px (`SystemParametersInfo SPI_ICONHORIZONTALSPACING/SPI_ICONVERTICALSPACING`).
  - `double dpiScale()`, `Rect workArea()`.
  - `Stream<void> explorerRestarted()`: the `TaskbarCreated` message, after which `attachToDesktop()` has to be called again.

- [ ] **Step 1:** Create the project and dependencies; `flutter pub get` passes.
- [ ] **Step 2:** `main.dart` draws 2 colored rectangles at the cells (1,1)–(4,2) and (6,1)–(7,2), with a region only on them.
- [ ] **Step 3: Manual check** (`flutter run -d windows`):
  - the rectangles lie under other windows, and clicks next to them reach the desktop and icons,
  - after Win+D and after `taskkill /f /im explorer.exe & start explorer` the rectangles come back,
  - at 150% scaling the cell sizes grow in proportion.
  Write the results in `SagittWidgets/README.md` (section “Desktop layer”). **If Win+D or an Explorer restart cannot be handled, stop and go back to the author**, because that undermines approach A.
- [ ] **Step 4: Commit** `feat(widgets): desktop-layer window spike`

### Task 2: Core — reading other components' documents without registration

**Files:**
- Modify: `sagittarix_core/lib/src/store/sagittarix_store.dart`, `sagittarix_store_native.dart`, `sagittarix_store_web.dart`
- Test: `sagittarix_core/test/read_document_test.dart`

**Interfaces:**
- Produces:
  - `Future<String?> readSagittarixDocument(String componentId, String key)`: `SELECT value FROM <id>_kv WHERE key=?`; `null` when the table or key is missing; writes nothing (no entry in `sagittarix_components`). Web: `null`.
  - `Future<int> sagittarixDataVersion()`: `PRAGMA data_version` on the shared connection (it changes after a write from another process). Web: `0`.

- [ ] **Step 1: Tests** (with `debugUseSagittarixDatabaseAt` on a temporary file):
  - `reads a key another component wrote`: `openSagittarixComponent('puppy',…)`, `setString('state','{"x":1}')` → `readSagittarixDocument('puppy','state') == '{"x":1}'`.
  - `missing component returns null and registers nothing`: `readSagittarixDocument('nope','k') == null` and `SELECT count(*) FROM sagittarix_components WHERE id='nope'` = 0.
  - `data version changes after a write from another connection`: a second connection `sqlite3.open(path)` writes to `puppy_kv` → `sagittarixDataVersion()` differs from the previous reading.
- [ ] **Step 2:** `cd sagittarix_core && flutter test test/read_document_test.dart` → FAIL (no function).
- [ ] **Step 3:** Implementation; validate the table name with the same regex as the component id (`^[a-z][a-z0-9_]{1,31}$`), because it goes into the SQL.
- [ ] **Step 4:** Test → PASS; `flutter test` of the whole core → PASS.
- [ ] **Step 5: Commit** `feat(core): read other components' documents read-only`

### Task 3: Core — the widget bridge (snapshot, requests, draw)

**Files:**
- Create: `sagittarix_core/lib/src/widgets/widget_bridge.dart`, `sagittarix_core/lib/widget_bridge.dart` (export)
- Test: `sagittarix_core/test/widget_bridge_test.dart`

**Interfaces:**
- Consumes: `readSagittarixDocument`, `sagittarixDataVersion` (Task 2), `SubStatus` (`dom/sub_status.dart`).
- Produces:
  - `T? pickWeighted<T>(List<T> items, double Function(T) weight, {bool Function(T)? avoid, Random? random})`: the logic of the current `_pickPhrase` (skips `avoid` only with >1 element; empty → `null`).
  - `class WidgetPhrase { String id; String text; double weight; }` + `toJson`/`fromJson`.
  - `class WidgetSnapshot { String app; String exe; int accent; bool neutral; Map<String,Object?> status; WidgetPhrase? phrase; List<WidgetPhrase> phrases; int lastRequestId; DateTime at; SubStatus get subStatus; bool isRunning(DateTime now) /* at < 75 s ago */; }` + `toJson`/`fromJson` (missing fields → defaults, never an exception).
  - `const widgetSnapshotKey = 'widget_snapshot'`.
  - `enum WidgetRequestKind { reroll, panic, focus }`; `class WidgetRequest { int id /* microsecondsSinceEpoch */; String app; WidgetRequestKind kind; String? phraseId; }` + JSON.
  - `Future<WidgetSnapshot?> readWidgetSnapshot(String app)`.
  - `Future<List<WidgetRequest>> pendingWidgetRequests(String app, int lastHandled)`: reads `widgets`/`requests`, filters by `app` and `id > lastHandled`, in order.
  - `List<WidgetRequest> requestsToApply(List<WidgetRequest> pending, DateTime now)`: keeps the **last** `reroll`, the last `focus`, `panic` only if younger than 10 s; ordered by `id`.
  - `class WidgetRequestWatcher { WidgetRequestWatcher({required String app, required int Function() lastHandled, required Future<void> Function(WidgetRequest) onRequest, required Future<void> Function() heartbeat}); void start(); void stop(); }`: checks `sagittarixDataVersion()` every 1 s, on a change reads the requests and calls `onRequest` for `requestsToApply`; calls `heartbeat` every 30 s.

- [ ] **Step 1: Tests:**
  - `pickWeighted avoids current when possible` (2 elements, `avoid` one, seed → always the other); `single item is returned even if avoided`; `empty → null`.
  - `snapshot from older app parses with defaults`: `WidgetSnapshot.fromJson({'app':'puppy'})` → `phrases.isEmpty`, `lastRequestId == 0`, `subStatus.level` without an exception.
  - `isRunning`: `at = now − 74 s` → true, `now − 76 s` → false.
  - `only newest reroll is applied`: 3× reroll → 1 (the last).
  - `stale panic is dropped`: panic `now − 11 s` → skipped; `now − 2 s` → stays.
  - `pending filters by app and lastHandled`.
- [ ] **Step 2:** `flutter test test/widget_bridge_test.dart` → FAIL.
- [ ] **Step 3:** Implementation.
- [ ] **Step 4:** Test → PASS.
- [ ] **Step 5: Commit** `feat(core): widget bridge (snapshots, requests, weighted pick)`

### Task 4: puppy and kitty — snapshot, requests, shared draw

The same changes in `SagittPuppy/lib/main.dart` and `SagittKitty/lib/main.dart` (the files are almost identical).

**Files:**
- Modify: `SagittPuppy/lib/main.dart`, `SagittKitty/lib/main.dart`
- Test: `SagittPuppy/test/widget_bridge_app_test.dart`, `SagittKitty/test/widget_bridge_app_test.dart`

**Interfaces:**
- Consumes: everything from Task 3.
- Produces: in the app's component, the key `widget_snapshot`, in which:
  - `status` = `_domStatus()`, `phrase` = `_currentPhrase(data, now)`,
  - `phrases` = `_eligiblePhrases(data, now)` (banner),
  - `accent` = `data.accentColor`, `neutral` = `data.neutralMode`,
  - `exe` = `Platform.resolvedExecutable`, `lastRequestId`, `at`.

- [ ] **Step 1: Tests** (modeled on `test/app_smoke_test.dart`):
  - `buildWidgetSnapshot` with data of 3 phrases (one turned off) → `phrases.length == 2`, `phrase.id == currentPhraseId`.
  - `applyWidgetRequest(reroll, phraseId: X)`: X is eligible → `currentPhraseId == X`; X is not eligible → another eligible one is drawn.
- [ ] **Step 2:** Tests → FAIL.
- [ ] **Step 3:** Implementation:
  - `_pickPhrase` delegates to `pickWeighted`.
  - Top-level `WidgetSnapshot buildWidgetSnapshot(LocalAppData data, DateTime now, int lastRequestId)`.
  - The main state publishes a snapshot at startup, after every `_save` and in `heartbeat`.
  - `WidgetRequestWatcher` starts in `initState` of the main state:
    - `reroll` → `_save(copyWith(currentPhraseId: …))` with validation,
    - `panic` → `_doPanic()`,
    - `focus` → `windowManager.show()` + `focus()`.
  - `lastRequestId` in memory, published in the snapshot.
- [ ] **Step 4:** Tests → PASS; `flutter test` in both apps → PASS.
- [ ] **Step 5: Commit** `feat(puppy,kitty): publish widget snapshot and handle widget requests`

### Task 5: Grid and layout (pure logic)

**Files:**
- Create: `SagittWidgets/lib/grid.dart`, `SagittWidgets/lib/layout_store.dart`
- Test: `SagittWidgets/test/grid_test.dart`

**Interfaces:**
- Produces:
  - `enum WidgetKind { phrase, progress, tasks, domLink, slideshow, panic, timer }` with `int get cols`, `int get rows` (sizes from Global Constraints).
  - `class Placement { WidgetKind kind; int col; int row; Rect rectIn(GridSpec g); bool overlaps(Placement o); }`.
  - `class GridSpec { Size cell; int cols; int rows; static GridSpec fromArea(Rect workArea, Size cell); }`.
  - `Placement snap(GridSpec g, WidgetKind kind, Offset topLeft)`: the nearest cell, clamped to the grid.
  - `Placement? nearestFree(GridSpec g, Placement want, List<Placement> others)`: the nearest free cell (distance in cells), `null` when the grid is full.
  - `List<Placement> reflow(GridSpec g, List<Placement> saved)`: clamps to the grid and separates collisions (in order, the first one stays).
  - `LayoutStore`: `Future<List<Placement>> load()` / `save(List<Placement>)`, `bool neutral`, `String source` (`'puppy'|'kitty'`); kept in the component `widgets` (`openSagittarixComponent('widgets', name: 'SagittWidgets', version: 1)`), key `layout`. The default layout is as in the desktop mockup.
  - `rectIn` = `col*cell.w + 4, row*cell.h + 4, cols*cell.w − 8, rows*cell.h − 8`.

- [ ] **Step 1: Tests:**
  - `snap rounds to nearest cell`: cell 76×76, `Offset(10*76+31, 6*76+22)` → (10, 6).
  - `snap clamps inside grid`: a 4×2 dropped on the last column → `col == cols − 4`.
  - `nearestFree skips occupied`: (10,6) taken by a 2×2 → the result does not overlap it and is the nearest.
  - `reflow after smaller screen` (Review Focus 4): a layout from a 20×12 grid on 14×9 → all inside the grid, no collisions.
  - `rectIn applies 4 px margin`.
- [ ] **Step 2:** `cd SagittWidgets && flutter test test/grid_test.dart` → FAIL.
- [ ] **Step 3:** Implementation.
- [ ] **Step 4:** Test → PASS.
- [ ] **Step 5: Commit** `feat(widgets): icon grid, snapping and layout store`

### Task 6: Ecosystem data

**Files:**
- Create: `SagittWidgets/lib/data/ecosystem.dart`
- Test: `SagittWidgets/test/ecosystem_test.dart`

**Interfaces:**
- Consumes: Task 2, Task 3, `SharedCollections.list`, `SubStatus.fromJson`.
- Produces:
  - `class EcosystemState { WidgetSnapshot? app; SubStatus? dom /* from 'dom'/'link' → last_status */; DateTime? domAt; List<SharedMediaItem> slides; String? pendingPhraseText; }`.
  - `class Ecosystem extends ValueNotifier<EcosystemState> { Ecosystem(LayoutStore store); void start(); Future<void> reroll(); Future<void> panic(); Future<void> open(String app); }`:
    - polls `sagittarixDataVersion()` every 2 s and reloads on a change,
    - `reroll` draws `pickWeighted(app.phrases, avoid: current)`, appends a `WidgetRequest` to `widgets`/`requests` (the list trimmed to the 50 newest) and sets `pendingPhraseText` as long as `app.lastRequestId < id`,
    - `open` with `isRunning` sends `focus`, otherwise `Process.start(exe, [], mode: ProcessStartMode.detached)`,
    - `panic` sends `panic`.

- [ ] **Step 1: Tests** (a temporary database, the snapshot saved through `openSagittarixComponent('puppy')` in the test):
  - `reroll writes a request and shows pending phrase until handled`,
  - `open sends focus when app is running and never starts a process` (an injected `processStarter` that must not be called),
  - `no database → empty state` (Review Focus 5).
- [ ] **Step 2:** Tests → FAIL. **Step 3:** Implementation. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(widgets): ecosystem data and requests`

### Task 7: Core — shared particles

**Files:**
- Modify: `sagittarix_core/lib/src/ui/sagittarix_effects.dart`
- Test: `sagittarix_core/test/kit_test.dart` (add to it)

**Interfaces:**
- Produces: `class SparkleField extends StatefulWidget { SparkleField({required Color accent, int count = 8, int seed = 0, bool enabled = true}) }`, the same dots as in `_BackdropPainter` (they float, twinkle, 40 s cycle, ~30 fps). `_BackdropPainter` uses the same drawing function `paintSparkles(Canvas, Size, double t, Color accent, List dots, double strength)`, with no change in look.

- [ ] **Step 1: Test** `SparkleField paints nothing when disabled or motion off` (pump, `sagittarixMotion = false` → no active ticker).
- [ ] **Step 2:** FAIL → **Step 3:** implementation → **Step 4:** PASS + the whole `flutter test` of the core.
- [ ] **Step 5: Commit** `feat(core): reusable SparkleField`

### Task 8: Views of the 7 widgets

**Files:**
- Create: `SagittWidgets/lib/ui/widget_shell.dart`, `SagittWidgets/lib/ui/widgets/{phrase,progress,tasks,dom_link,slideshow,panic,timer}.dart`
- Test: `SagittWidgets/test/widgets_test.dart`

**Interfaces:**
- Consumes: `EcosystemState`, `Ecosystem`, `SparkleField`, `NeonTitle`, `NeonPulse`, `FrostedPanel`, `accentLight`.
- Produces:
  - `WidgetShell({required WidgetKind kind, required Color accent, required bool neutral, required bool motion, required Widget child})`,
  - `Widget buildWidget(WidgetKind kind, EcosystemState s, Ecosystem e, {required bool neutral, required bool motion})`.

The look is 1:1 with Figma (page “Widgety”, Full/Neutral variants). Texts:
- **Phrase:** full = the phrase text; neutral = `Hidden · hover to reveal` (hovering shows the phrase). `Reroll` button.
- **Progress:** `Lv N`, `xp / xpForNext XP` (neutral `NN%`), `N-day streak` (neutral `N d`).
- **Tasks:** tasks according to item 4 of the refinements; neutral: `done / goal`, `done today`, `Next · HH:mm`; click → `open(app)`.
- **Dom link:** `puppy · connected` if `domAt` < 2 min, otherwise `last seen HH:mm`; neutral `Connected`; buttons → `open('dom')`.
- **Slideshow:** crossfade every 8 s, neutral covered with an eye-off icon.
- **Panic:** `STOP` with `NeonPulse`.
- **Timer:** the session from `SubStatus.session` or the task from `task`, the ring runs down; without a session the widget shows `No timer`.
- **Motion** according to the “Motion spec” panel, controlled by `motion`.

- [ ] **Step 1: Tests (widget tests):**
  - `neutral phrase hides text` (no phrase text, `Hidden · hover to reveal` is there),
  - `panic looks the same in both modes` (the same text `STOP` and color `0xFFFF6B81`),
  - `missing data shows empty states` (`EcosystemState()` → every widget builds without an exception),
  - `reroll button calls ecosystem.reroll`.
- [ ] **Step 2:** FAIL → **Step 3:** implementation → **Step 4:** PASS.
- [ ] **Step 5:** Compare a screenshot (`flutter run`) with Figma by hand.
- [ ] **Step 6: Commit** `feat(widgets): seven widget views`

### Task 9: Desktop — placement, dragging, region, motion

**Files:**
- Create: `SagittWidgets/lib/ui/desktop_canvas.dart`, `SagittWidgets/lib/win/motion_gate.dart`
- Modify: `SagittWidgets/lib/main.dart`
- Test: `SagittWidgets/test/desktop_canvas_test.dart`

**Interfaces:**
- Consumes: Task 1, 5, 6, 8.
- Produces:
  - `DesktopCanvas({required GridSpec grid, required LayoutStore store, required Ecosystem eco, required ValueListenable<bool> motion})`,
  - `MotionGate extends ValueNotifier<bool>` (every 5 s: `sagittarixMotion`, `SPI_GETCLIENTAREAANIMATION`, a full-screen window in the foreground through `SHQueryUserNotificationState`, battery through `GetSystemPowerStatus`).

Behavior:
- A `Stack` of widgets in `rectIn`.
- **Dragging:**
  - region = the whole screen, a grid of dashed cells around the cursor, the target cell in the accent with a glow, the hint `C × R · snap to icon grid`,
  - on release: `snap`, and on a collision `nearestFree`; a spring jump of 200 ms; `store.save`; the region back to the widgets' rectangles,
  - Esc cancels and puts the widget back in its place.
- After startup and after `explorerRestarted`: `attachToDesktop`, `reflow`, `setRegion`.

- [ ] **Step 1: Tests:**
  - `drop snaps and saves` (a simulated drag → `store.save` with the new `col/row`),
  - `drop on occupied cell moves to nearest free`,
  - `escape cancels drag`.
- [ ] **Step 2:** FAIL → **Step 3:** implementation → **Step 4:** PASS.
- [ ] **Step 5: Manual check:**
  - dragging all 7 widgets, clicks next to them reach the desktop,
  - CPU in Task Manager when idle < 2%, and with a full-screen game the animations stand still.
- [ ] **Step 6: Commit** `feat(widgets): desktop canvas with snapping and motion gate`

### Task 10: Tray, shortcut, autostart, release

**Files:**
- Create: `SagittWidgets/lib/tray.dart`
- Modify: `SagittWidgets/lib/main.dart`, `build_releases.ps1`, `README.md` (table of apps), `SagittWidgets/README.md`
- Test: by hand

**Interfaces:**
- Consumes: `LayoutStore`, `DesktopCanvas`.
- Produces: the tray menu `Neutral mode` (switch) · `Hide all  Ctrl+Alt+H` · `Source: puppy / kitty` · `Start with Windows` · `Reset layout` · `Quit`; the global shortcut Ctrl+Alt+H hides and shows everything (region `[]` + `hide()`).

- [ ] **Step 1:** Implementation of the menu, the shortcut (`hotkey_manager`) and autostart (`launch_at_startup`).
- [ ] **Step 2: Manual check:**
  - every menu item works, the shortcut works from another app too,
  - switching neutral changes all widgets,
  - `neutral_mode` turned on in puppy forces neutral mode.
- [ ] **Step 3:** Add SagittWidgets to `build_releases.ps1` the same way as the other Windows apps; the release build passes.
- [ ] **Step 4: End-to-end check:**
  - puppy open: Reroll in the widget changes the phrase in the app within ≤ 2 s; Panic works like the panic button in the app,
  - puppy closed: Reroll shows a new phrase, and after it starts puppy has the same one,
  - Open with the app running does not open a second copy.
- [ ] **Step 5: Commit** `feat(widgets): tray, hotkey, autostart and release build`
