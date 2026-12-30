# sagittarix_core

Shared code of the Sagittarix ecosystem, used by every app in `Aplikacje/`
(SagittPuppy, SagittBrowser, ...). It is a local package, never published.

## Use in an app

```yaml
# pubspec.yaml
dependencies:
  sagittarix_core:
    path: ../sagittarix_core
```

```dart
import 'package:sagittarix_core/sagittarix_core.dart';
```

## What lives here

| Folder | Contents |
|---|---|
| `lib/src/store/` | Shared SQLite database (`%APPDATA%\Sagittarix\sagittarix.db`), component registration; `localStorage` fallback on web |
| `lib/src/ui/` | `SagittarixColors` and theme, glass/neon effects, borderless desktop window |
| `lib/src/shared/` | `SharedCollection`: collections one app shares with the others (`SharedCollections.publish / list / byRef`); `SharedProfileCard`: an opt-in, read-only profile card (`SharedProfiles`) |
| `lib/src/trance/` | Trance sessions (`package:sagittarix_core/trance.dart`) for puppy and kitty: setup (length, mantras, a Library video underneath, voice, spiral, toy), the full-screen session (slow spiral that never flashes, mantras read by the app's voice, the toy swelling under the sub's cap, stopped by panic via `ToySafety`) and the mantra typed back at the end (`mantraAccuracy`, XP only for a full session) |
| `lib/src/dom/` | Sagitt.Dom's link (`package:sagittarix_core/dom_link.dart`): `SubStatus` and the models a Dom sees, `DomLink` (discovery of puppy and kitty hubs, pairing with a Dom code, `/status`, `/command`, `/catalog`, `/proof`), `DomCommand` (every order a Dom can give), `DomInbox` (the sub's side: runs orders through the app's `DomSubActions`, keeps queue, suggestions, standing rules, photo and video demands, begging, the Dom's planned orders (run on time, also daily), rituals, check-ins, videos to watch, trance sessions and the Dom's log, enforces the 12 h a day limit; a safeword or emergency release is logged as `HistoryKind.safety` and calls the plans off) and `DomInboxCard` (what the sub sees of their Dom) |

Rule of thumb: if a second app would want it too, it belongs here. Screens,
navigation, app-specific tables, assets and installers stay in the app.

The database layout is documented in `SagittPuppy/README.md` →
"Sagittarix ecosystem".

## Sync

`SyncDocuments` and `CompanionSync` let any app travel with sagitt.puppy's
device sync: one connection, merged record by record for every app.

The same hub serves Sagitt.Dom (orders at `/command`, lists at `/catalog`,
proof pictures at `/proof`; bodies over 256 KB, 64 MB for `/push`, are
refused before anything is read). A device paired from `DomAccessPanel`
("Give my Dom control") gets the role `dom`: it may read `/status` (the
app's `readSubStatus`) and nothing else, never `/pull` or `/push`. With Dom
access on, the hub also runs on a phone while the app is open. The sub turns
it off or unpairs the Dom at any time.

## Android privacy

Every app that depends on the package inherits from its manifest
`allowBackup="false"` and rules that keep everything out of Google's cloud
backup and device transfers. The plugin also hides the app's content from
the recent-apps overview: no snapshot on Android 13+, `FLAG_SECURE` while in
the background on older versions.

## Android

The package is also a small Flutter plugin (`android/`). Apps can't open each
other's database there, so `SharedCollections` exports snapshots through a
read-only ContentProvider that answers only apps signed with the same key.
Release builds of every Sagittarix app must therefore share one keystore.

## Tests

`flutter test` here covers the shared-collections contract. Tests call
`debugUseSagittarixDatabaseAt` so they never touch the real database in
`%APPDATA%\Sagittarix`.
