# sagitt.puppy

*Formerly "Good Boy". Part of the Sagittarix ecosystem.*

sagitt.puppy is a private, local-first personal task, progress, and training companion for adults. The user verifies a recipient's age personally before providing an installer. Installers are not published or distributed publicly online; the app does not add a separate in-app age gate.

The interface is English-only. The application is being built with Flutter for Windows, Android, iOS, and web. Windows and Android are the feature targets in the original product brief; iOS and web share the core where browser and operating-system capabilities permit.

## Sagittarix ecosystem

This app is **sagitt.puppy**, one component of **Sagittarix**: a family of apps in the same visual style that share one local database. This section is the reference for every Sagittarix app. The shared code itself lives in the local package `../sagittarix_core` (database, theme, effects, window).

### Where the database lives

| Platform | File | Shared between apps? |
|---|---|---|
| Windows | `%APPDATA%\Sagittarix\sagittarix.db` | Yes, every Sagittarix app opens this file |
| macOS | `~/Library/Application Support/Sagittarix/sagittarix.db` | Yes (unsandboxed builds) |
| Linux | `$XDG_DATA_HOME/Sagittarix/sagittarix.db` (default `~/.local/share/...`) | Yes |
| Android / iOS | `<app support dir>/Sagittarix/sagittarix.db` | No: the OS sandboxes each app; shared collections travel through a ContentProvider on Android |
| Web | browser `localStorage`, keys `sagittarix.<component>.<key>` | Only for apps served from the same origin (e.g. `sagittarix.app/puppy`, `sagittarix.app/other`) |

`%APPDATA%` (Roaming) rather than Documents: Documents is often synced by OneDrive, which can corrupt a SQLite file that is open in two apps. The database runs in WAL mode (`sagittarix.db-wal` and `-shm` sit next to it); back up all three files, or close the apps first.

### Schema

SQLite. Shared tables (owned by the ecosystem, prefixed `sagittarix_`):

```sql
CREATE TABLE sagittarix_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
-- schema_version = 3 (version of the shared tables only; 2 added sagittarix_shared_collections, 3 sagittarix_sync_documents)

CREATE TABLE sagittarix_components (
  id TEXT PRIMARY KEY,        -- component id, e.g. 'puppy'
  name TEXT NOT NULL,         -- display name, e.g. 'sagitt.puppy'
  version INTEGER NOT NULL,   -- the component's own data version
  first_seen TEXT NOT NULL,   -- ISO-8601 UTC
  last_opened TEXT NOT NULL
);
```

Every component owns the tables that start with its id. The default is one key/value table of JSON documents:

```sql
CREATE TABLE <id>_kv (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at TEXT NOT NULL);
```

A component may add more tables (`<id>_history`, `<id>_media`…) when it needs queries over its data.

### Rules for every component

1. **Pick a unique id**: lowercase letters, digits and `_`, at most 32 characters. Ids in use: `puppy` (this app), `browser` (SagittBrowser), `kitty` (SagittKitty).
2. **Only write your own tables** (`<id>_*`). Read another component's tables only through a documented contract. The `sagittarix_*` tables are changed only through `sagittarix_core`.
3. **Expect other apps to have the file open.** Use the connection settings in `sagittarix_store_native.dart` (`busy_timeout = 5000`, `journal_mode = WAL`), keep transactions short, and never hold a write transaction open while waiting on the UI.
4. **Version your data.** Store a `version` with your documents and migrate forward when reading. Never delete another component's data.
5. **Import old data once.** `openSagittarixComponent(..., legacy:)` is called only while the component has no data yet. The old store is left untouched, so going back to an older build is safe.

### Using it in a new app

1. Add the shared package to `pubspec.yaml` (`sagittarix_core: {path: ../sagittarix_core}`) and `import 'package:sagittarix_core/sagittarix_core.dart';`. It brings `sqlite3`, `path_provider` and `shared_preferences` with it; `sqlite3` 3.x bundles SQLite through build hooks, so there is nothing to configure.
2. Open your component once at start-up:

```dart
final store = await openSagittarixComponent(
  'myapp',
  name: 'sagitt.myapp',
  version: 1,
  legacy: () async => {},   // documents to import on first run
);
final state = store.getString('state');          // cached, synchronous
await store.setString('state', jsonEncode(data)); // false if the write failed
```

3. Add your id to the list in rule 1 above, in every app's README.

### Sharing collections between apps

An app can share a collection of pictures and videos with the others (first use: a SagittBrowser favorites folder becomes a sagitt.puppy Library source). The owner writes full snapshots; readers only read. It goes through `SharedCollections` in `sagittarix_core`, never through another app's tables:

```sql
CREATE TABLE sagittarix_shared_collections (
  owner TEXT NOT NULL,       -- component id of the sharing app, e.g. 'browser'
  id TEXT NOT NULL,          -- collection id inside the owner
  data TEXT NOT NULL,        -- JSON snapshot, see SharedCollection.toJson
  updated_at TEXT NOT NULL,
  PRIMARY KEY (owner, id)
);
```

- A snapshot holds `version`, `owner`, `ownerName`, `id`, `name`, `description`, `coverUrl` and `items` (`id`, `url`, `previewUrl`, `isVideo`, `width`, `height`). Readers skip versions newer than they understand.
- Other apps refer to a collection as `sagittarix://<owner>/<id>`; sagitt.puppy keeps that string in its list of Library sources.
- The owner publishes again on every change and removes the row when sharing stops or the collection is deleted; at start-up it withdraws rows it no longer shares.
- Android: each app keeps its own database. `sagittarix_core` also exports every snapshot to a file and serves it through a read-only `ContentProvider` (`<application id>.sagittarix.shared`, found with the action `com.sagittarix.action.SHARED_COLLECTIONS`). Both sides check that the other app is signed with the same key, so release builds of all Sagittarix apps must use one keystore (SagittBrowser reads sagitt.puppy's `android/key.properties`). iOS has no equivalent yet.

### One sync for every app

Devices are connected once, by sagitt.puppy's LAN sync. Another app takes part by handing over a `SyncDocument` (named collections of JSON records) through `SyncDocuments`; sagitt.puppy carries it along and `CompanionSync` merges it record by record against the last agreed version, so deletions travel too and the newer document settles conflicts. Syncing sagitt.puppy on a phone therefore also updates SagittBrowser.

- Documents live in `sagittarix_sync_documents (owner, slot, data, modified_at)` (schema v3). On Android they pass between apps through the same signature-checked provider as shared collections, so sagitt.puppy can relay them while the other app is closed.
- SagittBrowser syncs favorites, folders, followed tags, its blacklist, custom sources and API keys. Settings and search history stay on each device. Keys are encrypted on the network, but like the app's own saved data they are stored unencrypted on each device, including in the Sagittarix database and in the copy sagitt.puppy relays.

### sagitt.puppy specifics

- Library sources are local folders or shared collections (`sagittarix://…`, added with *Library → Add from apps*). Items of shared collections are streamed from their URLs; *Rescan* picks up changes.

- Documents in `puppy_kv`: `state` (the whole app state as JSON) and `sync` (LAN sync pairing and merge base).
- On the first start after the upgrade, both were copied from the old SharedPreferences keys (`good_boy_app_state_v1`, `good_boy_sync_v1`); those stay where they were.
- If the database can't be opened, the app falls back to SharedPreferences and keeps working. *Slut Settings → Local data* shows which store is in use.
- Automatic backups, Library thumbnails and profile photos are files in the app folder: `%APPDATA%\Sagittarix\sagitt.puppy\` on Windows (the exe's CompanyName/ProductName decide it), the app support folder elsewhere.

## Current implementation

The Flutter app currently provides:

- Responsive navigation and an English-only interface.
- Dark glass styling with one neon accent (violet, hot pink, cyan, lime or amber) chosen in Slut Settings; the accent drives buttons, glows, rings and progress bars. The Dashboard is a hub: a hero card with the level ring and the active task or a "spin" action, stat tiles, a grid of section cards, daily quests, counters and imported Sissy Academy progress. Image slots show files from `assets/ui/` (see `assets/ui/README.md`) and fall back to striped placeholders. Icons are temporarily omitted.
- A three-column desktop workspace with the navigation panel on the left, the active section in the center, and a separate persistent profile-card panel on the right. Narrow layouts use responsive section navigation.
- A persistent profile card with a local photo, display name, title/role, and short bio, kept separate from the navigation.
- Explicit adult-facing section names and controls for NSFW tasks, progress counters, explicit phrases, and manual chastity-session records.
- Local on-device persistence for app data and settings.
- User-created tasks with intensity, level, XP, selection weight, cooldown, daily limit, enabled state, a time limit, an XP expiry penalty, and an optional alternative reward.
- Add-only task JSON import. Input IDs are ignored; malformed task data is reported.
- Play profiles: **Hard** (default) puts every intensity in the draw from level 1 and makes skipping cost the task's XP penalty; **Extreme** (welcome wizard or settings) adds punishments for expired tasks and missed days and a daily goal of at least 3.
- Weighted task assignment with intensity, cooldown, daily-limit, and global-pause checks. When *Automatically start the next task* is on, an eligible task is assigned when the app starts; an existing active task and its timer are restored instead of reset.
- Task completion, expiry, and skip history. Completion gives either XP or the task's optional user-defined reward. Expiry deducts the configured XP penalty, limited to the available XP. Skipping gives neither XP nor a reward and deducts the configured XP penalty, limited to the available XP.
- After a task ends, optional automatic assignment schedules the next eligible task after a random 5–15 minute interval. It is enabled by default and can be disabled in settings; tasks can also be started manually. If nothing is eligible, the app retries later.
- XP and level progress, configurable daily and weekly completion goals, and daily/weekly streaks.
- Optional streak XP bonus (off by default): 10% per seven days, capped at 50%.
- Manual Leaked and Cock Mind daily counters with configurable service-day rollover.
- Optional manually started time tracker with configurable intervals, XP awards, and a daily cap.
- A 12-week task activity chart and completion totals by task category.
- A 99-item achievement catalog with category and unlock-status filters; unlock status is manually persisted.
- A local Academy catalog with optional manual creation of courses and modules. Importing complete course packages is the planned primary workflow.
- User-authored in-app phrases and a neutral display option.
- A user-editable profile card and locally stored, resized profile photo.
- Manual session start/end records. The user can end a session at any time; the app does not control or verify a physical state.
- Intentionally empty task and phrase libraries; no sample user content is preloaded.

## Current section scope

- Every section page shows a banner with the matching artwork from the active set.
- **Dashboard** — Hub with the hero card (level ring, active task with countdown or an animated task spin), rotating phrase banner, stat tiles, section cards with artwork, daily quests, daily counters and imported Sissy Academy progress.
- **Tasks & Rewards** — Task library with search, category/state filters, bulk enable/disable and paging; create, edit, duplicate, delete; JSON import from a file that can add new tasks and update existing ones by title. Dirty Talk tab: phrases with category, intensity, level, weight and banner/reminder flags; JSON import (compatible with `..Bazy/triggers.json`) and export.
- **Progress & Counters** — XP, levels, goals and streaks, daily counters, 12-week activity, week-over-week and month-over-month trends with effectiveness, history filtered by outcome, optional manual timer.
- **Slut Trophies** — 113 trophies: 14 milestone trophies (tasks, streaks, levels, XP, chastity time, Academy) that can unlock automatically, plus the personal catalog marked by hand.
- **Sissy Academy** — Trainer modes (Keep the Beat, Hold Challenge, Reach the Count, Edging) with targets, personal bests, daily training streak and XP on confirmation; external sites (Sissy Academy, HypnoTube, BambiCloud) embedded via WebView2 on Windows or opened in the browser; Sissy Academy save import/sync; imported goals; own courses and JSON course import.
- **Devices (optional, off by default)** — two backends: **Lovense Remote** (Game Mode → Enable LAN; enter the Local IP, or 127.0.0.1 for Lovense Remote on this PC) and **Intiface Central** (Buttplug v3 WebSocket, many brands). Connect, list toys (battery and functions for Lovense), power cap (default 50%), test and STOP ALL. **Toy control** page (Training section or Settings): Steady, Pulse, Wave, Heartbeat, Escalate and Tease patterns with intensity, speed and a timer. Optional reward buzz for completed tasks. Keep the Beat pulses on every beat; Edging vibrates until an edge is logged and stays off during the cool-down. Pause, finish, leaving a mode, disconnecting or quitting always stops all devices. Panic and the lock stop toys, funscript, video and speech until you are back in the unlocked app. Lovense commands run for 3 seconds and are renewed while in use, so the toy stops by itself if the app or network fails. **Lovense panel** (Settings → Devices): per-toy on/off, name, power limit and functions, battery with a low-battery warning, a 2-second test, automatic connect and reconnect. **My patterns:** draw your own patterns for Toy control. Lovense built-in presets are not used because they would bypass the power limits. **Motors:** separate motors are used automatically when Lovense Remote reports them; for models such as Edge a guided test decides, because the local API does not document per-motor control. Intiface Central addresses each motor directly. **Training + toys:** each training mode has its own toy options and strength (for example pulse on the beat, build up towards the target, a burst every ten reps, or a ramp between edges).
- **Immersive training** — trainer modes can show your Library (shuffled videos and pictures, muted, dimmed) behind the timer.
- **Library** — TikTok-style vertical feed of your own media folders (videos via media_kit/libmpv: MP4, WEBM, MKV, MOV…; pictures: JPG, PNG, GIF, WEBP). Shuffle or in order, filters (all / videos / pictures / favourites), double-click or F to save a favourite, M to mute, wheel or ↑/↓ to scroll. Folder paths and favourites stay on this device. Sources are pluggable, so online libraries can be added later.
- **Chastity Sessions** — Start with a mode, optional plug and size, outfit items and saved outfit presets; live timer; end with optional time away; documented session XP (10/hour up to 240, +25 plug, +5 per outfit item up to 50, +1 per 5 min away up to 60); history and totals. The app never controls a device or verifies physical state.
- **Slut Settings** — Appearance (accent, artwork set, animations), task rules, goals, automatic trophies, Windows desktop (tray, start with Windows), completion sounds, phrase reminders schedule, Sissy Academy save, backup/restore/reset.

## Platform notes

- **Windows**: borderless window with custom controls (F11 full screen), tray icon with quick actions, close-to-tray, optional start at sign-in, phrase reminder notifications, embedded WebView2.
- **Android and others** share the core; reminders, tray and embedded sites are Windows-only for now.

## Not implemented yet

Cloud account sync (the sync layer is ready for it, see `PLAN.md`).

## Roadmap

Work is split into stages, see `PLAN.md` (in Polish) for details:

| Stage | Scope | Status |
|---|---|---|
| H1 | App ID, automatic backups, PIN / biometric lock, panic key, welcome wizard, Windows installer | done |
| H2 | Recurring and scheduled tasks, proof of completion, task chains | done |
| H3 | Keyholder mode for chastity sessions | done |
| H4 | Conditioning: mantra typing, desktop phrase overlay, text-to-speech | done |
| H5 | Daily / weekly challenges, coins and reward shop, activity heatmap, streak freeze | done |
| H6 | Funscript playback synced with Library videos | done |
| H7 | Windows mini panel and Android home-screen widget | done |

### Added in H2–H7

- **Tasks:** schedules (weekdays + time, assigned on time, or as soon as the running task is done, and kept out of the random draw), photo or minimum-time proof, chains, a toy pattern per task.
- **Keyholder lock** (start a chastity session → Keyholder lock): random release time in a range (optionally hidden), daily wheel of fortune, penalties for skipped tasks, one 15-minute hygiene break a day, keyholder PIN for early release, emergency release that always works, keeps the session XP and ends with aftercare.
- **Conditioning:** Mantra typing mode (Training), desktop phrase flashes while in the tray (Windows), text-to-speech for phrases.
- **Gamification:** coins, 3 daily + 2 weekly challenges (Progress), reward shop (Tasks & Rewards → Shop), streak freezes, 6-month activity heatmap.
- **Toys + Library:** a `video.funscript` next to `video.mp4` drives the toy in sync with the feed.
- **Widgets:** Windows mini panel (title-bar button or tray menu) and Android home-screen widgets: the current task, Phrase, Level, Today, Timer, STOP, Denial and Permission (`HomeWidgets.kt` in sagittarix_core, shared with sagitt.kitty).

## Course files

Sissy Academy → *Import courses (JSON)* reads `{"courses": [...]}` (or a bare array). Each course has `title`, `description`, optional `image` (a picture next to the JSON file, an absolute path or a `data:` URI) and `modules` with `title`, `description` and optional `xp` granted when you tick the module done. Example: `..Bazy/courses/course_sissygasm.json` with its cover `sissygasm_cover.webp`.

## Privacy and backups

- **PIN lock** (Slut Settings → Privacy & lock): asked at start and after a chosen time away; Windows Hello or fingerprint optional. Per device, not synced.
- **Panic key** Ctrl+Shift+Space (Windows, global) or *Panic* in the tray menu: stops toys, closes reminders, hides and locks the app.
- **Automatic backups**: one per day, last 7 kept, restorable from Slut Settings → Local data.

## Windows installer

`powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1` builds the release and creates `build/installer/SagittPuppySetup-<version>.exe` (needs Inno Setup 6). It installs per user without admin rights and updates an existing "Good Boy" install in place (same AppId; the old `boy_trainer.exe`, its shortcuts and its sign-in entry are removed). Your data in `%APPDATA%\Sagittarix` (`sagittarix.db` plus the app folder `sagitt.puppy\` with backups, photos and thumbnails) survives updates and uninstalling. On first start the old `%APPDATA%\GoodBoy\Good Boy` folder is copied there and left in place.

## Sync between devices

Enable *Let other devices sync with this computer* on Windows, press *Pair a new device* and enter the code on the phone (*Connect to your computer*). Traffic stays on the local network and is encrypted (AES-GCM). Per-device settings (Library folders, toys, sounds, window and reminder style) are not synced. Windows may ask to allow sagitt.puppy on private networks the first time.

## Reminders

- **Android / iOS:** the next 3 days of reminders (phrases, task ending in 5 minutes, new task, daily check-in) are scheduled with the OS, so they arrive while the app is closed and after a reboot. Opening the app or changing data re-plans them. Some phones need sagitt.puppy set to *Unrestricted* battery use.
- **Windows:** sagitt.puppy keeps running in the tray. When hidden, a reminder turns the window into a small always-on-top card in the bottom-right corner (or a Windows notification, or both — *Slut Settings → Reminders*). With *Start with Windows* + *Start hidden in the tray* it launches with `--background` and never shows the full window until you open it.

## Privacy and product constraints

- Local data is the default. Data is stored in the shared Sagittarix database (see *Sagittarix ecosystem*); export, restore and daily automatic backups are in Slut Settings → Local data.
- User-authored tasks, phrases, curricula, and other content remain the user's data; the app does not ship a locked task or phrase library.
- Optional features remain optional. Platform-specific behavior and limitations must be disclosed.
- Task timers and rewards are informational; the app does not control a device or verify physical state. A reward is recorded, not physically delivered. XP penalties cannot reduce XP below zero.
- Task deadlines and scheduled assignments are stored locally, but operating systems and browsers may suspend or terminate background execution. Events are processed when the app can run or resumes; task expiry itself is still processed when the app runs; reminders about it are delivered as described under *Reminders*. Opening the app restores an active task; without one it selects an eligible task only when *Automatically start the next task* is on.
- Existing tasks and imported tasks without the new fields default to a 30-minute limit, no XP penalty, and no alternative reward. JSON task imports accept `duration_minutes` (positive integer), `penalty_xp` (nonnegative integer), and `reward` (string). The global assignment pause also defers processing expiry until resumed, but it does not stop the elapsed-time clock.
- Task-time statistics are not available. The optional time tracker measures a separate user-started session.
- Do not add the removed xAI integration.

## Build

Install Flutter 3.13.5 or later (Dart SDK constraint: `^3.13.5`), then run:

```powershell
flutter pub get
flutter run -d windows
```

For web, use `flutter run -d chrome`. iOS builds require macOS and Xcode. Android builds require Android SDK command-line tools and accepted Android licenses. Windows and web toolchain availability should be checked with `flutter doctor`.

The initial implementation deliberately keeps automated testing small. Run `flutter analyze` and `flutter test` after changes; add focused tests for critical rules when the relevant feature is implemented.
