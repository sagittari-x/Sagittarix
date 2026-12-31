# Good Boy — plan for finishing the app

> **⏸ On hold since 2026-11-25:** the open items of this plan are to be implemented in the future (see `PLAN.md` in the root folder).

Sources: `..Bazy/` (tasks, phrases, trophies), `..Podstawy/functionalities.json` (product brief).
The order is the order of implementation. Status: ☐ to do · ◐ in progress · ☑ done.

## Done earlier ☑
- F1 Backup, restore, database reset.
- F2 Consistent selectors (pills, glass dropdown lists).
- F3 Frameless Windows window, custom buttons, F11.
- F4 External sites in the Academy (WebView2) + Sync of the Sissy Academy save.
- F5 Task library: search, filters, bulk actions, update on import.

## G1. Icons and cleanup ☑
- Icons in the navigation, on the stat tiles and in the hub.
- Removed outdated “planned/not implemented” labels.

## G2. Automatic trophies ☑
- 5 tracked trophies from `..Bazy/achivements.json` + milestones (tasks, streak, level, XP, chastity, Academy).
- Automatic unlocking (a switch in the settings, on by default) with an “unlocked” effect.

## G3. Phrases v2 + schedule ☑
- Phrase model: category, intensity, weight, hour window, shown in the banner / in a notification.
- Import of `..Bazy/triggers.json` (field mapping).
- Phrase rotation on the home screen (weighted draw, intensity and level limit).
- Schedule: active hours, quiet hours, hourly limit, minimum gap; Windows notifications.

## G4. Windows: tray and startup ☑
- Tray icon: closing hides to the tray; menu (show, next phrase, +Leaked, +Cock Mind, quit).
- Start at sign-in (a switch).

## G5. Task flow ☑
- Animated roulette for the draw, level-up effect.
- Completion sounds: import your own files, preview, on/off.

## G6. Progress ☑
- Week-over-week and month-over-month comparisons, success rate (completed vs skipped/expired).
- History with a result filter (completed / skipped / expired).

## G7. Locked Up v2 ☑
- Session mode, plug (state, size), outfit items and saved sets, time away from home.
- Documented XP rules for a session, session history.

## G8. Training ☑
- Training modes: Keep the Beat (metronome), Hold Challenge, Reach the Count, Edging timer.
- Daily training with a streak, personal records, XP after confirmation.
- View of the goals imported from Sissy Academy.

## G9. Library + images on panels ☑
- Library section: media folders, a vertical TikTok-style feed (video through media_kit, photos), favorites, filters, random/in order.
- Sources as an interface (`_MediaSource`) — room for external libraries.
- Banners with the set's image on every section; Library and Training cards in the hub.

## G10. Images ☑
- `card_library`, `card_training`, `card_settings` in both sets (Places / Objects).
- Trophy category images (`assets/ui/trophies/`), greyed out for locked ones.

## G11. Immersive mode ☑
- Training with a background from the Library (videos and photos in turn), dimming, exit at any moment.

## G12. Devices (Intiface Central) ☑
- Optional, off by default: connection to Intiface Central (Buttplug v3 protocol over WebSocket).
- Device list, test, power limit, global STOP; Keep the Beat = a pulse on every beat, Edging = steady vibration outside the break.
- Disconnecting, pausing, finishing or leaving always stops the devices.

## G13. Background reminders ☑
- A shared scheduler: phrases (by the schedule), task ending in 5 min, new task, daily check-in.
- Android / iOS: a 3-day plan handed to the system (`flutter_local_notifications`, inexact alarms, they survive a phone restart), refreshed on opening and on every change.
- Windows: running in the tray, hidden start at sign-in (`--background`), a popup in the corner of the screen (the window turns into a small always-on-top card), a Windows notification or both; in the open app the card slides in at the corner.

## G14. Device sync (LAN) ☑
- A Windows computer as the hub (HTTP on the local network, port 47123, UDP discovery 47124); the phone and other computers as clients.
- Pairing with a one-time code (5 min), then a permanent 256-bit key; all traffic encrypted with AES-GCM.
- Merging on the client side (3-way merge against the last common state): records by ID, deletions propagate, XP and daily counters add up the gains from both sides, for the rest “the newer change wins”.
- Per-device settings (Library, toys, sounds, window, reminder style) are not synced.
- Auto-sync: at startup, after changes, every 5 min and on returning to the app.

## G15. Lovense Remote + control panel ☑
- A second toy backend: Lovense Remote (Game Mode, local `/command` API, HTTPS `*.lovense.club:30010` with a fallback to HTTP `:20010`), next to Intiface Central — a shared `_ToyHub` interface.
- Toy list with battery and functions; every function (Vibrate, Rotate, Pump, Thrusting, Suction…) scaled to its own range.
- “Toy control” panel: Steady / Pulse / Wave / Heartbeat / Escalate / Tease patterns, intensity (within the power limit), tempo, timer, STOP; leaving always stops.
- An optional “reward buzz” after a completed task.

## Round H — growth (order of implementation)

### H1. Before everyday use ☑
- App identifier `app.goodboy.trainer` (Android, iOS); “GoodBoy” instead of “com.example” in the exe + automatic copying of the Windows data to the new folder (`%APPDATA%\GoodBoy\Good Boy`, the old file stays).
- Daily automatic backup (7 days), a list of copies and one-click restore; the current state is saved before a restore.
- PIN lock (4–8 digits, salted hash), locking again after a period of absence, Windows Hello / fingerprint, protection against guessing.
- Panic key Ctrl+Shift+Space (global in Windows) and an item in the tray menu: stop the toys, close reminders, hide and lock.
- Android notifications as “private” (no content on the lock screen); reminders without content when the app is locked.
- First-run wizard: name, color, starter pack (222 tasks, 101 phrases in `assets/packs/`), reminders, PIN.
- Windows installer (Inno Setup, installation without administrator rights): `tool/build_installer.ps1` → `build/installer/GoodBoySetup-*.exe`.
- Fixed Windows builds when switching debug ↔ release (`windows/flutter/remove_unpack_stamps.cmake`).

### H2. Tasks v2 ☑
- Scheduled tasks (weekdays + hour): assigned on time (up to 6 h late), outside the draw; reminders on the phone.
- Proof of completion: a photo (camera on the phone, a file on the PC, preview in the history) or a minimum time before it counts.
- Chains: after completion the chosen task is assigned right away.
- A toy pattern attached to a task (a button on the task card).

### H3. Keyholder (Chastity v3) ☑
- A random release time from a range, optionally hidden; a wheel of fortune once a day (±time, a task); a penalty for a skipped/expired task.
- Hygiene break (15 min, once a day; being late = a penalty); a keyholder PIN for early release; emergency release always available (no XP, in the log).
- +50 XP bonus for making it to the end; a reminder of the release time.

### H4. Conditioning ☑
- Mantra: typing out a phrase N times (XP for lines and accuracy, counts toward the training streak).
- Phrase flashes on the Windows desktop (when the app is in the tray): a click-through strip at the top of the screen for 3 s, by the phrase schedule.
- A voice (system TTS) for reminders, flashes and Mantra.

### H5. Gamification v2 ☑
- Coins (5 + intensity per task, rewards from challenges), 3 daily and 2 weekly challenges, a shop with your own rewards and a purchase history.
- Streak freeze (60 coins), used automatically for yesterday; a 6-month activity heatmap.

### H6. Media + toys ☑
- `film.funscript` next to `film.mp4` drives the toy in the rhythm of the video in the Library feed (speed of movement → power, within the limit).

### H7. Widgets ☑
- Windows mini-panel (a button in the title bar or in the tray menu): current task, countdown, counters; always on top, draggable.
- Android widget: task, level, the day's progress, streak, coins (private text with a PIN or neutral mode).

### Later
- Cloud account (the way in is ready — see below), a remote keyholder, background sync on Android.

## Way in: cloud account ☐ (for the future)
- The remote source is the `_SyncRemote` interface (`pull()` → state + version, `push(state, ifVersion)` → a new version or a conflict). The server merges nothing — it only stores the state with a version number.
- The cloud = a new class `_CloudRemote` + the kind `'cloud'` in `_SyncRemoteInfo.remote()` + sign-in. The merge, the bases and the UI of the connection list stay unchanged.
