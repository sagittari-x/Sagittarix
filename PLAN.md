# Sagittarix: plan for the next steps

As of 2026-11-23. Full analysis: the code, the git history and the code graph from graphify (`graphify-out/`, built from commit `baaa9ba`).
The list of P0–P3 issues is in `docs/ANALYSIS.md`, the plan of sagitt.puppy itself with rounds G and H in `SagittPuppy/PLAN.md`.

> **⏸ On hold since 2026-11-25:** further changes in sagitt.puppy, sagitt.kitty, Sagitt.Dom and SagittBrowser. Their open plans (K1, B, W, the rest of P1-6 and P1-14, the decisions from section 3) are to be implemented in the future. Velvet and the core itself, outside those plans, are not affected.

## 1. Status in numbers

| Package | Version | Code in `lib/` | Tests (files / cases) | Status |
|---|---|---|---|---|
| `sagittarix_core` | 1.0.0 | 11,311 lines, 36 files | 15 / 73 | library |
| sagitt.puppy | 0.3.0+3 | 21,581 lines, 6 files (`main.dart` 18,831) | 4 / 14 | works |
| sagitt.kitty | 0.1.0+1 | 21,195 lines, 5 files (`main.dart` 18,848) | 6 / 24 | works |
| Sagitt.Dom | 0.1.0+1 | 4,749 lines, 16 files | 2 / 8 | D1–D3 ready, not tested on devices |
| SagittBrowser | 1.0.0+1 | 12,976 lines, 35 files | 24 / 125 | works |
| Sagitt.Velvet | 0.1.0+1 | 7,708 lines, 23 files | 7 / 42 | mockup on demo data |

- The test cases were counted by searching for `test(` and `testWidgets(`, so the numbers are approximate. I did not run the tests locally; CI looks after them (`.github/workflows/ci.yml`: analyze and tests of six packages on Windows).
- Code graph: 7,912 nodes, 10,538 edges, 319 communities, **no import cycles**. The largest communities are still the two `main.dart` files, which confirms that the main debt is the Puppy/Kitty monolith.
- Moving code into the core works: puppy's `main.dart` went from 22,182 to 18,831 lines, and kitty's from 21,670 to 18,848. The two files now differ in about 2,100 lines (`diff`), so they are still ~90% the same.

## 2. Most important now

1. **Merge the branch `sagittarix-shared-heatmap` into `main`.** It has over 60 commits that are not in `main`: all of Sagitt.Dom D1–D3, P0-1, P0-5, P0-6, P0-9, CI, Browser 2026-11-20 and Velvet U-8. The new features from section N and the quick fixes from 2026-11-23 are on this branch too.
2. **Test on devices.** Nothing below has been run on hardware:
   - Kotlin: `HubKeepAliveService` (hub in the background), hiding the preview in the recents list, WorkManager in Browser;
   - pairing Dom phone ↔ computer both ways, the Windows firewall at the first hub, a hub on the sub's phone;
   - the Dom's commands, the live toy, proof photos;
   - Browser: migration to the shared database, autoplay, `order:` on Danbooru without an account;
   - video, export to a folder and key sync between two devices (from stage 0).
3. **Quick bugs** (details in `docs/ANALYSIS.md`):
   - ☑ **P1-7** (2026-11-23): `SyncService` checks the result of `apply()`. After a failed save the hub answers 500, and the device reports an error and does not move the base, so the next sync tries again. Test in `sagittarix_core/test/sync_service_test.dart`;
   - ☑ **P1-5** (2026-11-23): the reminder about the end of a lock (Puppy) and a denial (Kitty) reads “Your timer has ended.” in neutral mode. The texts in the app itself are unchanged;
   - ☑ **P1-2** (2026-11-23): with animations turned off the Puppy/Kitty wizard and the Library feed move with `jumpToPage`;
   - ☑ **Puppy/Kitty web** (2026-11-23): the thumbnail hash in `library.dart` no longer has 64-bit literals, and the result on Android and Windows is identical. The web build was not checked, because there may be other blockers;
   - **P1-10** (`SagittVelvet/lib/widgets/profile_card.dart:208`) and **P2-8** (`SagittVelvet/lib/data/demo_seed.dart:686`) are still open.
4. ◐ **P1-6, a neutral marker on the network** (2026-11-24). Hubs announce themselves as `LSYNC-A` (Puppy) and `LSYNC-B` (Kitty), `/hello` gives `lan-sync`. A new hub does not answer `GOODBOY` / `SAGITTKITTY`, but the clients (Dom and phones) still ask for them (`legacyDiscoveryTags`, `SubHubKind.legacyTag`), so they find older hubs. An older client will not find a new hub; the address has to be typed in by hand. Open: answer only in pairing mode. The old markers can be removed once no device runs an old version.

## 3. Decisions for the author

These items change existing behavior or content, so they wait for a decision:

- **P0-4, solo keyholder without limits.** Dom has a limit of 12 h a day (`dom_inbox.dart:85`, `dailyAddCap`), but a solo session still has no daily or total limit on added time, no hard session maximum and no quiet hours for assignments, penalties and expiries. Quiet hours exist only for phrases (`phrase_quiet_*`).
- **U-2, Strict mode** with one switch.
- **P1-3 and P1-4**: a reset does not remove everything and comes back through sync.
- **U-9**: the word “Fag” in 2 puppy tasks.
- **Puppy's identifier on Android:** `applicationId` is `app.goodboy.trainer`, while `namespace` and the Kotlin package are `com.example.boy_trainer`. Changing `applicationId` means a new installation next to the old one and data loss without a migration. The `namespace` alone can be changed without that effect.

## 4. Shared engine (K1) ◐ ⏸ to be implemented in the future

Goal: one engine fix instead of two. The content (tasks, phrases, courses, academies, sessions) stays in the apps.

**Already in `sagittarix_core`:**
- toys: Lovense, Intiface, `ToyHub`, panels, `Funscript`, `ToySafety` (`toys.dart`);
- all of LAN sync: merging, encryption, pairing, `SyncService`, `SyncSettingsPanel` (`lan_sync.dart`);
- UI building blocks (`GlassSurface`, `PillTabs` and others) with aliases in the apps;
- Library (`library.dart`) with `LibrarySettings` and `LibraryHost`;
- reminders (`reminders.dart`);
- the activity heatmap (`ActivityHeatmap`);
- Dom: `SubStatus`, `DomCommand`, `DomInbox`, `DomLink`, `DomAccessPanel` (`dom_link.dart`).

**Remaining:**
- challenges and the shop (step 2d);
- `profile_card_share.dart`, only together with the trophy model, because the trophy catalogs differ;
- then the larger sections: tasks and the draw, chastity/denial sessions, keyholder. Each through its own data interface, like Library.

We are not building a shared PIN lock (decision of 2026-11-20): Android provides the app lock. The existing PIN and biometrics in Puppy/Kitty stay as they are.

## 5. Apps

### sagitt.puppy and sagitt.kitty ⏸ to be implemented in the future
- Done: K2 (images), K3 (site logos), K4 (goals in Kitten Academy), T (tone of the texts), U-1, U-4, U-5, U-6, P0-3, P0-5.
- Folders from Browser work as a Library source in both apps, because Library and `SharedCollections` are in the core. To be checked on a device in Kitty.
- Open: P1-15 (situation filter for the draw), P1-16 (hours without tasks), P2-12 (limits profile), P2-3 (full state save on the UI thread), P2-4 (photo in the cache), P2-15 (overlays during screen sharing), U-3, U-7.
- Later: a cloud account (the way in through `_SyncRemote` is ready).

### Sagitt.Dom ☑ D1–D3, to be tested on devices; ⏸ to be implemented in the future

Dom pairs with the hub of one sub (puppy **or** kitty) on the local network. Android + Windows, no web.

**How it connects**
- Dom is a client of the sub's hub (`SyncService` from the core). The sub clicks “Give my Dom control” and shows a code. The hub saves the device with the `dom` role, separately from ordinary sync devices.
- Dom does not get the whole state and does not use `/push`. It has encrypted channels: `/status`, `/command`, `/catalog` and `/proof`.
- Every command is carried out by the sub's app with its own logic, which records it in the history and shows it to the sub.
- Commands wait in the Dom's outbox when the sub's hub is out of reach.

**What is done**
- D1: view of the sub's state (profile, task, session with the real end, counters, toy, history).
- D2: tasks and the queue, punishments and rewards, suggestions to approve, keyholder (time, timer, release request), hub in the background on Android.
- D2+: locking the sub, standing rules enforced by the sub's app every 30 s, daily goal and profile, notifications both ways.
- D2++: proof photos and “Show me”.
- D3: live toy with the Pulse, Wave, Tease and Escalate patterns, without WebSocket.
- Extras: messages from the Dom, begging for orgasm and touch, the sub's profile card, history filters, a weekly verdict.

**Safety (not negotiable)**
- The sub's safeword, emergency release and panic always win and stop the toy (`ToySafety`).
- Control never exceeds the sub's power limits.
- The Dom can add at most 12 h a day and 7 days with one command.
- The sub can disconnect the Dom at any moment and sees in the history everything the Dom did.

**Next**
- Test on devices (item 2.2).
- WebSocket `/live` only if the 5-second refresh turns out to be too slow.
- Tests: 8 cases is not much for an app that controls another person. Add tests for the outbox and for rejecting commands after panic.

Tone of Sagitt.Dom: dominant, blunt, as in Puppy/Kitty (rule T).

### SagittBrowser ◐ ⏸ to be implemented in the future
- Done 2026-11-19/20: hard block on content with children (P0-1), API key cut out of errors (P1-8), shared database (P2-5), blacklist in the query (P2-6), library export and import (P2-16), saved searches (P3-10), offline collections, sorting, slideshow, saving a post, selecting many posts, history and “Hide seen”, “More like this”, pools (Danbooru), video settings, notifications about new posts (WorkManager), duplicates by MD5.
- Rejected by the author: the system “Share”.
- Open: sync through `SyncService` from the core instead of a separate path.
- Planned 2026-11-23: Browser as the ecosystem's library (section B below): without Gelbooru and Safebooru, a new RedGifs engine, Hypnotube through an in-app browser and import by link, files downloaded on saving and sent to the Library in Puppy and Kitty.

### Sagitt.Velvet ☐
- Done in the mockup: 18+ registration (P1-17), reporting (P1-11), part of the privacy tools (P1-18), blurring explicit photos (P2-17), roles, kinks, limits and match % (U-8).
- **P0-10:** no real users before a backend (`VelvetRepository`), server-side age verification, moderation and GDPR.
- Open: P1-10, P2-7 (label the fake features before demos), P2-8.
- ◐ **Backend, stage 1** (2026-11-25), local only and on test data: `SagittVelvet/server` (Dart, shelf, Postgres), `docker-compose.yml` (web with nginx on :8081, API on :8080, Postgres), `ApiRepository` in the app, enabled with `--dart-define=VELVET_API`. Working: accounts (e-mail and password), age checked on the server, profiles, search and reports with an urgency flag. The server stores only the city, no exact position. Tests: 5 in the server and 4 for the app with the server. The Docker images were not built, because this computer has no Docker, and `PgStore` has not been run on a real database.
  - Next stages: photos (MinIO, private galleries with consent), blocks and favorites on the server, messages (WebSocket), meetups, notifications, account deletion and data export (GDPR), a sign-in attempt limit, a moderation panel. 18+ verification by an external provider and P0-10 still come before real people.

### N. New features (requested 2026-11-23) ☑, to be tested on devices

The order follows the recommendations: first what needs almost no code or protects the sub. `flutter analyze` is clean in all six packages. Tests: core 78, Puppy 34, Kitty 43, Dom 10, all pass (7 new).

1. ☑ **Dom away from home** through Tailscale or WireGuard. The hub listens on all interfaces, the “Give my Dom control” panel also shows the VPN address, and Dom pairs by a typed address (the port is added by itself). No new code, described in `SagittDom/README.md` (“Away from home”). To check: whether the Windows firewall lets the hub through on the Tailscale adapter.
2. ☑ **Safety alert:** a new entry kind `HistoryKind.safety`. Panic, emergency release (Puppy) and the safeword (Kitty) reach the Dom as a notification and a red banner on Overview (“I'm on it”). The safeword and emergency release also cancel all scheduled commands, panic does not.
3. ☑ **Commands for a set time:** `DomCommandType.schedule` and `cancelScheduled`, the model `ScheduledOrder`. The sub's app holds the plan and carries it out (every 30 s, together with the standing rules), also daily at the same time. The 12 h/day limit is counted at the moment of execution. A command more than an hour late (the app was off) is not carried out: it is recorded as skipped. At most 30 plans, up to 30 days ahead. The sub sees the plans on the Dom card.
4. ☑ **Rituals:** `DomCommandType.ritual`, up to 12 steps, each carried out with the sub's app's own logic. The sub gets one message for the whole ritual. Dom keeps the rituals on its side (the “Rituals & plans” section, a step editor), with two ready-made ones: “Bedtime” and “Morning inspection”. A ritual can be started right away or scheduled.
5. ☑ **Check-in:** `setCheckIn` (every 1–12 h or off). It counts only during a session. The sub reports with a button on the Dom card. A late report gives the Dom a safety alert (once) and a reminder for the sub, with no penalty.
6. ☑ **A Library video as an order:** the Dom's catalog contains up to 80 videos from the sub's Library (favorites first, only from folders already scanned). The Dom picks a video in Orders → “Watch this”, and the sub opens it from the Dom card in the Library feed (`openLibraryAt`), with funscript if it is on.
7. ☑ **Video proof:** a Photo/Video switch in “Show me”. The sub records up to 60 s (at most 80 MB). The Dom plays the video in History (`media_kit`, a new dependency of Dom in the same versions as in Puppy). There is no audio recording, because it would need a new plugin.
8. ☑ **Neutral icon and name** on Android in Puppy and Kitty: settings → “Neutral icon and name” switches the launcher entry to “Notes” with a grey notepad icon. Two aliases in the manifest, switched by the core's plugin. The MAIN/LAUNCHER filter on `MainActivity` stays in the file with `tools:node="remove"`, because without it `flutter run` does not find the activity. **To check on a device:** after the first installation of this version the launcher may lose a pinned icon once; the Kotlin and the manifest merge have not been built.

I did not touch existing behavior and texts. The exception is the launcher manifest in Puppy and Kitty (item 8), without which the icon change does not work.

### H. Trance in Puppy and Kitty (2026-11-23) ☑, to be tested on devices

Instead of a separate Sagitt.Trance app, a module in the core (`sagittarix_core/lib/src/trance/`, import `package:sagittarix_core/trance.dart`). Both apps have a “Trance” tile in the Academy, next to Mantra.
- **Session settings:**
  - length 5 / 10 / 20 / 30 min, and the Dom can order up to 60;
  - mantras, one per line, at first three random phrases of the sub. The first one is what the sub types at the end;
  - a video underneath from the sub's Library (the same videos the Dom sees);
  - voice (the existing `_speak` through `flutter_tts`), spiral, toy.
- **Session:**
  - full screen, the mantra changes every 10 s and is read aloud;
  - the spiral turns once per 14 s and never flickers. With animations turned off it stands still;
  - the toy rises and falls every 8 s, from 25% to 100% of the sub's limit (`libraryHost.toyCap()`).
- **Safety:**
  - the Stop button is always visible;
  - panic and the lock (`ToySafety.signal`) interrupt the session and stop the toy, the voice and the video;
  - before the first spiral, a one-time warning about epilepsy and dizziness.
- **End:** the sub types the first mantra from memory, and `mantraAccuracy` measures the similarity ignoring case and punctuation.
  - XP: 1 per minute (max. 30) and +10 for at least 90% accuracy. Only a full session gives XP and is saved as a `trance` training.
- **Dom:** a new command `DomCommandType.trance` (`minutes`, `mantra`).
  - Orders has a “Send them under” card, and rituals have a “Send into trance” step. The command can also be scheduled.
  - The sub sees “Go under” on the Dom card. The length and the Dom's mantra are then locked.
  - The Dom gets “Trance 20 min · mantra 92%” or “Trance stopped after …”. After an interrupted session the command stays open.
- Tests: `sagittarix_core/test/trance_test.dart` and a new case in `dom_inbox_test.dart` and in `SagittDom/test/link_test.dart`.
- **To check on a device:**
  - how smooth the spiral is on a phone;
  - the voice on Windows and Android together with a video underneath;
  - whether the session goes on with the screen off. The screen is not kept on, because there is no plugin for it.
- **Left out:** recording your own voice (needs a recording plugin) and audio-only files. Library scans only videos and images, so only a video can run under a session.

### B. Browser as the ecosystem's library (plan, 2026-11-23) ☐ not started; ⏸ to be implemented in the future

Goal: SagittBrowser is the one media library for the whole ecosystem. From it you send folders to the Library in sagitt.puppy and sagitt.kitty. Sources:
- sites with an API, with full integration: Danbooru, Rule34.xxx, RedGifs;
- sites without an API, with saving of single videos: Hypnotube.

Gelbooru and Safebooru disappear in exchange.

**What already exists:**
- the `SharedCollection` contract in the core (`sagittarix_core/lib/src/shared/shared_collection.dart`): a Browser favorites folder is a Library source, and an item is a `url`, that is, an http(s) link or a local path;
- offline folders that download the originals to disk;
- a `ContentProvider` on Android for apps signed with the same key;
- the hard block on content with children (P0-1).

**The rule: the common denominator is a file on disk.**
- Sites whose file links do not expire (Danbooru, Rule34) can share links as they do today.
- Sites with expiring links (RedGifs, Hypnotube) **download the file on saving**. Puppy and Kitty then get a local path.
- Puppy and Kitty do not need to know where a video comes from.

**Stages**
- **B1. Removing Gelbooru and Safebooru from the built-ins** (`BooruSource.builtIns`). The “Gelbooru 0.2” engine stays for Rule34.xxx and custom sources.
  - Migration: if the user has favorites, followed tags or sign-in data from them, the app converts each of them once into a **custom source** with the same id. Old posts still open, and they stay on the selection list only if they were in use.
  - Without data the site simply disappears. The `BooruSource.removed` guard stays as a safeguard.
- **B2. Post model for sites without numeric ids.** RedGifs has word ids, e.g. `gleamingflamboyantbird`.
  - A new optional field `Post.slug`, and `key` = `redgifs:<slug>`. Old records unchanged.
  - Engine capability flags: ratings, tag categories, MD5, pools, expiring links. Screens hide what a site does not have, and duplicates by MD5 skip such posts.
- **B3. RedGifs engine:**
  - **Token:** an anonymous token from `/v2/auth/temporary` (24 h), kept in memory together with the User-Agent, because the token is bound to it. After a 401 the app fetches a new one. The same request limiter as today (`RequestThrottle`), 429 as today.
  - **Search:** `/v2/gifs/search` by tags, sorted by trending / latest / top.
  - **Following:** tags and also **creators** (search by user). Notifications about new posts through “latest” sorting.
  - **Playback:** before playing from favorites, a fresh link by id (`/v2/gifs/{id}`), because the file links expire.
  - **P0-1 block:** covers RedGifs tags the same way as booru.
  - To check: whether search accepts several tags at once and whether there are tag suggestions.
- **B4. Saving means downloading for sites with expiring links.** A folder shared with Puppy and Kitty gives local paths. The file is not ready until it is downloaded. The item shows the download state and reaches the Library only after the download.
  - **To check before writing code:** whether Puppy and Kitty on Android can read files from Browser's private folder through the `ContentProvider`, or whether this has to be added.
- **B5. Hypnotube survey**, no production code:
  - how a video page provides the file (`og:video`, `<video src>`, JSON-LD `contentUrl`, encrypted flashvars);
  - whether there is Cloudflare or a sign-in requirement;
  - whether the link expires;
  - where to get the title and tags from.

  The result decides whether B6 and B7 will work without workarounds.
- **B6. In-app browser** (a new tab). A list of allowed sites, only Hypnotube at first.
  - On a video page, a “Save to folder” button: the app takes the file address from the player, downloads it and saves the title, the source and the tags read from the page, which can be edited.
  - The P0-1 block checks the title and tags before saving.
  - No following and no results grid of our own.
  - A new dependency: WebView on Android (`webview_flutter`) and WebView2 on Windows. WebView2 is part of Windows 11.
  - The site sign-in stays in the WebView, and the app does not save the password.
- **B7. Import by link.** A pasted video page address goes through the same file detection as B6.
- **B8. Description in the Library.** Optional fields in `SharedMediaItem`: title, source, tags. Older versions skip them, so the format version stays 1. Puppy and Kitty show in the feed where a video comes from. They will also be useful to the Dom in “Watch this”.

**Decisions for the author**
- The terms of RedGifs and Hypnotube may forbid downloading. The use is private, but the decision is yours.
- Whether the list of sites in B6 is closed (only Hypnotube and whatever we add), or any address can be typed in.
- A space limit for downloaded files, and what to do when it runs out.

**Risks**
- RedGifs has revoked the keys of unofficial clients in the past and limits tokens (429). If it blocks the anonymous token, that site will stop loading, but the rest will work. The official way is a client key (`/v2/oauth/client`) after contacting RedGifs.
- Hypnotube may change its site or encrypt the file link. B6 and B7 then have to be fixed, while the downloaded files stay.
- Downloaded videos take up a lot of space, especially on a phone.

Order: B1 and B5 right away (B5 is only a survey), then B2–B4 (RedGifs), then B6–B8.

Sources: the RedGifs API wiki (github.com/Redgifs/api: “Client tokens”, “Requesting media links”), issues in redlib #61 (token and User-Agent), bulk-downloader-for-reddit #939 (429), gallery-dl #3081, Voyager #671 (client key).

### W. Sagitt.Wear: watch (plan and analysis, 2026-11-23) ☐ not started; ⏸ to be implemented in the future

Goal: the most important things from the wrist, without reaching for the phone. The sub sees the lock time, checks in, has panic and the safeword. The Dom gets the safety alert, sees the sub's state and adds or takes away time. Priority: **Huawei watches** (the author uses them), then **Wear OS**.

**Architecture rule.** The watch is only a remote control. The truth is the app on the phone (Puppy, Kitty or Dom). The watch keeps no session and no rules and calculates nothing itself. It shows the last state sent by the phone and sends actions back. This way:
- the logic and limits (12 h a day, the toy power limit, the safeword always wins) stay in one place;
- the two watch systems differ only in transport.

**Platform specification (as of 2026-11-23, to be confirmed on hardware)**

| | Huawei Watch 4/5/Ultimate | Huawei Watch GT/Fit | Wear OS |
|---|---|---|---|
| System | HarmonyOS / HarmonyOS NEXT (“smart wearable”) | LiteOS (“lite wearable”) | Wear OS 3+ (currently 7) |
| Language of the watch app | ArkTS / ArkUI | HML / JS / CSS (Lite Wearable SDK) | Kotlin; Flutter works, but unofficially (flutter/flutter#2057) |
| Tools | DevEco Studio, installation on the watch over Wi-Fi | DevEco Studio, simulator | Android Studio / `flutter run` |
| Link with the phone | Wear Engine P2P through Huawei Health | Wear Engine P2P through Huawei Health | Data Layer API (`MessageClient`) |
| Tile / watch face | ArkUI widget | None, app only | Tiles (Kotlin, or `wear_os_tiles` 0.1.0 from Dart, partly) and Wear Widgets from Wear OS 7 |
| Distribution | Probably only a developer installation. A store listing for an 18+ app is unlikely | same | APK through adb, possibly Play |

What follows from this:
- **Huawei means two separate programs.** According to one report the GT/Fit series does not accept ArkTS apps (not verified). So GT will get a cut-down version in JS: state text, check-in, panic.
- **Wear Engine requires:**
  - a Huawei developer account;
  - a permission request in AppGallery Connect, with a manual review that can take long;
  - the user's consent at runtime;
  - Huawei Health installed on the phone.

  According to the developer forum a private person gets only the basic scopes: device information and P2P messages. That is enough for us, because we only need messages. It is not known whether the review will pass for an adult app. This is the biggest risk of the whole item W.
- **Wear OS:** the app itself can be in Flutter and use the core. The tile and receiving messages in the background need Kotlin. Flutter does not run Dart for a tile, so the phone has to push ready data.

**Protocol (shared, a new module `sagittarix_core/lib/src/watch/`)**

Small JSON messages with a version, encrypted with the pairing key like `DomLink`. The watch message transport is not ours, and Huawei Health sees their content.
- **Phone → watch, `WatchState`:**
  - the app (puppy / kitty / dom);
  - the end of the lock or “hidden”;
  - the current task, without its title in neutral mode;
  - the check-in deadline;
  - the safety alert (for the Dom);
  - the toy power and limit;
  - the time of sending, so that the watch shows “out of date” when the state is old.
- **Watch → phone, `WatchAction`:**
  - `checkIn`;
  - `panic`;
  - `safeword` / `emergencyRelease`;
  - for the Dom: `ackSafety`, `lockTime ±minutes`, `toyLevel`.
- **Handling on the phone:** the actions call existing functions (`DomInbox.checkIn`, `_domSafety`, emergency release, `DomController` commands). No new logic is created.
- **Panic and the safeword need a long press**, so they are not pressed by accident. The watch shows a confirmation only after the phone answers.
- **Two transport adapters in the core's plugin (Kotlin):**
  - `WearOsBridge` (Data Layer);
  - `HuaweiWearBridge` (Wear Engine, a library from Huawei's Maven repository).

  The same method channel to Dart for both.

**Stages**
- **W0. Notifications on any watch**, without a watch app. Huawei Health and Wear OS forward notifications from the phone by themselves.
  - A separate channel with a strong vibration for the safety alert in Dom (`dom_alerts.dart`).
  - A check-in reminder 10 min **before** the deadline, not only after being late.
  - A “Check in” button in the notification. It works on Wear OS. On Huawei usually only the text is visible, without buttons.
  - Neutral mode also covers the text on the watch, which already follows from the notifications today.
- **W1. Protocol in the core** (`WatchState` / `WatchAction`) with tests, and the Wear OS adapter. The phone sends the state on every change and every minute during a session.
- **W2. Wear OS app for the sub** (Flutter + core) with a tile in Kotlin: time, check-in, panic. Then a variant for the Dom: the sub's state, the alert, ±1 h, toy power.
- **W3. Huawei survey**, before any production code:
  - find out the author's watch model;
  - create a developer account;
  - submit the Wear Engine request;
  - make a P2P “hello”: the phone sends text, the watch sends back a button press.

  If the request does not pass, Huawei stays with W0.
- **W4. Huawei app:**
  - Watch 4/5/Ultimate: ArkTS, the full scope from W2;
  - GT/Fit: JS, only the state, check-in and panic.

  The neutral name “Notes” on the watch from the start.

**Risks and open matters**
- The Wear Engine review for an 18+ app and the requirement of Huawei Health on the phone.
- The sub's app in the background. If the system kills Puppy/Kitty, an action from the watch may not arrive.
  - Wear OS: `WearableListenerService` wakes the app.
  - Huawei: to be checked, probably a foreground service like `HubKeepAliveService` is needed.

  Panic and the safeword then have to work without Flutter too, natively in Kotlin, or the watch has to show clearly “did not arrive”.
- Flutter on Wear OS is not officially supported. Wear Widgets (Wear OS 7) have no support in Flutter yet.
- App signature. Wear Engine P2P links apps by the package name and the certificate fingerprint. Puppy has the `applicationId` `app.goodboy.trainer` (see the decisions in section 3), so changing the identifier after W4 will break the link with the watch.
- Battery: the state is sent only on a change plus once a minute during a session, without a permanent connection.

**Decisions for the author before W1:**
- the watch model;
- whether the watch always shows only neutral text;
- whether the Dom should control the toy from the watch;
- whether you create a Huawei developer account, which is under your personal details.

Sources: Wear Engine documentation (developer.huawei.com, “Getting Started - Wear Engine”), the Huawei developer forum (permission scopes, watch types), the Home-Assistant-HarmonyOS-Next project (Wear Engine P2P on Watch 4/5, GT without ArkTS), the `wear_os_tiles` package, the Android Developers blog on Wear OS 7 (May 2026).

## 6. Foundation and cleanup
- ◐ **P1-14, tests of risky paths** (2026-11-24): added tests of the Dom's outbox, keyholder penalties (Puppy and Kitty) and the hub's neutral marker. Panic/safeword, the toy after panic and the sync merge already had tests. Remaining: reset (waits for the P1-3/P1-4 decision), the wizard without animations, PIN.
- **P2-11, error log:** 106 `catch (_)` blocks in the Dart code hide failures.
- **P2-9:** encrypted export and backup with a password.
- **P3-12, junk in the repo:** `SagittPuppy/..Podstawy` (53 tracked files of an old template) and `SagittPuppy/..Bazy` (7 files, copies of the packs).
- **P3-3 to P3-8:** outdated documentation in `SagittPuppy/README.md` and `SagittKitty/README.md`.
- **`docs/ANALYSIS.md`:** tick off the finished items (e.g. P3-5 is done according to the plan but still open in the analysis).
- **Code graph:** after larger changes `graphify update .` (no cost, AST only). `graphify-out/` is local and does not go into the repo.

## 7. Proposed order

Items about sagitt.puppy, sagitt.kitty, Sagitt.Dom and SagittBrowser are on hold (⏸, 2026-11-25).
1. Merge the branch into `main` (2.1).
2. Test on devices (2.2) and the fixes that come from it.
3. ☑ Quick bugs P1-7, web literals, P1-2, P1-5 (2026-11-23). ◐ P1-6 (2026-11-24).
4. The author's decisions (3): P0-4 and U-2 together, because the Dom should later tighten Strict mode, not bypass the limits.
5. ◐ Tests of risky paths (P1-14): the rest after the decision about the reset.
6. K1: challenges and the shop, then tasks and sessions.
7. Browser on `SyncService` from the core.
8. Velvet: the backend and the P0-10 conditions, only then real people.
9. Browser as a library (B): B1 and B5 right away, B2–B4 (RedGifs), then B6–B8 (Hypnotube).
10. Sagitt.Wear (W): W0 can be done right away, W1–W2 after the test on devices, W3 (Huawei survey) in parallel, because it waits for Huawei's review.
