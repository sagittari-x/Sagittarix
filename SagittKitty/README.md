# sagitt.kitty

sagitt.kitty is a private, local-first BDSM and kink task companion for adult women, and part of the Sagittarix ecosystem. It shares its engine and explicit character with sagitt.puppy, with content rebuilt for women: humiliation, degradation, public dares, punishment, anal, oral, denial, bondage and kitten play, from mild to extreme. `RESEARCH.md` (in Polish) explains the choices.

The recipient's age is verified personally before an installer is provided. Installers are not published online. The interface is English-only.

## Sagittarix

The shared database, sharing rules and sync are documented in `../SagittPuppy/README.md`. This app uses:

| Item | Value |
|---|---|
| Component id | `kitty` (tables `kitty_*`) |
| Android / iOS id | `com.sagittarix.sagitt_kitty` / `com.sagittarix.sagittKitty` |
| Windows exe and data folder | `sagitt_kitty.exe`, `%APPDATA%\Sagittarix\sagitt.kitty\` |
| LAN sync ports | 47133 (HTTP), 47134 (discovery) |

Data is separate from sagitt.puppy and nothing is imported from it. Kitty pairs only with other Kitty installs. Android release builds use sagitt.puppy's keystore, so Sagittarix apps can exchange shared collections.

## Sections

- **Dashboard:** level, active task, phrases, stats, quests and counters (Slipped, Needy).
- **Tasks & Rewards:** task library, roulette, schedules, proof, chains, Dirty Talk phrases, rewards, punishments and shop.
- **Progress:** XP, levels, goals, streaks, challenges, charts and heatmap.
- **Slut Trophies:** 15 automatic milestones and a personal catalog of 100.
- **Kitten Academy:** Keep the Beat, Hold Challenge, Reach the Count, Edging, Pelvic Flow and Mantra, plus guided courses, your own goals (deadline, linked course, XP and a punishment if the deadline passes) and links to OMGYES, Dipsea and Quinn.
- **Library:** vertical feed of your own media, with funscript sync.
- **Denial Sessions:** timed sessions with optional wearable, outfit and keyholder rules (hidden release time, daily wheel, task penalties, keyholder PIN, one breather a day).
- **Devices (optional):** Lovense Remote and Intiface Central, with a power cap and STOP ALL. Panic and the lock stop toys, funscript, video and speech until you are back in the unlocked app. Lovense commands run for 3 seconds and are renewed while in use, so the toy stops by itself if the app or network fails. **Lovense panel** (Settings → Devices): per-toy on/off, name, power limit and functions, battery with a low-battery warning, a 2-second test, automatic connect and reconnect. **My patterns:** draw your own patterns for Toy control. Lovense built-in presets are not used because they would bypass the power limits. **Motors:** separate motors are used automatically when Lovense Remote reports them; for models such as Edge a guided test decides, because the local API does not document per-motor control. Intiface Central addresses each motor directly. **Training + toys:** each training mode has its own toy options and strength (for example pulse on the beat, build up towards the target, a burst every ten reps, or a ramp between edges).
- **Slut Settings:** appearance, rules, reminders, PIN, panic key, sync, backups.

## Safety rules for this app

- The safeword ends a keyholder session at any time and keeps the XP for the time so far.
- A denial session is a record. The app does not control or verify anyone's body.
- Every session ends with an aftercare reminder.
- Starter content is hard but excludes age play, breath or neck restriction, self-injury, and anything involving people who have not agreed. Hard is the default profile: every intensity is in the draw from level 1 and skipping costs the task's XP penalty. Extreme adds punishments for expired tasks and missed days and a daily goal of at least 3. A maximum intensity can be set.
- Pelvic Flow is not medical treatment. It gives release twice the time of the squeeze and warns people with pelvic pain to skip it.

## Starter packs

`assets/packs/` holds 326 tasks, 106 phrases, 30 rewards, 28 punishments and 11 courses. The welcome wizard offers each of them, and **Add starter courses** in Kitten Academy adds courses from a newer version that are still missing. Everything can be edited, disabled or replaced through JSON import. **Update starter texts** (settings → Local data) rewrites the starter tasks, rewards and courses you already have with the latest wording, matched by current or former title, and keeps their settings and history.

## Build

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

`tool/build_installer.ps1` builds `build/installer/SagittKittySetup-<version>.exe` (needs Inno Setup 6).
