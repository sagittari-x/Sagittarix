# SagittWidgets Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Nowa aplikacja `SagittWidgets/` (Flutter, Windows): 7 widgetów Sagittarix na pulpicie, przyciąganych do siatki ikon, w trybie pełnym i neutralnym.

**Architecture:** Jedno przezroczyste okno Flutter na cały obszar roboczy, przypięte do warstwy pulpitu i przycięte (`SetWindowRgn`) do prostokątów widgetów. Dane czytane z bazy Sagittarix tylko do odczytu (nowe API rdzenia, bez rejestrowania komponentów). Aplikacje publikują o sobie „snapshot” we własnym komponencie, a widget wysyła im prośby (`reroll`, `panic`, `focus`) przez swój komponent `widgets` — nikt nie pisze w cudze dane.

**Tech Stack:** Flutter/Dart (SDK ^3.13.5 jak rdzeń), `sagittarix_core` (`../sagittarix_core`), `sqlite3`, `window_manager` (już w rdzeniu), nowe: `win32` + `ffi`, `tray_manager`, `hotkey_manager`, `launch_at_startup`.

**Spec:** `docs/superpowers/specs/2026-11-25-sagittwidgets-design.md` (makiety: Figma „SagittWidgets — prototypy”).

## Global Constraints

- Platforma: Windows. Monitor główny na start.
- Pole siatki = odstęp ikon pulpitu × DPI (przy 100% zwykle ~76 px); widget = `n × pole − 2 × 4 px`.
- Rozmiary: Phrase 4×2, Progress 2×2, Tasks 3×3, Dom link 3×2, Slideshow 2×3, Panic 1×1, Timer 2×1.
- Kolory: akcent = `accent_color` aplikacji (domyślnie `0xFF8B5CF6`); Dom = `0xFFE11D48`; Panic = `0xFFFF6B81`. Szkło: tło `0xFF0B0A12` @ 62% + biel 5%, ramka biel 10% (pełny: akcent 40% + poświata akcentu α .2, blur 30), rozmycie 22, promień 20 (1×1: 16).
- Widget nigdy nie pisze do komponentów `puppy`/`kitty`/`dom`/`browser` i nigdy ich nie otwiera przez `openSagittarixComponent` (to rejestruje komponent = zapis).
- Panic działa tą samą ścieżką co w aplikacji (`_doPanic`) i jest widoczny w obu trybach.
- Tryb neutralny = przełącznik widgetów **lub** `neutral_mode` aplikacji; bez cząsteczek i poświaty.
- Skrót „ukryj wszystko”: domyślnie Ctrl+Alt+H.
- Animacje stoją, gdy: `sagittarixMotion == false`, system ma wyłączone animacje, okno pełnoekranowe na pierwszym planie, zasilanie z baterii, tryb neutralny. Cząsteczki ~30 kl./s.
- Teksty UI po angielsku (jak w aplikacjach), komentarze w kodzie po angielsku.

## Doprecyzowania projektu (wyszły z kodu)

1. **Reroll bez zapisu w cudzych danych.** Widget sam losuje frazę (wspólna funkcja w rdzeniu) z listy w snapshocie i wysyła prośbę `reroll` z wybranym `phraseId`. Aplikacja stosuje ją od razu, jeśli działa, albo przy następnym starcie. Do tego czasu widget pokazuje swoją wylosowaną frazę.
2. **„Otwórz aplikację”:** aplikacje nie mają blokady drugiej instancji, a dwie kopie piszące tę samą bazę gubią dane. Jeśli aplikacja działa (snapshot odświeżony < 75 s temu), widget wysyła prośbę `focus`. Jeśli nie, uruchamia `exe` ze snapshotu.
3. **Dom link:** przyciski otwierają lub aktywują Sagitt.Dom (`focus`). Wysyłanie poleceń z widgetu to osobny etap, bo outbox Doma żyje w pamięci jego aplikacji.
4. **Tasks:** zadanie w toku (`task`) + kolejka od Doma (`queue`) jako do zrobienia, dzisiejsze wpisy z `recent` jako zrobione, nagłówek `doneToday / dailyGoal`, wszystko z `SubStatus`. Bez nowej logiki zadań.
5. **Slideshow:** pierwsza kolekcja współdzielona `SharedCollections.list(owner: 'browser')`, tylko obrazy, `previewUrl`. Znacznik pokazuje pozycję (`7/40`), a nie „nowe”.

## Review Focus

1. Klik w widget, gdy aplikacja już działa → nie może wystartować druga kopia (utrata danych). Test w Task 3 (`isRunning`) i Task 9.
2. Stary `panic` czekający w kolejce nie może odpalić godziny później przy starcie aplikacji → prośby `panic` starsze niż 10 s są pomijane. Test w Task 3.
3. Kilka rerolli przy zamkniętej aplikacji → stosowany tylko najnowszy. Test w Task 3.
4. Zmiana DPI lub rozdzielczości → zapisane pozycje poza ekranem lub nachodzące na siebie → przycięcie do siatki i przesunięcie na wolne pole. Test w Task 5.
5. Brak bazy, brak aplikacji albo snapshot ze starszej wersji → pusty stan widgetu, bez wyjątku. Test w Task 2 i Task 3.

---

### Task 1: Spike — okno na warstwie pulpitu z regionem (ryzyko projektu)

Najpierw dowód, że pomysł działa. Bez UI widgetów.

**Files:**
- Create: `SagittWidgets/` (`flutter create --platforms=windows --org com.sagittarix --project-name sagitt_widgets SagittWidgets`), `pubspec.yaml` z `sagittarix_core: {path: ../sagittarix_core}`, `win32`, `ffi`
- Create: `SagittWidgets/lib/win/desktop_window.dart`
- Modify: `SagittWidgets/lib/main.dart`

**Interfaces:**
- Produces (`desktop_window.dart`):
  - `Future<void> attachToDesktop()`: okno bez ramki, przezroczyste, bez ikony na pasku, na obszarze roboczym monitora głównego, przypięte do warstwy pulpitu (WorkerW/Progman, jak Rainmeter „On Desktop”), odporne na Win+D.
  - `void setRegion(List<Rect> rects)`: region okna = suma prostokątów (piksele fizyczne); `[]` = całe okno.
  - `Size iconCell()`: odstęp ikon pulpitu w px fizycznych (`SystemParametersInfo SPI_ICONHORIZONTALSPACING/SPI_ICONVERTICALSPACING`).
  - `double dpiScale()`, `Rect workArea()`.
  - `Stream<void> explorerRestarted()`: komunikat `TaskbarCreated`, po którym trzeba ponownie wywołać `attachToDesktop()`.

- [ ] **Step 1:** Utwórz projekt i zależności; `flutter pub get` przechodzi.
- [ ] **Step 2:** `main.dart` rysuje 2 kolorowe prostokąty w miejscach pól (1,1)–(4,2) i (6,1)–(7,2), z regionem tylko na nie.
- [ ] **Step 3: Weryfikacja ręczna** (`flutter run -d windows`):
  - prostokąty leżą pod innymi oknami, a kliknięcia obok trafiają w pulpit i ikony,
  - po Win+D i po `taskkill /f /im explorer.exe & start explorer` prostokąty wracają,
  - przy skalowaniu 150% wielkości pola rosną proporcjonalnie.
  Zapisz wyniki w `SagittWidgets/README.md` (sekcja „Desktop layer”). **Jeśli Win+D lub restart Eksploratora nie da się opanować, zatrzymaj się i wróć do autora**, bo to podważa podejście A.
- [ ] **Step 4: Commit** `feat(widgets): desktop-layer window spike`

### Task 2: Rdzeń — odczyt cudzych dokumentów bez rejestracji

**Files:**
- Modify: `sagittarix_core/lib/src/store/sagittarix_store.dart`, `sagittarix_store_native.dart`, `sagittarix_store_web.dart`
- Test: `sagittarix_core/test/read_document_test.dart`

**Interfaces:**
- Produces:
  - `Future<String?> readSagittarixDocument(String componentId, String key)`: `SELECT value FROM <id>_kv WHERE key=?`; `null`, gdy brak tabeli lub klucza; nic nie zapisuje (żadnego wpisu w `sagittarix_components`). Web: `null`.
  - `Future<int> sagittarixDataVersion()`: `PRAGMA data_version` na wspólnym połączeniu (zmienia się po zapisie z innego procesu). Web: `0`.

- [ ] **Step 1: Testy** (z `debugUseSagittarixDatabaseAt` na pliku tymczasowym):
  - `reads a key another component wrote`: `openSagittarixComponent('puppy',…)`, `setString('state','{"x":1}')` → `readSagittarixDocument('puppy','state') == '{"x":1}'`.
  - `missing component returns null and registers nothing`: `readSagittarixDocument('nope','k') == null` i `SELECT count(*) FROM sagittarix_components WHERE id='nope'` = 0.
  - `data version changes after a write from another connection`: drugie połączenie `sqlite3.open(path)` zapisuje do `puppy_kv` → `sagittarixDataVersion()` różni się od poprzedniego odczytu.
- [ ] **Step 2:** `cd sagittarix_core && flutter test test/read_document_test.dart` → FAIL (brak funkcji).
- [ ] **Step 3:** Implementacja; nazwę tabeli waliduj tym samym regexem co id komponentu (`^[a-z][a-z0-9_]{1,31}$`), bo idzie do SQL.
- [ ] **Step 4:** Test → PASS; `flutter test` całego rdzenia → PASS.
- [ ] **Step 5: Commit** `feat(core): read other components' documents read-only`

### Task 3: Rdzeń — most widgetów (snapshot, prośby, losowanie)

**Files:**
- Create: `sagittarix_core/lib/src/widgets/widget_bridge.dart`, `sagittarix_core/lib/widget_bridge.dart` (export)
- Test: `sagittarix_core/test/widget_bridge_test.dart`

**Interfaces:**
- Consumes: `readSagittarixDocument`, `sagittarixDataVersion` (Task 2), `SubStatus` (`dom/sub_status.dart`).
- Produces:
  - `T? pickWeighted<T>(List<T> items, double Function(T) weight, {bool Function(T)? avoid, Random? random})`: logika obecnego `_pickPhrase` (pomija `avoid` tylko przy >1 elemencie; puste → `null`).
  - `class WidgetPhrase { String id; String text; double weight; }` + `toJson`/`fromJson`.
  - `class WidgetSnapshot { String app; String exe; int accent; bool neutral; Map<String,Object?> status; WidgetPhrase? phrase; List<WidgetPhrase> phrases; int lastRequestId; DateTime at; SubStatus get subStatus; bool isRunning(DateTime now) /* at < 75 s temu */; }` + `toJson`/`fromJson` (brakujące pola → wartości domyślne, nigdy wyjątek).
  - `const widgetSnapshotKey = 'widget_snapshot'`.
  - `enum WidgetRequestKind { reroll, panic, focus }`; `class WidgetRequest { int id /* microsecondsSinceEpoch */; String app; WidgetRequestKind kind; String? phraseId; }` + JSON.
  - `Future<WidgetSnapshot?> readWidgetSnapshot(String app)`.
  - `Future<List<WidgetRequest>> pendingWidgetRequests(String app, int lastHandled)`: czyta `widgets`/`requests`, filtruje po `app` i `id > lastHandled`, po kolei.
  - `List<WidgetRequest> requestsToApply(List<WidgetRequest> pending, DateTime now)`: zostawia **ostatni** `reroll`, ostatni `focus`, `panic` tylko młodszy niż 10 s; kolejność według `id`.
  - `class WidgetRequestWatcher { WidgetRequestWatcher({required String app, required int Function() lastHandled, required Future<void> Function(WidgetRequest) onRequest, required Future<void> Function() heartbeat}); void start(); void stop(); }`: co 1 s sprawdza `sagittarixDataVersion()`, przy zmianie czyta prośby i woła `onRequest` dla `requestsToApply`; co 30 s woła `heartbeat`.

- [ ] **Step 1: Testy:**
  - `pickWeighted avoids current when possible` (2 elementy, `avoid` jednego, seed → zawsze drugi); `single item is returned even if avoided`; `empty → null`.
  - `snapshot from older app parses with defaults`: `WidgetSnapshot.fromJson({'app':'puppy'})` → `phrases.isEmpty`, `lastRequestId == 0`, `subStatus.level` bez wyjątku.
  - `isRunning`: `at = now − 74 s` → true, `now − 76 s` → false.
  - `only newest reroll is applied`: 3× reroll → 1 (ostatni).
  - `stale panic is dropped`: panic `now − 11 s` → pominięty; `now − 2 s` → zostaje.
  - `pending filters by app and lastHandled`.
- [ ] **Step 2:** `flutter test test/widget_bridge_test.dart` → FAIL.
- [ ] **Step 3:** Implementacja.
- [ ] **Step 4:** Test → PASS.
- [ ] **Step 5: Commit** `feat(core): widget bridge (snapshots, requests, weighted pick)`

### Task 4: puppy i kitty — snapshot, prośby, wspólne losowanie

Te same zmiany w `SagittPuppy/lib/main.dart` i `SagittKitty/lib/main.dart` (pliki są niemal identyczne).

**Files:**
- Modify: `SagittPuppy/lib/main.dart`, `SagittKitty/lib/main.dart`
- Test: `SagittPuppy/test/widget_bridge_app_test.dart`, `SagittKitty/test/widget_bridge_app_test.dart`

**Interfaces:**
- Consumes: wszystko z Task 3.
- Produces: w komponencie aplikacji klucz `widget_snapshot`, w którym:
  - `status` = `_domStatus()`, `phrase` = `_currentPhrase(data, now)`,
  - `phrases` = `_eligiblePhrases(data, now)` (banner),
  - `accent` = `data.accentColor`, `neutral` = `data.neutralMode`,
  - `exe` = `Platform.resolvedExecutable`, `lastRequestId`, `at`.

- [ ] **Step 1: Testy** (wzorem `test/app_smoke_test.dart`):
  - `buildWidgetSnapshot` z danymi z 3 frazami (jedna wyłączona) → `phrases.length == 2`, `phrase.id == currentPhraseId`.
  - `applyWidgetRequest(reroll, phraseId: X)`: X kwalifikuje się → `currentPhraseId == X`; X nie kwalifikuje się → wylosowana inna kwalifikująca się.
- [ ] **Step 2:** Testy → FAIL.
- [ ] **Step 3:** Implementacja:
  - `_pickPhrase` deleguje do `pickWeighted`.
  - Top-level `WidgetSnapshot buildWidgetSnapshot(LocalAppData data, DateTime now, int lastRequestId)`.
  - Stan główny publikuje snapshot przy starcie, po każdym `_save` i w `heartbeat`.
  - `WidgetRequestWatcher` startuje w `initState` stanu głównego:
    - `reroll` → `_save(copyWith(currentPhraseId: …))` z walidacją,
    - `panic` → `_doPanic()`,
    - `focus` → `windowManager.show()` + `focus()`.
  - `lastRequestId` w pamięci, publikowany w snapshocie.
- [ ] **Step 4:** Testy → PASS; `flutter test` w obu aplikacjach → PASS.
- [ ] **Step 5: Commit** `feat(puppy,kitty): publish widget snapshot and handle widget requests`

### Task 5: Siatka i układ (czysta logika)

**Files:**
- Create: `SagittWidgets/lib/grid.dart`, `SagittWidgets/lib/layout_store.dart`
- Test: `SagittWidgets/test/grid_test.dart`

**Interfaces:**
- Produces:
  - `enum WidgetKind { phrase, progress, tasks, domLink, slideshow, panic, timer }` z `int get cols`, `int get rows` (rozmiary z Global Constraints).
  - `class Placement { WidgetKind kind; int col; int row; Rect rectIn(GridSpec g); bool overlaps(Placement o); }`.
  - `class GridSpec { Size cell; int cols; int rows; static GridSpec fromArea(Rect workArea, Size cell); }`.
  - `Placement snap(GridSpec g, WidgetKind kind, Offset topLeft)`: najbliższe pole, przycięte do siatki.
  - `Placement? nearestFree(GridSpec g, Placement want, List<Placement> others)`: najbliższe wolne pole (odległość w polach), `null` przy pełnej siatce.
  - `List<Placement> reflow(GridSpec g, List<Placement> saved)`: przycina do siatki i rozsuwa kolizje (po kolei, pierwszy zostaje).
  - `LayoutStore`: `Future<List<Placement>> load()` / `save(List<Placement>)`, `bool neutral`, `String source` (`'puppy'|'kitty'`); trzymane w komponencie `widgets` (`openSagittarixComponent('widgets', name: 'SagittWidgets', version: 1)`), klucz `layout`. Domyślny układ jak na makiecie pulpitu.
  - `rectIn` = `col*cell.w + 4, row*cell.h + 4, cols*cell.w − 8, rows*cell.h − 8`.

- [ ] **Step 1: Testy:**
  - `snap rounds to nearest cell`: pole 76×76, `Offset(10*76+31, 6*76+22)` → (10, 6).
  - `snap clamps inside grid`: 4×2 upuszczony na ostatniej kolumnie → `col == cols − 4`.
  - `nearestFree skips occupied`: (10,6) zajęte przez 2×2 → wynik nie nachodzi na nie i jest najbliższy.
  - `reflow after smaller screen` (Review Focus 4): układ z siatki 20×12 na 14×9 → wszystkie w siatce, bez kolizji.
  - `rectIn applies 4 px margin`.
- [ ] **Step 2:** `cd SagittWidgets && flutter test test/grid_test.dart` → FAIL.
- [ ] **Step 3:** Implementacja.
- [ ] **Step 4:** Test → PASS.
- [ ] **Step 5: Commit** `feat(widgets): icon grid, snapping and layout store`

### Task 6: Dane ekosystemu

**Files:**
- Create: `SagittWidgets/lib/data/ecosystem.dart`
- Test: `SagittWidgets/test/ecosystem_test.dart`

**Interfaces:**
- Consumes: Task 2, Task 3, `SharedCollections.list`, `SubStatus.fromJson`.
- Produces:
  - `class EcosystemState { WidgetSnapshot? app; SubStatus? dom /* z 'dom'/'link' → last_status */; DateTime? domAt; List<SharedMediaItem> slides; String? pendingPhraseText; }`.
  - `class Ecosystem extends ValueNotifier<EcosystemState> { Ecosystem(LayoutStore store); void start(); Future<void> reroll(); Future<void> panic(); Future<void> open(String app); }`:
    - odpytuje `sagittarixDataVersion()` co 2 s i przeładowuje przy zmianie,
    - `reroll` losuje `pickWeighted(app.phrases, avoid: bieżąca)`, dopisuje `WidgetRequest` do `widgets`/`requests` (lista przycięta do 50 najnowszych) i ustawia `pendingPhraseText`, dopóki `app.lastRequestId < id`,
    - `open` przy `isRunning` wysyła `focus`, w przeciwnym razie `Process.start(exe, [], mode: ProcessStartMode.detached)`,
    - `panic` wysyła `panic`.

- [ ] **Step 1: Testy** (baza tymczasowa, snapshot zapisany przez `openSagittarixComponent('puppy')` w teście):
  - `reroll writes a request and shows pending phrase until handled`,
  - `open sends focus when app is running and never starts a process` (wstrzyknięty `processStarter`, który ma nie zostać wywołany),
  - `no database → empty state` (Review Focus 5).
- [ ] **Step 2:** Testy → FAIL. **Step 3:** Implementacja. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(widgets): ecosystem data and requests`

### Task 7: Rdzeń — wspólne cząsteczki

**Files:**
- Modify: `sagittarix_core/lib/src/ui/sagittarix_effects.dart`
- Test: `sagittarix_core/test/kit_test.dart` (dopisz)

**Interfaces:**
- Produces: `class SparkleField extends StatefulWidget { SparkleField({required Color accent, int count = 8, int seed = 0, bool enabled = true}) }`, czyli te same kropki co w `_BackdropPainter` (unoszą się, migoczą, cykl 40 s, ~30 kl./s). `_BackdropPainter` korzysta z tej samej funkcji rysującej `paintSparkles(Canvas, Size, double t, Color accent, List dots, double strength)`, bez zmiany wyglądu.

- [ ] **Step 1: Test** `SparkleField paints nothing when disabled or motion off` (pump, `sagittarixMotion = false` → brak aktywnego tickera).
- [ ] **Step 2:** FAIL → **Step 3:** implementacja → **Step 4:** PASS + cały `flutter test` rdzenia.
- [ ] **Step 5: Commit** `feat(core): reusable SparkleField`

### Task 8: Widoki 7 widgetów

**Files:**
- Create: `SagittWidgets/lib/ui/widget_shell.dart`, `SagittWidgets/lib/ui/widgets/{phrase,progress,tasks,dom_link,slideshow,panic,timer}.dart`
- Test: `SagittWidgets/test/widgets_test.dart`

**Interfaces:**
- Consumes: `EcosystemState`, `Ecosystem`, `SparkleField`, `NeonTitle`, `NeonPulse`, `FrostedPanel`, `accentLight`.
- Produces:
  - `WidgetShell({required WidgetKind kind, required Color accent, required bool neutral, required bool motion, required Widget child})`,
  - `Widget buildWidget(WidgetKind kind, EcosystemState s, Ecosystem e, {required bool neutral, required bool motion})`.

Wygląd 1:1 z Figmą (strona „Widgety”, warianty Full/Neutral). Teksty:
- **Phrase:** pełny = tekst frazy; neutralny = `Hidden · hover to reveal` (najechanie pokazuje frazę). Przycisk `Reroll`.
- **Progress:** `Lv N`, `xp / xpForNext XP` (neutralny `NN%`), `N-day streak` (neutralny `N d`).
- **Tasks:** zadania wg punktu 4 z doprecyzowań; neutralny: `done / goal`, `done today`, `Next · HH:mm`; klik → `open(app)`.
- **Dom link:** `puppy · connected` jeśli `domAt` < 2 min, inaczej `last seen HH:mm`; neutralny `Connected`; przyciski → `open('dom')`.
- **Slideshow:** crossfade co 8 s, neutralny zakryty ikoną eye-off.
- **Panic:** `STOP` z `NeonPulse`.
- **Timer:** sesja z `SubStatus.session` lub zadanie z `task`, pierścień ubywa; bez sesji widget pokazuje `No timer`.
- **Ruch** wg panelu „Motion spec”, sterowany `motion`.

- [ ] **Step 1: Testy (widget tests):**
  - `neutral phrase hides text` (brak tekstu frazy, jest `Hidden · hover to reveal`),
  - `panic looks the same in both modes` (ten sam tekst `STOP` i kolor `0xFFFF6B81`),
  - `missing data shows empty states` (`EcosystemState()` → każdy widget buduje się bez wyjątku),
  - `reroll button calls ecosystem.reroll`.
- [ ] **Step 2:** FAIL → **Step 3:** implementacja → **Step 4:** PASS.
- [ ] **Step 5:** Ręcznie porównaj zrzut (`flutter run`) z Figmą.
- [ ] **Step 6: Commit** `feat(widgets): seven widget views`

### Task 9: Pulpit — rozmieszczenie, przeciąganie, region, ruch

**Files:**
- Create: `SagittWidgets/lib/ui/desktop_canvas.dart`, `SagittWidgets/lib/win/motion_gate.dart`
- Modify: `SagittWidgets/lib/main.dart`
- Test: `SagittWidgets/test/desktop_canvas_test.dart`

**Interfaces:**
- Consumes: Task 1, 5, 6, 8.
- Produces:
  - `DesktopCanvas({required GridSpec grid, required LayoutStore store, required Ecosystem eco, required ValueListenable<bool> motion})`,
  - `MotionGate extends ValueNotifier<bool>` (co 5 s: `sagittarixMotion`, `SPI_GETCLIENTAREAANIMATION`, okno pełnoekranowe na pierwszym planie przez `SHQueryUserNotificationState`, bateria przez `GetSystemPowerStatus`).

Zachowanie:
- `Stack` widgetów w `rectIn`.
- **Przeciąganie:**
  - region = cały ekran, siatka z przerywanych pól wokół kursora, docelowe pole w akcencie z poświatą, podpowiedź `C × R · snap to icon grid`,
  - po puszczeniu: `snap`, a przy kolizji `nearestFree`; skok spring 200 ms; `store.save`; region z powrotem do prostokątów widgetów,
  - Esc przerywa i wraca widget na miejsce.
- Po starcie i po `explorerRestarted`: `attachToDesktop`, `reflow`, `setRegion`.

- [ ] **Step 1: Testy:**
  - `drop snaps and saves` (symulowany drag → `store.save` z nowym `col/row`),
  - `drop on occupied cell moves to nearest free`,
  - `escape cancels drag`.
- [ ] **Step 2:** FAIL → **Step 3:** implementacja → **Step 4:** PASS.
- [ ] **Step 5: Weryfikacja ręczna:**
  - przeciąganie wszystkich 7 widgetów, kliknięcia obok trafiają w pulpit,
  - CPU w Menedżerze zadań przy bezczynności < 2%, a przy grze pełnoekranowej animacje stoją.
- [ ] **Step 6: Commit** `feat(widgets): desktop canvas with snapping and motion gate`

### Task 10: Zasobnik, skrót, autostart, wydanie

**Files:**
- Create: `SagittWidgets/lib/tray.dart`
- Modify: `SagittWidgets/lib/main.dart`, `build_releases.ps1`, `README.md` (tabela aplikacji), `SagittWidgets/README.md`
- Test: ręcznie

**Interfaces:**
- Consumes: `LayoutStore`, `DesktopCanvas`.
- Produces: menu zasobnika `Neutral mode` (przełącznik) · `Hide all  Ctrl+Alt+H` · `Source: puppy / kitty` · `Start with Windows` · `Reset layout` · `Quit`; globalny skrót Ctrl+Alt+H ukrywa i pokazuje wszystko (region `[]` + `hide()`).

- [ ] **Step 1:** Implementacja menu, skrótu (`hotkey_manager`) i autostartu (`launch_at_startup`).
- [ ] **Step 2: Weryfikacja ręczna:**
  - każda pozycja menu działa, skrót działa także z innej aplikacji,
  - przełączenie neutral zmienia wszystkie widgety,
  - `neutral_mode` włączony w puppy wymusza tryb neutralny.
- [ ] **Step 3:** Dodaj SagittWidgets do `build_releases.ps1` tak samo jak pozostałe aplikacje Windows; build release przechodzi.
- [ ] **Step 4: Weryfikacja end-to-end:**
  - puppy otwarte: Reroll w widgecie zmienia frazę w aplikacji w ≤ 2 s; Panic działa jak przycisk panic w aplikacji,
  - puppy zamknięte: Reroll pokazuje nową frazę, a po starcie puppy ma tę samą,
  - Open przy działającej aplikacji nie otwiera drugiej kopii.
- [ ] **Step 5: Commit** `feat(widgets): tray, hotkey, autostart and release build`
