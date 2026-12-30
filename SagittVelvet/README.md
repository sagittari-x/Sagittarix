# Sagitt.Velvet

Portal for adults looking for casual, discreet connections. Part of the
Sagittarix ecosystem. The folder and package keep the name `SagittVelvet`.

Targets: **web and Android**. The Windows runner is kept in the project for
later, and the shared borderless window already works there.

```
flutter run -d chrome
flutter run -d <android-device>
```

## Status: demo

The app runs entirely on `DemoRepository`: fictional adults, faceless neon
artwork from ComfyUI (`assets/art/`) instead of photos, and timers that play the other side of a conversation
(delivery, read receipts, typing, replies). Nothing is sent anywhere. Saved
search preferences stay on the device; everything else resets when the app
closes.

Portal data stays out of the shared Sagittarix database, which other apps can
read. The one exception is the profile card the user may choose to share with
sagitt.puppy (My profile, Linked profile): main photo, nick, age, city and
expectations. Cards reach the other app on Android and Windows; on the web only
when both apps are served from the same address.

## Structure

| Folder | Contents |
|---|---|
| `lib/models/` | Domain classes, without UI |
| `lib/data/` | `VelvetRepository` (the contract), `DemoRepository`, `ApiRepository`, search |
| `server/` | Backend API (Dart, Postgres) |
| `docker/`, `docker-compose.yml` | Web build with nginx, API and database |
| `lib/app/` | Theme, navigation state, formatting |
| `lib/screens/` | Discover, Nearby, Online, Favorites, Meetups, Messages, profile, account |
| `lib/widgets/` | Profile card, photo view, shared pieces |

The UI talks only to `VelvetRepository`. A backend is added by implementing
that class and passing it to `SagittVelvetApp` in `main.dart`.

## Backend, stage 1 (local Docker, test data only)

`server/` is a Dart API (shelf) on Postgres; `ApiRepository` is the app side.
Stage 1 has accounts (e-mail and password, bcrypt, 30-day session tokens that
are stored hashed), profiles, search and reports (urgent ones flagged). The
server checks the age from the birth date again and stores only the city, never
a position. Favorites, blocks and settings stay on the device. Photos,
galleries, meetups, messages, notifications and the linked sagitt.puppy card
are not on the server yet: in this mode they are empty, and using them throws
"not on the server yet".

```
docker compose up --build      # in SagittVelvet/
```

- app: http://localhost:8081 (the web build talks to `/api` through nginx)
- API: http://localhost:8080 (`/health`, `/auth/register`, `/auth/login`,
  `/auth/logout`, `/me`, `/profiles`, `/profiles/<id>`, `/reports`)
- test accounts `test0@velvet.test` to `test5@velvet.test`, password in
  `server/lib/seed.dart`, added once into an empty database (`VELVET_SEED=1`)
- the database lives in the `velvet-db` volume; `docker compose down -v` wipes it

Without Docker: `flutter run --dart-define=VELVET_API=http://10.0.2.2:8080`
(Android emulator; debug builds allow plain HTTP) or with your machine's
address. Without `VELVET_API` the app is the demo, as before.

Tests: `server/test/api_test.dart` (API on an in-memory store) and
`test/api_repository_test.dart` (the app's repository against the real API
handler; it also checks that the server and the app use the same enum values
and cities). The Postgres store (`server/lib/pg_store.dart`) runs only in
Docker.

## Required before real users

Privacy and safety (section 8 of the brief) are postponed. The demo must not go
live without at least:

- real accounts and server-side access rules, including for private galleries
- age verification: the current 18+ notice is only a label
- reporting and moderation of people, photos and messages
- GDPR handling: sexual orientation and intimate photos are sensitive data, so
  consent, retention, export and account deletion need designing up front
- approximate location only, enforced on the server
