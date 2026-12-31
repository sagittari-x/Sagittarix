# Analysis of the project's state

Analysis from 2026-11-18, updated along with the fixes. This is a working list:
after a fix we tick off the item and add a short note. Line numbers refer to
SagittPuppy, and unless stated otherwise the same code is also in SagittKitty
(under a different line number).

Priorities: **P0** first, because it risks harm or a leak. **P1** breaks a main
feature. **P2** important debt. **P3** cleanup and polish.

## 1. Verdict

- The code is in better shape than its size suggests: `flutter analyze` is
  clean in 5 packages and all 155 tests pass.
- The green tests still do not cover some of the risky places: the PIN lock, the
  penalties in a keyholder session, sync in sagitt.puppy and the wizard.
  That is exactly where the most serious bugs are.
- The biggest content problem is not a lack of sharpness but **no hard limit
  around childish themes**: SagittBrowser has no block at all, and such tasks
  were left in the puppy pack.
- Character of the apps: Puppy and Kitty now start in the Hard profile, with an Extreme option.
  All intensities are available from the start, and skipping a task costs XP.
- The biggest technical problem: two almost identical files of ~20k lines each.
  Every engine fix has to be made twice.
- SagittVelvet is a polished mockup, but without a backend, registration, reporting
  people and age verification. It must not accept real users.

## 2. What I checked and with what result

| Check | sagittarix_core | Puppy | Kitty | Browser | Velvet |
|---|---|---|---|---|---|
| `flutter analyze` | clean | clean | clean | clean | clean |
| `flutter test` | 23 ok | 30 ok | 33 ok | 37 ok | 32 ok |
| Web build (debug) | n/a | **error** | **error** | ok | ok |
| Running in a browser | n/a | after a patch in a copy | after a patch in a copy | start screen | full walkthrough |
| Android build (debug APK) | n/a | ok | ok | ok | ok |
| Windows build (debug) | n/a | inconclusive | inconclusive | inconclusive | inconclusive |

The Windows build failed in all copies on plugin header files and paths
in the temporary folder, so the very long path is most likely to blame, not the code.
This confirms neither a bug nor the correctness of the current code. The `build` folders
contain `.exe` files from 17 and 18 November, but they may be older than the current changes.
The Puppy and Kitty APKs came from copies with the two patches described in P1-1 and P1-2.

**How I tested.** I ran the apps as web builds in an isolated
browser, Puppy and Kitty from a copy in the temporary folder. I did not touch your data in
`%APPDATA%\Sagittarix` and changed nothing apart from this README.

**What I did not check.**

- I did not run the Windows version, because it would write to the real database, autostart,
  the tray and global shortcuts. This also applies to the panic key and the reminder windows.
- There was no phone or emulator, so the behavior on Android is inferred from the code.
- I did not test real toys, Lovense, Intiface or sync between
  two devices.
- In SagittBrowser I did not connect to booru sites and did not view their content.
  I checked the start screen (without an API key) and the code.
- I reviewed the task packs statistically and by pattern search, not sentence by
  sentence. The numbers about tone are approximate.

## Done after the analysis

- **Hard and Extreme profiles** in Puppy and Kitty (U-1). Hard is the default.
- **The small panel and the windows in the corner of the screen** no longer crash the app on Windows.
- **Safe stop** (P0-3): panic and the lock pause the toys, funscript,
  video and voice, and Lovense commands expire by themselves.
- **Lovense panel** in the settings: separate settings for each toy, battery, test,
  automatic connection and custom patterns.
- **Motors:** detection, test and separate motor power (Lovense and Intiface). Control of
  the Edge 2 through Lovense Remote still has to be confirmed on hardware.
- **Training with a toy** and **even tiles** in the Academy and on the Dashboard.

## 3. P0: fix first

### Age limit

- [x] **P0-1. SagittBrowser has no block on content that sexualizes children.** **Done 2026-11-20:** `lib/data/content_block.dart`, a list that cannot be turned off (loli, shota, child, cub, aged_down, elementary school… and variants), applied to results, favorites, followed tags, folders shared with Puppy/Kitty, sync, suggestions and search; other content unchanged. Nothing is added to the query (Danbooru's tag limit). **2026-11-20, review of the restrictions at the author's request:** this is the only content restriction in Browser that the author did not order. It stays as a hard limit, but the tags of lolita fashion (`gothic_lolita`, `lolita_fashion` etc.) are no longer blocked on their own. Request throttling, Danbooru's tag limit and the page limit are safeguards or site limits, not content filters.
  By default it enables Rule34, all ratings including Explicit, and an empty blacklist
  (`SagittBrowser/lib/data/library_store.dart:246-252`). Booru sites contain
  such drawings under tags like `loli` and `shota`. A fixed list that cannot be
  turned off is needed: added to the query, checked on the client side and
  applied also to favorites, followed tags, folders shared with
  puppy and data from sync. Existing entries that match the list have to be
  removed at startup. It is also a legal risk: in Poland art. 202 § 4b of the Criminal
  Code covers a generated image of a minor. This is not legal advice.
- [x] **P0-2. The puppy pack combines sex with childish themes.** **Closed by the author's decision 2026-11-20, no content changes:** thumb sucking imitates sucking a penis, and “little” in titles and phrases (e.g. “Good little girl.”) means being small next to the Dom, not childishness. The description below stays as history. To remove:
  the task in `SagittPuppy/assets/packs/tasks.json:1893` (and its copies in `..Bazy/`),
  the task with pigtails in `tasks.json:1713`, the phrase in `assets/packs/phrases.json:13`
  and the word “little” in titles (9 tasks). Kitty already has this removed and is
  a good model. The pack is copied into the user's data at startup, so besides
  editing the file a one-time migration of existing data is needed.

### User safety

- [x] **P0-3. Panic did not stop the toys or the video.** Fixed: panic and the lock
  pause the toys, funscript, video and voice until the return to the unlocked app,
  and Lovense commands expire by themselves after 3 s. Not tested on a real toy. Description
  of the original bug: `_doPanic`
  (`main.dart:1946`) sends stop only once and hides the window. The timers keep running:
  the toy panel sends a new power level every 100 ms (`main.dart:17553`), and so do funscript
  (`main.dart:21266`) and the training modes (`main.dart:11905`, `:11923`). So the toy starts
  again after a fraction of a second, and the Library video keeps playing with sound. The voice
  is not interrupted either. Without a PIN set, panic only hides the window. What is needed
  is a global “paused” state, respected by `vibrate()`, the player and the voice.
  The same state should apply with the ordinary lock.
- [ ] **P0-4. A keyholder session can grow without end, also at night.** Every
  skipped or expired task adds 120 minutes by default, with no upper limit
  (`main.dart:19332`). The task draw knows no quiet hours (`main.dart:6920`), and on
  Windows the app runs in the tray. With auto-assign on, a sleeping person
  gets one expiring task after another, and the lock time grows faster than it passes.
  With a hidden timer this is not visible. Needed: no penalties and assignments in quiet
  hours, a daily and a total limit on added time, and a hard maximum session
  time. This applies to both apps; in puppy it is especially important with a physical
  cage.
- [x] **P0-5. Puppy punishes using the emergency exit.** “Emergency release”
  takes away all XP for the session (`main.dart:19973`). With pain or numbness there must
  be no incentive to wait. Bring over kitty's behavior: a safeword without a penalty and
  an aftercare screen. Add a short note that pain, numbness, discoloration or
  swelling mean taking it off immediately. **Fixed 2026-11-19:** emergency
  release keeps the session's XP (without the time bonus), warns about the symptoms and ends with
  an aftercare screen.

### Privacy

- [x] **P0-6. Intimate data can end up in Google's backup.** No Android manifest
  sets `android:allowBackup="false"`, and backup is on by
  default. It covers the database, proof photos and automatic backups. Turn it off in
  all four apps and add exclusion rules. **Fixed 2026-11-19:**
  `allowBackup="false"` in five apps and in the `sagittarix_core` manifest, with
  rules that exclude everything from the cloud backup and from the transfer to a new device.
- [x] **P0-7. The PIN attempt limit practically does not work.** **Dropped by the author's decision 2026-11-20:** Android itself provides the PIN lock for apps, so we are not developing our own. A failed attempt counts only after
  8 digits or Enter (`main.dart:18197-18202`). You can type 4 digits, delete them
  and keep trying without a limit. In the test several series of wrong attempts gave no lockout
  and no message, and the correct PIN opened the app right away. The counter disappears after
  a restart anyway. Count an attempt when the PIN length is reached, save the counter and
  lengthen the pauses.
- [x] **P0-8. The PIN does not protect the data.** **Dropped by the author's decision 2026-11-20:** Android itself provides the PIN lock for apps, so we are not developing our own. It is an overlay on the interface. The database, JSON backups,
  proof photos, sync keys and API keys lie in the open, and the PIN hash is
  a single SHA-256 (`main.dart:18092`), so 4 digits are cracked at once. On Windows
  the Puppy and Kitty data and the keys are in one file, `sagittarix.db`. Target: encryption
  of the database and files with a key from the system store, and Argon2 or PBKDF2 for the PIN.
- [x] **P0-9. Android shows the app's content in the recents list.** No
  `FLAG_SECURE` in `MainActivity`. Add it as an option, on by default with a PIN
  or neutral mode, in Puppy, Kitty, Browser and Velvet. **Fixed 2026-11-19
  differently:** the `sagittarix_core` plugin hides the preview in every app. Android 13+
  takes no snapshot for the recents list (screenshots work), older versions get
  `FLAG_SECURE` only while in the background. To be confirmed on a device.

### SagittVelvet before real people

- [ ] **P0-10. Do not let real users in before the conditions are met.**
  Server-side accounts and permissions, 18+ verification, reporting and moderation, GDPR for
  orientation and intimate photos, account deletion, approximate location enforced
  on the server. Today “18+” is only a label, and `assert(age >= minimumAge)` in
  `models.dart:148` disappears in the release version.

## 4. What works well

- **The shared core.** The WAL database, separate app tables, the sharing contract and
  the data migration are well thought out and tested.
- **Android between apps.** The provider checks the signature of both sides, is
  read-only, and the file names are safe against path traversal.
- **Sync is solid in its principles.** Three-way merge, a one-time code,
  AES-GCM, a separate key per device, a pairing attempt limit.
- **The booru client.** Per-host queues and limits, request sharing, cache, handling of
  429 and cancellation are at a very good level.
- **Velvet as a mockup.** Chat, filters, galleries, meetups and the mobile layout work
  smoothly. `VelvetRepository` separates the interface well from a future backend.
- **Kitty has better safety rules than puppy:** a safeword, aftercare, clear
  exclusions and decisions documented in `RESEARCH.md`.
- **Privacy is partly thought through:** private notifications on Android, neutral
  mode, no reminder text while locked, the profile card off by default
  in both directions.
- **The signing key and `key.properties` are not in the repository.**

## 5. What does not work

### Puppy and Kitty

- [x] **P1-1. The web version does not compile**, although the README lists it as a target. The
  64-bit literals in `main.dart:13252` and `:13255` (Kitty `:12757`, `:12760`) are not allowed
  in JavaScript. With the hash replaced, the apps start.
- [x] **P1-2. The wizard hangs with animations turned off.** **Fixed 2026-11-23.** `_ms()` gives a time of
  zero, and `animateToPage` does not accept that (`main.dart:18677`, feed: `:13479`). In
  a debug build the dot moves on but the page stays. I did not check the release
  version. With no animations use `jumpToPage`.
- [ ] **P1-3. Reset does not remove everything** (`main.dart:9469`). Proof
  photos, backups, the profile photo and thumbnails stay. Reset also silently deletes the PIN.
  So the message “permanently deletes” is not true.
- [ ] **P1-4. The reset comes back through sync.** `forgetBases()` means that at the
  next sync nothing counts as deleted, so the data comes back from the other
  device.
- [x] **P1-5. Neutral mode leaks.** **Fixed 2026-11-23.** The reminder about the end of the lock on Windows
  contains “good boy” regardless of the setting (`main.dart:2143`).
- [~] **P1-6. Sync broadcasts what the app is.** **Partly 2026-11-24:** hubs announce themselves neutrally (`LSYNC-A` Puppy, `LSYNC-B` Kitty), and `/hello` gives `lan-sync`. The hub does not answer the old markers; the clients (Dom, phones) still ask for them, to find older versions. Answering only in pairing mode is still open, because it changes the order of the connection steps. Puppy answers
  `GOODBOY!` on the network, and `/hello` without signing in gives `good-boy` and the device name
  (`main.dart:16497`, `:16551`). Kitty gives `sagitt-kitty`. Use a neutral
  name and answer only in pairing mode.
- [x] **P1-7. The hub confirms a save that may not have happened.** **Fixed 2026-11-23 in the core.** The result of `apply()` is
  ignored (`main.dart:16659`), so after a failed save the devices consider the state
  agreed.
- [~] **P2-1. The sync server reads a request body of any size before authentication** **Partly 2026-11-20:** a limit of 64 MB for `/push` and 256 KB for the rest, response 413; binding to a one-time value is still open.
  and listens on all interfaces (`main.dart:16475`, `:16562`). Add a size
  limit. Requests and responses should be bound to the path and a one-time value,
  because today the protection against replay is mainly a 10-minute time window.
- [ ] **P2-2. The keyholder can be bypassed by changing the clock**, and the keyholder PIN has
  unlimited attempts. For a solo lock this is acceptable, but it has to be written down.
  Real control needs a remote keyholder.
- [ ] **P2-3. A full state save on every change, on the UI thread.** The state alone
  after the starter pack is about 130 KB and grows with the history, and sync keeps a second
  copy of it. Move the history and sessions to separate SQLite tables.
- [ ] **P2-4. A camera photo may stay in the cache** after it is copied to `proofs`
  (`main.dart:18983`). Delete the temporary file.
- [ ] **P3-1. SECTIONS button to be confirmed.** In the test browser it did not
  respond at widths of 768 and 1024, it worked at 375, and the widget test at 800
  passes. It may be the environment's fault. Check a window narrower than 1200 px.

### SagittBrowser

- [x] **P1-8. The API key can show up in an error message.** The key is in the request
  address, and a connection error pastes in `$e` (`booru_client.dart:191`). An HTTP exception
  usually contains the address. Clean the address before showing the error.
- [x] **P1-9. No PIN, panic or private mode** **Dropped by the author's decision 2026-11-20:** Android itself provides the PIN lock for apps, so we are not developing our own. This despite it being the most openly
  NSFW app in the set. The keys and the history lie in the open.
- [x] **P2-5. The app does not use the shared database.** It keeps its state in
  SharedPreferences (`library_store.dart:378`), against the ecosystem's principle. **Done 2026-11-20:** the library, tag categories and offline folders are in the `browser` component of the shared Sagittarix database (`lib/data/library_storage.dart`). On first start the data moves from SharedPreferences to the database, and the old copy is removed. When the database cannot be opened, the app starts on SharedPreferences. The API keys stay in the system's secure storage.
- [x] **P2-6. The blacklist works only after a page is fetched,** so result pages
  can be almost empty, and a folder shared with puppy is not filtered by it. **Done 2026-11-20:** on rule34, gelbooru and other Gelbooru sites the blacklist (up to 40 tags) and the main tags of the hard block go into the query as `-tag`, so the pages and the result counter are full. Danbooru stays with the filter after fetching, because it counts the tags toward its limit. A folder shared with Puppy/Kitty skips posts from the blacklist.
- [x] **P3-2. The README is the Flutter template.** Describe the features, sources and content rules. **Done 2026-11-20.**

### SagittVelvet

- [ ] **P1-10. Console error on the profile card.** `AnimatedSize` in
  `widgets/profile_card.dart:198` reports “mutated in its own performLayout” while
  browsing.
- [x] **P1-11. Nobody can be reported.** **Done 2026-11-20 (in the mockup):** “Report” in the profile menu with reasons (urgent: looks <18, content without consent), a description and a block option; `report` and `sentReports` in the `VelvetRepository` contract, so a backend has to support them. The profile menu has only “Block”. The
  `VelvetRepository` contract has no reports, registration, account deletion or verification.
- [ ] **P2-7. Some features are fake:** adding a photo inserts demo art,
  every gallery request is approved after 4 seconds, the “verified” badge is
  hard-coded. That is fine for a mockup, but it has to be labeled before demos.
- [ ] **P2-8. A text raises doubts about consent.** The expectation “Say yes first, ask
  later” (`demo_seed.dart:592`) is a bad signal on a dating site. Change it.

### Documentation that does not match the code

- [ ] **P3-3.** `SagittPuppy/README.md` says there is no ready-made content, while the wizard
  offers a pack of 222 tasks and 101 phrases.
- [ ] **P3-4.** The same file says the app “does not control a device”, while it has
  toy control. What it means is that it does not verify the physical state.
- [ ] **P3-5.** Contradictions about reminders: “Windows-only” versus a full section on
  Android, and in the settings “Android reminders are not available yet”
  (`main.dart:6200`).
- [ ] **P3-6.** Outdated: “Icons are temporarily omitted”, “99-item catalog” versus
  113 trophies, “Flutter 3.13.5” (that is the Dart version).
- [ ] **P3-7.** Kitty's README gives the Android id `com.sagittarix.sagitt_kitty`, while the build
  uses `com.sagittarix.sagittKitty`.
- [ ] **P3-8.** `PLAN.md` still speaks of “Good Boy”, and the package, the Android id and files still
  give away the old name (`boy_trainer`, `app.goodboy.trainer`, `good_boy_auto_`).

## 6. What is missing

### Foundations

- [ ] **P1-12. A shared Puppy and Kitty engine.** Extract a package, e.g.
  `sagittarix_companion`, and pass the content, names and differences through configuration.
- [x] **P1-13. CI.** The repository has no workflow. **Done 2026-11-20:** `.github/workflows/ci.yml`, analyze and tests of six packages on Windows. To start with: analyze, tests
  of all packages and a web build.
- [~] **P1-14. Tests of risky paths:** **Partly 2026-11-24:** the Dom's outbox (waiting offline, order, a rejected command without retrying, disconnection by the sub), keyholder penalties in Puppy and Kitty, the hub's neutral marker. Panic/safeword, the toy after panic and the sync merge already had tests. Remaining: PIN, reset, the wizard without animations and the content filter in Browser. Originally: panic, PIN, keyholder penalties, sync merge
  in puppy, reset, the wizard without animations, the content filter in Browser.
- [ ] **P2-9. Encrypted export and backup** with a password.
- [x] **P2-10. Shared lock and privacy in `sagittarix_core`:** **Dropped by the author's decision 2026-11-20:** Android itself provides the PIN lock for apps, so we are not developing our own. PIN, panic, hiding the
  preview, a neutral name and icon.
- [ ] **P2-11. Local error log.** Many `catch (_)` blocks hide failures.

### Puppy and Kitty

- [ ] **P1-15. A situation filter for the draw.** Today the draw knows only intensity,
  level, limits and weight. Missing: “home alone / away from home / with a partner”, the
  equipment owned and the time available. Kitty has about 39 tasks that mention a partner, which
  can come up for a solo person.
- [ ] **P1-16. Hours without tasks** for assignment, penalties and expiries.
- [ ] **P2-12. Limits profile:** categories and themes set to “never”, respected by the import,
  chains and the wheel.
- [ ] **P2-13. A remote keyholder** as a second person with real control.
- [ ] **P2-14. Safe long sessions:** a periodic check-in, a hygiene reminder
  and an unconditional end.
- [ ] **P2-15. Blocking overlays and the voice during screen sharing** and in
  presentation mode. Today, with the option on, an explicit phrase can appear on the desktop.
- [ ] **P3-9. Background sync on Android.**

### SagittBrowser

- [x] **P2-16. Downloading, offline collections and library export/import.** **2026-11-20:** library export and import (favorites, followed tags, folders, blacklist, presets; without API keys; the import only adds and goes through the hard block). Downloading posts to a folder existed before. **Offline collections done 2026-11-20:** a favorites folder (and the unsorted ones) can be marked “Keep offline on this device”; the originals, playable videos and previews are downloaded into the app's storage, the grid, viewer and player take the files from disk, deleted posts disappear from disk, the settings show the state, the space used and “Delete offline files”. The choice is per device and does not sync.
- [x] **P3-10. Your own filter sets** (tag and rating presets). **Done 2026-11-20:** saving a search with its ratings with a button next to the search field, preset chips at the start, removal with a cross.

### SagittVelvet

- [x] **P1-17. Registration and onboarding:** today there is only “Enter the demo”. **Done 2026-11-20 (in the mockup):** “Create your profile” next to the demo: nickname, date of birth (age calculated from the date, <18 cannot enter), gender, orientation, city, role, what the person is looking for and the house rules; `register` in the `VelvetRepository` contract, a backend has to check the age again.
- [~] **P1-18. Safety tools:** **Partly 2026-11-20 (in the mockup):** reports (P1-11), hiding the online status, read receipts (both ways), who can send explicit photos (everyone / after a conversation / nobody). Server-side blocks wait for the backend. Reports, blocks on the server, control over
  who can write and send photos, hiding the online status and read receipts.
- [~] **P2-17. Consent in the product:** **Partly 2026-11-20:** an “explicit” photo in the chat arrives blurred until the recipient decides to look; limits on the profile exist (U-8). Clear limits on the profile, a request before an intimate
  photo, blurring until it is accepted.
- [ ] **P2-18. A backend** as a second implementation of `VelvetRepository`.

## 7. What there is too much of

- [ ] **P1-19. Code duplication.** `main.dart` has 20,865 lines in puppy and 20,374 in kitty,
  and the similarity is 96.5%. Without splitting it into modules, every fix from this list
  will be made twice.
- [ ] **P2-19. Too many parallel reward systems:** XP, levels, coins, the shop,
  random rewards and punishments, challenges, streaks, freezes, trophies. Keep one main
  currency of progress and one currency to spend, and gather the rest on one screen.
- [ ] **P2-20. Manual trophies.** 99 of 113 in puppy and 100 of 115 in kitty are ticked by the
  user, so they mean nothing. Turn some into automatic ones, the rest into
  a personal “to do” list.
- [ ] **P2-21. Settings.** 12 groups in one section. Split them into simple presets and
  an advanced view.
- [ ] **P2-22. Repetitive tasks.** Puppy has 27 titles with “go out”, often differing in
  one element (lipstick appears twice in almost the same form), and 16 of the “Write…” type.
  Kitty has 12 “Write…”. Combine them into templates with variables.
- [ ] **P2-23. The Public category is misleading.** A large part is writing on the body or
  tasks at home. Separate “going out”, “a mark on the body” and “at home”.
- [ ] **P3-11. Puppy's phrases have only one category** (“Sissy Trigger”, 101 of them),
  so the category filters do nothing.
- [ ] **P3-12. Junk in the repository.** `SagittPuppy/..Podstawy` is 53 tracked files
  of an old template, and `..Bazy` duplicates the packs from `assets/packs`.
- [ ] **P3-13. Kitty uses many of the same images as puppy:** 26 of 37 files in
  `assets/ui` are identical.

## 8. Are the apps too tame

**Yes, but mainly in behavior, not in vocabulary.** The titles are sharp. The mild parts are
the defaults, the consequences and the task descriptions. SagittVelvet, on the other hand, is
tame throughout, and SagittBrowser has the opposite problem: it lacks a lower
limit.

### What softened Puppy and Kitty at the time of the analysis

The first rows and skipping have already been changed by the Hard profile.

| Mechanism | State today | Effect |
|---|---|---|
| Maximum intensity | 3 by default | 97 of 222 puppy tasks (44%) and 129 of 326 kitty tasks (40%) hidden |
| Wizard | does not ask about intensity | the user may not know that a sharper part exists |
| Start | level 1, intensity 1-2 | in puppy 41 of the 75 starting tasks are Feminization, mostly makeup and clothing |
| Pace | 500 XP per level, about 17 XP per task | about 30 tasks to level 2 with the default goal of 1 a day |
| Skipping | no XP and no penalty | skipping is cheaper than letting a task expire, because expiry takes XP |
| Penalties for skipping, expiry, a missed day | off by default | no pressure |
| Random reward after a task | chance 0 | the reward system is invisible until someone finds it |
| Streak bonus | off by default | the streak means little |
| “Choose another” | leads to the task list | the draw is easy to bypass |

### Sharp title, polite description

The share of tasks with strong vocabulary. Counted with a simple word list, so these are
approximate values.

| Category | Puppy: title / description | Kitty: title / description |
|---|---|---|
| Humiliation | 94% / 62% | 93% / 42% |
| Oral | 100% / 14% | 71% / 7% |
| Sex | 100% / 27% | 80% / 6% |
| Punishment | 100% / 20% | 68% / 6% |
| Anal | 85% / 47% | 75% / 18% |
| Degradation | 50% / 0% | 50% / 8% |

The title gives an order, and the description sounds like a user manual. In kitty, in addition, nine
categories have 0% strong vocabulary in the titles, and Aftercare and Pelvic Floor go into
the same draw as the hardcore tasks, which spoils the mood.

### Proposals

- [x] **U-1. Profiles:** Hard by default, switching to Extreme in the wizard and
  the settings. No Soft profile, at the author's request. The table above describes the state
  before this change.
- [ ] **U-2. Strict mode with one switch:** a penalty for skipping and expiry,
  a consequence for a missed day, limited redraws, a higher daily goal.
  The safeword, pause and quiet hours always stay available.
- [ ] **U-3. A faster path for the experienced:** the option to start from a higher level
  or to unlock a range of intensity.
- [x] **U-4. Separate the order from safety.** **Done 2026-11-20:** a `safety` field in the task (pack, editor, copying, “Update starter texts”), shown under the description in small print with an icon. A new `safety` field: the description can
  be in the app's tone, and the rules are separate, always visible under an icon.
- [x] **U-5. Rewrite the Oral, Sex, Punishment, Anal and Degradation descriptions** **Done 2026-11-20:** 57 descriptions in Puppy and 73 in Kitty in the tone of the titles; the safety rules in `safety`; existing installations through “Update starter texts”. So that they have
  the tone of the titles, after agreeing on the vocabulary and limits first.
- [x] **U-6. Take Aftercare and Pelvic Floor out of the draw** **Done 2026-11-20:** Kitty does not draw these categories; they stay in the library, aftercare comes after a session, the pelvic floor has the Pelvic Flow mode. Into separate modes.
- [ ] **U-7. Sharper interface language in the chosen profile:** greetings, completion
  and failure messages. Neutral mode and private notifications stay neutral.
- [x] **U-8. Velvet: stop pretending to be dates over wine.** **Partly done 2026-11-20:** role (Dom/sub/Switch/Curious), 26 kinks and hard limits on the profile and in the editor, match % on the card and the profile, clashes with limits, filters by role, kinks and “hide clashes”, the meetup types Straight to bed, Hotel room, Play session, Kink club night. The texts and descriptions of the demo profiles are unchanged (the author's decision). Today the meetups are Drinks,
  Dinner or Board games, and the profiles talk about jazz and cooking. Add, for adults:
  intentions, preferences and kinks, hard limits, matching by them, bolder descriptions
  and meetup types. Private galleries stay behind consent. The demo art can remain
  silhouettes of adults.
- [ ] **U-9. The author's decision: the word “Fag” in 2 puppy tasks.** Kitty leaves it
  out on purpose. If it is to stay, it should be behind a separate consent in the limits profile.

### What not to loosen

I do not treat these limits as tameness and will not weaken them:

- no children or childish themes in a sexual context, in drawings either;
- no involving people who have not consented, and no exposing yourself to strangers;
- choking and breath restriction as well as self-harm stay out of the packs;
- the safeword and the immediate exit always work, with no penalty;
- tasks in public places should not lead to offences. It is worth reviewing again
  “Touch yourself in a public toilet” and “Cum in a parked car” in kitty.

## 9. Proposed order

1. **Limits and safety:** P0-1, P0-4, P0-5 (P0-2 closed by the author's decision).
2. **Privacy:** P0-6, P0-7, P0-9, then P0-8.
3. **Quick bugs:** P1-1, P1-2, P1-3, P1-4, P1-5, P1-6, P1-8, P1-10.
4. **Foundation:** tests and CI (P1-13, P1-14), then the shared engine (P1-12, P1-19).
5. **Character of the apps:** U-2 to U-7 and the situation filter P1-15.
6. **Velvet:** U-8, then P1-17, P1-18 and the backend, only then real users.
7. **Cleanup:** the excess of systems, settings, documentation and the repository.
