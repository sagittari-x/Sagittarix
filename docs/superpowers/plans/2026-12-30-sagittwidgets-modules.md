# SagittWidgets: moduły i panel opcji — plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** SagittWidgets jako baza bez wiedzy o konkretnych widgetach, z modułami dodawanymi w panelu opcji, sześcioma nowymi modułami i STOP w bazie.

**Architecture:** Każdy widget to jeden plik w `lib/modules/` z opisem `WidgetModule`; `lib/modules/all.dart` to jedyna lista. `LayoutController` trzyma, co leży na pulpicie. Panel rysuje to samo okno, które na ten czas zmienia warstwę (`WindowLayer`). Usługi bazy (STOP, ukrycie, pełny ekran, wezwanie) moduły dostają przez `WidgetsHost`.

**Tech Stack:** Flutter 3.47.7, `sagittarix_core`, `window_manager`, `tray_manager`, `hotkey_manager`, dart:ffi. Bez nowych zależności.

**Spec:** `docs/superpowers/specs/2026-12-30-sagittwidgets-modules-design.md`

## Global Constraints

- Teksty UI po angielsku, komentarze w kodzie po angielsku.
- Identyfikatory siedmiu obecnych modułów bez zmian: `phrase`, `progress`, `tasks`, `domLink`, `slideshow`, `panic`, `timer`. Nowe: `edge`, `permission`, `denial`, `inspection`, `mantra`, `spiral`.
- Widget nie pisze w danych innych aplikacji. Ustawienia i liczniki modułu: klucz `module:<id>` w komponencie `widgets`.
- STOP nic nie zeruje i nie liczy jako porażki.
- Tryb neutralny: bez dosadnych treści.
- Okno panelu nie może mieć wyskakujących list ani dialogów poza swoim prostokątem: region okna je obetnie.
- Testy na tymczasowej bazie; prawdziwej aplikacji nie uruchamiać na danych z `%APPDATA%\Sagittarix`.

## Review Focus

1. Zero widgetów na pulpicie → okno nie może zasłonić całego pulpitu (dziś pusta lista znaczy „całe okno”). Test w Task 2.
2. Aktualizacja z 1.0.0 bez zapisanego układu → siedem widgetów. Test w Task 1.
3. Powrót komputera z uśpienia → zaległe wezwanie Inspection nie odpala się godziny później. Test w Task 5.
4. Zmniejszenie ekranu → widget bez miejsca nie znika z listy dodanych. Test w Task 1.
5. Wezwanie Inspection pod innymi oknami → musi być widać, ale bez zabierania klawiatury i bez dosadnej treści na wierzchu. Test w Task 5, okno w Task 6.

## Pliki

| Plik | Rola |
|---|---|
| `lib/modules/module.dart` | `WidgetModule`, `ModuleNeed`, `NumberSetting`, `TextsSetting`, `ModuleData`, `ModuleContext`, `WidgetsHost` |
| `lib/modules/all.dart` | lista modułów, układ z 1.0 |
| `lib/modules/<id>.dart` | po jednym module (obecne przeniesione z `lib/ui/widgets/`) |
| `lib/layout_controller.dart` | dodane widgety: add / remove / place / tidy |
| `lib/ui/desktop.dart` | canvas + panel + wezwanie; suma regionów |
| `lib/ui/settings_panel.dart` | panel opcji |
| `lib/win/autostart.dart` | wpis autostartu (z `tray.dart`) |

### Task 1: Moduły, zapis i układ

**Interfaces — Produces:**
- `class WidgetModule { String id, name, about; IconData icon; int cols, rows; ModuleNeed need; Color? color; bool alwaysFull; List<ModuleSetting> settings; Widget Function(ModuleContext) build; }`
- `ModuleData.number(NumberSetting) → int`, `.texts(TextsSetting) → List<String>`, `operator [](String)`, `put(String, Object?)`
- `LayoutStore extends ChangeNotifier`: `module(String id) → ModuleData`, `fromV1`, `motion`, `hideKey`, `stoppedAt`
- `LayoutController(LayoutStore, GridSpec)`: `placements`, `isAdded(id)`, `add(WidgetModule) → bool`, `remove(id)`, `place(Placement)`, `tidy()`, `set grid`
- rdzeń: `Future<int?> sagittarixComponentVersion(String id)`

- [ ] Testy (`test/layout_controller_test.dart`): unikalne id; 1.0.0 bez układu → 7 widgetów; świeża instalacja → 0; nieznany id w zapisie pominięty; `add` bez miejsca → `false` i nic nie zmienia; `remove` zostawia `module:<id>`; mniejszy ekran i powrót → widget wraca; `tidy` nie zmienia zbioru widgetów.
- [ ] Implementacja, przeniesienie siedmiu widgetów, stare testy na nowe nazwy, `flutter test` zielone, commit.

### Task 2: Region, STOP, menu

**Interfaces — Produces:** `Desktop` woła `onRegion(List<Rect>? rects)`: `null` = całe okno, pusta lista = nic. `WidgetsHost.stop()`, `stopped` (Listenable), `hidden`, `quiet()`, `summon(String?)`.

- [ ] Testy: pusty pulpit → `[]`, nie `null`; przeciąganie → `null`; `stop()` wysyła `panic`, zapisuje `stoppedAt`, powiadamia moduły.
- [ ] Menu: `Settings…`, `STOP`, `Neutral mode`, `Hide all`, `Quit`. Prawy przycisk na widgecie pokazuje na nim `Settings` i `Remove`. Commit.

### Task 3: Panel

- [ ] Testy: przełącznik dodaje i usuwa; brak miejsca → komunikat `No room on the desktop`; suwak zapisuje; teksty: puste → domyślne; Esc i X zamykają; `Tidy up the layout`; region = widgety + panel.
- [ ] Ustawienia obecnych modułów z zatwierdzonego szkicu: Phrase rozmiar tekstu 12–28 (19), Today wiersze 3–8 (5), Slideshow co 4–60 s (8). Commit.

### Task 4: Edge, Permission, Denial, Mantra, Spiral

- [ ] Testy logiki: Edge (zakresy odcinków, krawędź wymusza przerwę, cel i czas kończą, pauza przy ukryciu, STOP), Permission (0% nigdy „tak”, 100% zawsze, blokada przetrwa restart), Denial (dni kalendarzowe, rekord), Mantra (za krótkie przytrzymanie się nie liczy, STOP nie zeruje), Spiral (ostrzeżenie raz, koniec po czasie, bez animacji zdania się zmieniają).
- [ ] Każdy moduł w obu trybach i bez danych bez wyjątku (istniejący test obejmie nowe). Commit.

### Task 5: Inspection

- [ ] Testy: liczba i zakres pór, okno przez północ, ten sam plan po restarcie, stara pora (> 60 s) pominięta, cisza w trybie neutralnym / przy ukryciu / pełnym ekranie / po STOP, na wierzchu najpierw samo wezwanie, treść po kliknięciu, „Done” i brak odpowiedzi liczone. Commit.

### Task 6: Okno na zbudowanej wersji

- [ ] Wersja 1.1.0 w `pubspec.yaml`. Tymczasowa gałąź z workflow: prawdziwy program na runnerze Windows, prawdziwa mysz i klawiatura. Sprawdzić: świeży start otwiera panel; pisanie w panelu; Esc oddaje klawiaturę poprzedniemu oknu; widgety wracają na spód; Win+D; wezwanie na wierzchu bez zabrania klawiatury; aktualizacja 1.0.0 → 1.1.0.

### Task 7: Wydanie

- [ ] Tag `widgets-v1.1.0`, opis wydania, publikacja po sprawdzeniu, sprzątnięcie gałęzi testowej.
