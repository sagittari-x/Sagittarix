<div align="center">

<img src="SagittDom/assets/art/hero.webp" alt="Sagittarix" width="100%">

# Sagittarix

**A private ecosystem of apps for adults (18+), built with Flutter.**
Five apps in one neon style, one shared `sagittarix_core` package
and one local database. Everything stays on your devices.

`Flutter` · `Dart` · `SQLite` · `Windows` · `Android` · `web`

</div>

> [!WARNING]
> The content of these apps is for adults only: blunt, vulgar and sexual.
> The installers are not published. The recipient's age is checked in person before
> an installer is handed over.

---

## Contents

- [Apps at a glance](#apps-at-a-glance)
- [Architecture](#architecture)
- [sagitt.puppy](#sagittpuppy)
- [sagitt.kitty](#sagittkitty)
- [Sagitt.Dom](#sagittdom)
- [SagittBrowser](#sagittbrowser)
- [Sagitt.Velvet](#sagittvelvet)
- [sagittarix_core](#sagittarix_core)
- [Building](#building)
- [Project documents](#project-documents)

---

## Apps at a glance

| | App | Folder | What it is | Platforms | Status |
|---|---|---|---|---|---|
| 🐶 | **sagitt.puppy** | [`SagittPuppy/`](SagittPuppy) | Trainer for tasks, progress and training, with XP, trophies and toy control | Windows, Android, web | works |
| 🐱 | **sagitt.kitty** | [`SagittKitty/`](SagittKitty) | The same engine in a version for women, with its own content | Windows, Android, web | works |
| ⛓️ | **Sagitt.Dom** | [`SagittDom/`](SagittDom) | The Dom's app: view and control the sub's hub over the local network | Android, Windows | works (to be tested on devices) |
| 🪟 | **SagittWidgets** | [`SagittWidgets/`](SagittWidgets) | Sagittarix widgets on the desktop, as modules added in the settings panel: Edge, Permission, Denial, Inspection, Mantra, Spiral, phrase, progress, tasks, Dom link, slideshow, Stop, timer; they snap to the icon grid | Windows | works (to be tested by hand) |
| 🔎 | **SagittBrowser** | [`SagittBrowser/`](SagittBrowser) | Browser for booru sites with folders, followed tags and sync | Windows, Android, web | works |
| 💜 | **Sagitt.Velvet** | [`SagittVelvet/`](SagittVelvet) | Portal for casual, discreet encounters | web, Android | mockup on demo data |
| 🧩 | **sagittarix_core** | [`sagittarix_core/`](sagittarix_core) | Shared package: database, theme, sync, toys | — | library |

---

## Architecture

<p align="center"><img src="docs/img/ecosystem.svg" alt="Architecture of the Sagittarix ecosystem" width="100%"></p>

Every app depends on the local `sagittarix_core` package (by the path `../sagittarix_core`),
so a change in the core reaches all apps with their next build.

- **One database.** On Windows all apps open `%APPDATA%\Sagittarix\sagittarix.db`
  (SQLite in WAL mode). Each one writes only to its own tables (`puppy_*`, `kitty_*`, `browser_*`),
  and only the core changes the `sagittarix_*` tables.
- **One look.** Dark glass, one neon accent to choose, a frameless window on desktop.
- **Local and private.** No cloud. Sync between devices goes only over
  the local network and is encrypted (AES-GCM).

<p align="center"><img src="docs/img/sharing.svg" alt="Data exchange between the apps" width="100%"></p>

The apps can share data only through the documented contracts of the core:
a favorites folder from SagittBrowser becomes a Library source in sagitt.puppy and sagitt.kitty, Dom
talks to the sub's hub only through the channels of the `dom` role, and Velvet
can share a profile card (with consent). On Android, where apps cannot see
each other's files, the exchange goes through a `ContentProvider` that answers only apps
signed with the same key.

---

## sagitt.puppy

*Formerly “Good Boy”.* A private companion for tasks, progress and training, for adults. It draws
tasks from your library, counts down the time, rewards you with XP and coins, punishes skipping,
runs chastity sessions with a keyholder and controls toys.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/puppy-dashboard.jpg" alt="sagitt.puppy – Dashboard"><br><sub><b>Dashboard</b> – active task with a countdown, phrases, stats and section cards</sub></td>
<td width="50%"><img src="docs/screenshots/puppy-tasks.jpg" alt="sagitt.puppy – Tasks & Rewards"><br><sub><b>Tasks & Rewards</b> – library of 222 starter tasks with filters and JSON import</sub></td>
</tr>
<tr>
<td><img src="docs/screenshots/puppy-academy.jpg" alt="sagitt.puppy – Sissy Academy"><br><sub><b>Sissy Academy</b> – training modes, courses and progress import</sub></td>
<td><img src="docs/screenshots/puppy-chastity.jpg" alt="sagitt.puppy – Chastity Sessions"><br><sub><b>Chastity Sessions</b> – session log with XP and keyholder mode</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/screenshots/puppy-wizard.jpg" alt="sagitt.puppy – setup wizard" width="60%"><br><sub><b>Welcome wizard</b> – Hard/Extreme profile and starter packs</sub></td>
</tr>
</table>

**Sections**

- **Dashboard** – level, active task with a countdown or the draw, phrase banner, stat
  tiles, daily challenges and counters.
- **Tasks & Rewards** – task library (intensity, level, XP, weight, cooldown, daily
  limit, time, penalty), schedules, proof of completion, task chains, Dirty Talk, rewards,
  punishments and a coin shop.
- **Progress & Counters** – XP, levels, goals, streaks, 12-week charts and an activity map.
- **Slut Trophies** – 113 trophies: milestones unlocked automatically and a personal catalog.
- **Sissy Academy** – Keep the Beat, Hold Challenge, Reach the Count, Edging, Mantra, Trance; courses
  from JSON and Sissy Academy save import.
- **Library** – a vertical, TikTok-style feed of your videos and photos, with funscript. The sources are folders,
  WebDAV servers (NAS, computer; “Add server”) and folders from other apps. The server password stays
  on the device: it goes into neither the backup nor sync.
- **Chastity Sessions** – sessions with a mode, plug and outfit; a keyholder with a hidden time,
  a wheel of fortune and penalties.
- **Devices** – Lovense Remote and Intiface Central: power limits, custom patterns, separate motors,
  STOP ALL.

**Safety:** PIN or biometrics, an optional neutral “Notes” icon on Android, a panic key `Ctrl+Shift+Space` (stops the toys,
the video and the voice), Lovense commands that expire by themselves after 3 s, an emergency release with no XP loss and with
an aftercare screen, daily backups. On Android the data does not go into Google's backup, and the app
preview in the recents list is hidden.

Details: [`SagittPuppy/README.md`](SagittPuppy/README.md)

---

## sagitt.kitty

The same engine as sagitt.puppy, with content rebuilt for adult women: humiliation,
public dares, punishments, anal, oral, denial, bondage and kitten play, from mild to extreme.
The data is completely separate from puppy.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/kitty-dashboard.jpg" alt="sagitt.kitty – Dashboard"><br><sub><b>Dashboard</b> – active task, phrases and section cards</sub></td>
<td width="50%"><img src="docs/screenshots/kitty-academy.jpg" alt="sagitt.kitty – Kitten Academy"><br><sub><b>Kitten Academy</b> – training (with Pelvic Flow), your own goals and courses</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/screenshots/kitty-trophies.jpg" alt="sagitt.kitty – Slut Trophies" width="60%"><br><sub><b>Slut Trophies</b> – 115 trophies, AUTO milestones</sub></td>
</tr>
</table>

**How it differs from puppy**

- **Denial Sessions** instead of chastity: time, an optional gadget, an outfit and keyholder rules
  (hidden release time, wheel of the day, PIN, one breather a day).
- **Kitten Academy** with the Pelvic Flow and Trance modes, your own goals with a deadline and a penalty, and links
  to OMGYES, Dipsea and Quinn.
- The **Slipped** and **Needy** counters.
- Starter packs: 326 tasks, 106 phrases, 30 rewards, 28 punishments and 11 courses.
- The safeword ends a keyholder session at any moment; every session ends with a reminder
  about aftercare.

Details: [`SagittKitty/README.md`](SagittKitty/README.md)

---

## Sagitt.Dom

The app for the dominant partner. It pairs with the hub of **one** sub (sagitt.puppy or sagitt.kitty)
over the local network, shows what the sub is doing and lets you take control.

<p align="center"><img src="docs/img/dom-link.svg" alt="Connection between Sagitt.Dom and the sub's hub" width="100%"></p>

<table>
<tr>
<td width="33%"><img src="SagittDom/assets/art/card_session.webp" alt="Lock & keys"><br><sub><b>Lock & keys</b></sub></td>
<td width="33%"><img src="SagittDom/assets/art/card_orders.webp" alt="Orders"><br><sub><b>Orders</b></sub></td>
<td width="33%"><img src="SagittDom/assets/art/card_toy.webp" alt="Toy"><br><sub><b>Toy</b></sub></td>
</tr>
</table>

**Sections**

- **Overview**:
  - level, XP, streak and the day's progress;
  - the sub's profile card;
  - the current order and the session with its real end (even when it is hidden from the sub);
  - the sub's begging, with Allow / Deny buttons;
  - “Say it to them”: a short line from the Dom on the sub's screen.
- **Lock & keys**:
  - remote keyholder: add or take away time with a reason, hide the timer, approve or refuse a request for early release;
  - “Lock them up”: lock the sub with your own settings.
- **Orders**:
  - tasks from the sub's library, right away or into the queue;
  - “Show me”: demand a photo or a video (up to a minute);
  - “Watch this”: a video from the sub's Library to watch;
  - “Send them under”: a Trance session for the sub with a mantra they have to type afterwards; the Dom sees the accuracy.
- **Discipline**:
  - punishments and rewards from the sub's lists;
  - standing rules that the sub's app enforces by itself, also when the Dom is not watching;
  - the daily goal and the Hard/Extreme profile.
- **Toy**: live control of the sub's toy, by hand or with a pattern, never above the sub's limit.
- **Suggestions**: new tasks, punishments and rewards that the sub has to approve.
- **Rituals & plans**:
  - commands for a set time, once or daily; the sub's app carries them out, also when Dom is switched off;
  - rituals: several commands under one name;
  - a check-in during a session.
- **History** and **Connection**:
  - the full history of both sides with filters and proof photos;
  - pairing and the queue of unsent commands.

**Status:**
- Stages D1–D3 are done (details in [`PLAN.md`](PLAN.md)).
- The sub turns the Dom on in the Puppy/Kitty settings (“Give my Dom control”) and sees a Dom card on the dashboard: suggestions, begging, rules and the log.
- Commands reach the sub outside the app too. On Android the hub runs in the background while the Dom has access.
- The sub's safeword, emergency release and panic always win, and the Dom can add at most 12 h a day. The Dom gets an instant alert about them, and the safeword also cancels the Dom's plans.
- Away from home, Dom connects through Tailscale or WireGuard (described in [`SagittDom/README.md`](SagittDom/README.md)).
- Without a paired sub, Dom runs on demo data.

Details: [`SagittDom/README.md`](SagittDom/README.md)

---

## SagittBrowser

A browser for booru sites (Rule34.xxx, Danbooru, Gelbooru, Safebooru and custom sources)
with favorites, folders and followed tags.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/browser-browse.jpg" alt="SagittBrowser – Browse"><br><sub><b>Browse</b> – search by tags and ratings (here without an API key)</sub></td>
<td width="50%"><img src="docs/screenshots/browser-following.jpg" alt="SagittBrowser – Following"><br><sub><b>Following</b> – followed tags and folders with a counter of new posts</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/screenshots/browser-settings.jpg" alt="SagittBrowser – Settings" width="60%"><br><sub><b>Settings</b> – appearance, posts per page and sources</sub></td>
</tr>
</table>

- **Browse**:
  - tag search, rating filters, sorting and paging;
  - saved searches, pools (Danbooru engine), “More like this”;
  - viewing history and “Hide seen”, selecting many posts;
  - photo and video viewer with a slideshow and video settings.
- **Following** – followed tags and feed folders that combine several tags, with notifications
  about new posts (on Android through WorkManager, without a permanent notification).
- **Favorites**:
  - favorites in folders, detection of the same file saved twice (MD5);
  - a folder can be marked “Keep offline” or shared as a Library source in sagitt.puppy and sagitt.kitty.
- **Settings** – accent, thumbnail size, sources with API keys, a blacklist (on Gelbooru
  sites it goes into the query), library export and import.
- **Data** – the library lives in the shared Sagittarix database (component `browser`); API keys
  in the system's secure storage. Favorites, folders, tags, the blacklist, sources and keys travel
  along with sagitt.puppy's sync.
- **Hard limit** – content that sexualizes children (loli, shota and related) is always
  filtered out: in results, favorites, followed tags, folders for the Library and in sync.
  This filter cannot be turned off.

---

## Sagitt.Velvet

A portal for adults looking for casual, discreet encounters. For now it is
a polished mockup: fictional people, faceless neon art instead of photos, and timers
that play the other side of the conversation. Nothing is sent anywhere.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/velvet-welcome.jpg" alt="Sagitt.Velvet – welcome screen"><br><sub><b>Welcome</b></sub></td>
<td width="50%"><img src="docs/screenshots/velvet-discover.jpg" alt="Sagitt.Velvet – Discover"><br><sub><b>Discover</b> – cards of people looking for the same thing tonight</sub></td>
</tr>
<tr>
<td><img src="docs/screenshots/velvet-profile.jpg" alt="Sagitt.Velvet – profile"><br><sub><b>Profile</b> – about me, what I am looking for, availability, preferences</sub></td>
<td><img src="docs/screenshots/velvet-messages.jpg" alt="Sagitt.Velvet – messages"><br><sub><b>Messages</b> – conversations with read receipts</sub></td>
</tr>
</table>

- Sections: Discover, Nearby, Online, Meetups, Messages, Favorites, My profile, Settings.
- The UI talks only to the `VelvetRepository` interface; a backend is added by implementing that class.
- The portal's data does not go into the shared Sagittarix database (except the profile card shared with consent).

> [!IMPORTANT]
> Before letting real people in, it needs: accounts and server-side access rules,
> age verification, reporting and moderation, GDPR handling and approximate location.
> Details in [`SagittVelvet/README.md`](SagittVelvet/README.md).

---

## sagittarix_core

The shared code of the whole ecosystem. The rule: if a second app would want it too, it goes here.

| Module | Contents |
|---|---|
| `store/` | Shared SQLite database, component registration, `localStorage` on the web, Android bridge |
| `ui/` | `SagittarixColors`, theme, glass and neon effects, frameless window, profile card, UI building blocks, activity heatmap |
| `shared/` | `SharedCollections`, `SharedProfiles`, `SyncDocuments` |
| `sync/` | LAN sync: three-way merge, pairing with a code, encryption, `SyncService`, settings panel |
| `toys/` | Lovense, Intiface (Buttplug v3), funscript, `ToySafety` and toy panels |
| `library/`, `reminders/` | Shared media feed and reminders |
| `dom/` | Link with Sagitt.Dom: `SubStatus`, `DomCommand`, `DomInbox`, `DomLink`, the sub's panels |
| `android/` | Plugin: `HubKeepAliveService` (hub in the background), `SharedCollectionsProvider`, hiding the preview |

Details: [`sagittarix_core/README.md`](sagittarix_core/README.md)

---

## Building

Requires Flutter with Dart SDK `^3.13.5`. Each app is built from its own folder:

```bash
cd SagittPuppy
flutter pub get
flutter run -d windows
```

```bash
flutter analyze
flutter test
```

CI on GitHub does the same for all six packages (`.github/workflows/ci.yml`, Windows).

Windows installer (all apps except Velvet; requires Inno Setup 6):

```bash
powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1
```

All apps except Velvet can be built and placed in `Releases` by running one file,
`Build-Releases.bat` in the root folder. The script takes the versions from `pubspec.yaml`,
creates the Windows installers and APKs (for SagittWidgets only the installer), then moves them to `Releases`. The names have the form
`<app folder>Setup-<version>.exe` and `<app folder>-<version>.apk`, e.g. `SagittDomSetup-0.1.0.exe`.
It requires Flutter, Inno Setup 6 and the Android SDK with accepted licenses.

The finished files are in the releases (GitHub Releases) of this private repository, separately for each app.
GitHub Actions makes a new release (`.github/workflows/release.yml`): pushing a tag with the version from `pubspec.yaml`,
e.g. `puppy-v0.3.0`, builds the app and uploads the files to a draft release. After checking it, the draft has to be published by hand.

Android release builds of all apps must be signed with one key,
otherwise the apps will not exchange collections.

> [!NOTE]
> The web versions of sagitt.puppy and sagitt.kitty currently do not compile because of 64-bit literals
> in `sagittarix_core/lib/src/library/library.dart` (lines 947 and 950). The screenshots above come from a copy with a temporary
> patch. Sagitt.Dom does not have the web platform configured yet.

---

## Project documents

| File | Contents |
|---|---|
| [`PLAN.md`](PLAN.md) | Status in numbers, the most important steps, decisions for the author, a plan for each app |
| [`docs/ANALYSIS.md`](docs/ANALYSIS.md) | Analysis of the project's state with a list of P0–P3 issues |
| [`SagittPuppy/PLAN.md`](SagittPuppy/PLAN.md) | sagitt.puppy's plan with the history of rounds G and H |
| [`SagittKitty/RESEARCH.md`](SagittKitty/RESEARCH.md) | The reasons behind the content choices in sagitt.kitty |

**As of 2026-11-23:** about 80k lines of Dart in six packages, about 290 tests, no import
cycles. The work from 19–20 November (Sagitt.Dom, privacy, CI, the new Browser) is on the branch
`sagittarix-shared-heatmap` and waits to be merged into `main`. Details in [`PLAN.md`](PLAN.md).

The code graph for analysis (graphify) is built locally into `graphify-out/` with
`graphify update .` and does not go into the repository.

<sub>Screenshots: web versions on fresh data, November 2026. SagittBrowser is shown without
a connection to booru sites.</sub>
