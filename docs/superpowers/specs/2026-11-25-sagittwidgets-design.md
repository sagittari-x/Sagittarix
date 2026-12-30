# SagittWidgets — projekt

Data: 2026-11-25 · Status: do akceptacji · Makiety: Figma „SagittWidgets — prototypy” (zaakceptowane 2026-11-25)

## Po co

Stan ekosystemu Sagittarix ma być widoczny na pulpicie Windows bez otwierania aplikacji: postępy i zadania, szybka reakcja (także po stronie Doma), aktualna fraza z możliwością przelosowania i po prostu klimat pulpitu. Widgety mają wyglądać jak Sagittarix, wyróżniać się na pulpicie i — czego brakuje w Rainmeterze — przyciągać się do siatki ikon pulpitu, a nie przesuwać dowolnie.

## Cele

- 7 widgetów z makiet: Phrase 4×2, Progress 2×2, Tasks 3×3, Dom link 3×2, Slideshow 2×3, Panic 1×1, Timer 2×1 (rozmiary w polach siatki ikon).
- Każdy w trybie pełnym i neutralnym; skrót klawiszowy „ukryj wszystko”.
- Przeciąganie z przyciąganiem do siatki ikon; pozycje zapamiętane.
- Styl z `sagittarix_core`: akcent wybrany w aplikacji (`sagittarixAccent`), Dom = `domAccent`, Panic = `#FF6B81`, szkło `FrostedPanel`, `NeonTitle`, `NeonPulse`, cząsteczki jak w `SagittarixBackdrop`.
- Reroll frazy działa zarówno przy otwartej, jak i zamkniętej aplikacji, bez gubienia danych.

## Poza zakresem

- Maskotka 3D — osobna aplikacja w innej technologii, później.
- Android (widgety ekranu głównego) — później; ten projekt to Windows.
- Edytor wyglądu widgetów, własne skórki, widgety firm trzecich.
- Velvet (makieta, brak danych).

## Czego nie wolno zepsuć (anty-cele)

- Widget nigdy nie nadpisuje danych aplikacji: puppy/kitty trzymają cały stan w pamięci i zapisują go w całości, więc bezpośredni zapis widgetu przy otwartej aplikacji zostałby nadpisany albo by ją nadpisał.
- Panic/safeword działa tą samą ścieżką co w aplikacji i zawsze wygrywa — w trybie neutralnym też jest widoczny.
- Brak dosadnych treści w trybie neutralnym (fraza ukryta, zadania jako liczby, slajd zakryty, ikona „Notes”).
- Nie zjada baterii ani procesora: animacje stają, gdy nie mają sensu.

## Ograniczenia

- Jedna baza `%APPDATA%\Sagittarix\sagittarix.db` (SQLite WAL); dane aplikacji to dokumenty klucz/wartość komponentów (`puppy`, `kitty`, `dom`, `browser`) przez `openSagittarixComponent`.
- Zasada repo: każda aplikacja pisze tylko do swoich danych; tabele `sagittarix_*` zmienia tylko rdzeń.
- Flutter + `sagittarix_core` (ścieżką `../sagittarix_core`), `window_manager` już w rdzeniu.

## Podejścia

| Podejście | Za | Przeciw |
|---|---|---|
| **A. Jedno okno Flutter na cały pulpit, przycięte do kształtu widgetów** (wybrane) | Jeden silnik Flutter (~80–120 MB łącznie), jedna pętla animacji, siatka i przyciąganie liczone w jednym miejscu, przeciąganie między polami bez przenoszenia okien | Trzeba ręcznie przycinać okno do prostokątów widgetów (`SetWindowRgn`), żeby kliknięcia obok trafiały w pulpit |
| B. Osobne okno na każdy widget (`desktop_multi_window`) | Naturalne przeciąganie okien | Każde okno to osobny silnik Flutter: 7 widgetów ≈ 7× pamięć; synchronizacja stanu między silnikami |
| C. Rainmeter / natywne WinUI | Najlżejsze | Drugi raz cały motyw i logika bazy poza rdzeniem; autor wybrał Fluttera na `sagittarix_core` |

Autor zostawił wybór technologii mnie; biorę **A** — najwydajniejsze w Flutterze i najprostsze dla przyciągania do siatki.

## Projekt

### Aplikacja

Nowy folder `SagittWidgets/` (Flutter, Windows), zależny od `../sagittarix_core`, jak pozostałe aplikacje. Dochodzi zależność `win32` (FFI do kilku funkcji WinAPI — bez pisania C++).

### Okno

- Jedno okno bez ramki, przezroczyste, na cały obszar roboczy monitora głównego, bez ikony na pasku zadań.
- Trzymane na samym spodzie (nad tapetą, pod innymi oknami) i odporne na Win+D — przypięte do warstwy pulpitu tak jak Rainmeter („On Desktop”).
- Region okna = suma prostokątów widgetów (`SetWindowRgn`), aktualizowany po każdej zmianie układu; poza widgetami kliknięcia trafiają w pulpit i ikony.
- Na czas przeciągania region obejmuje cały ekran, żeby rysować siatkę.

### Siatka

- Rozmiar pola czytany z systemu: odstępy ikon pulpitu (`SystemParametersInfo` / `IconSpacing`, `IconVerticalSpacing`) × skalowanie DPI; przy 100% to zwykle ~76 px.
- Widget zajmuje `n × pole` minus 4 px marginesu z każdej strony.
- Przeciąganie: siatka pojawia się wokół kursora, docelowe pole świeci, po puszczeniu widget wskakuje (spring 200 ms). Pole zajęte → wskakuje w najbliższe wolne.
- Zapis pozycji w polach (kolumna, wiersz), nie w pikselach — po zmianie DPI układ zostaje.

### Dane

- Odczyt: widgety otwierają komponenty `puppy`/`kitty`/`dom`/`browser` tylko do odczytu i odświeżają się, gdy baza się zmieni (tani sprawdzian `PRAGMA data_version` co ~2 s).
- Którą aplikację pokazać: widget sam wykrywa, które komponenty mają dane; przy puppy i kitty naraz — wybór w menu widgetu.
- Własne ustawienia (układ, tryb, wybrane źródła) w nowym komponencie `widgets`.

### Akcje (zapis)

> Doprecyzowane przy planowaniu (szczegóły w planie, sekcja „Doprecyzowania projektu”):
> - widget nigdy nie zapisuje `current_phrase_id` sam. Losuje frazę i wysyła prośbę z wybranym id, a aplikacja stosuje ją od razu albo przy starcie.
> - „Otwórz aplikację” przy działającej aplikacji = prośba `focus`, bo aplikacje nie mają blokady drugiej instancji.
> - przyciski Doma na razie tylko otwierają Sagitt.Dom.
> - stare prośby `panic` (> 10 s) są pomijane.
>
> Opis poniżej jest pierwotny.

- **Reroll frazy:** widget zapisuje prośbę w swoim komponencie `widgets` (`request: reroll_phrase, app: puppy, id, czas`).
  - Aplikacja otwarta → ona wykonuje prośbę zwykłą ścieżką (`_pickPhrase` z pominięciem bieżącej) i zapisuje stan jak zawsze.
  - Aplikacja zamknięta → widget losuje sam tą samą funkcją przeniesioną do rdzenia i zapisuje `current_phrase_id`.
  - „Otwarta” = aplikacja odświeża w bazie znacznik obecności co kilka sekund.
  - Wymaga małych zmian w puppy i kitty: znacznik obecności, obsługa prośby, wspólna funkcja losowania w rdzeniu.
- **Zadania, slajdy, „Open puppy”:** otwierają aplikację na właściwym miejscu (argument uruchomienia); widget nie zapisuje.
- **Dom (check-in, rozkaz, trans):** przez ten sam outbox poleceń co Sagitt.Dom (`dom_commands` w rdzeniu).
- **Panic:** ta sama ścieżka co przycisk panic w aplikacji suba; nie przechodzi przez kolejkę próśb.

### Wygląd i ruch

Jak w Figmie: szkło `FrostedPanel` + biała ramka 10% + poświata akcentu w trybie pełnym; `NeonTitle` dla liczb i frazy; główny przycisk wypełniony akcentem z `NeonPulse`. Ruch zgodnie z panelem „Motion spec”: cząsteczki, hover, crossfade frazy z rozbłyskiem, pasek XP, pierścień timera, crossfade slajdów, przyciąganie.

Animacje stoją, gdy: `sagittarixMotion` wyłączone, system ma ograniczone animacje, na pierwszym planie jest aplikacja pełnoekranowa lub gra, laptop na baterii, tryb neutralny (bez cząsteczek i poświaty). Cząsteczki odświeżane w niższym tempie (~30 kl./s).

### Tryb neutralny i ukrywanie

- Przełącznik w menu zasobnika i skrót globalny „ukryj wszystko” (domyślnie Ctrl+Alt+H, do zmiany).
- Neutralny: treści jak w makietach; Panic bez zmian.

### Uruchamianie

Ikona w zasobniku (tryb, ukryj, układ, zamknij); opcja autostartu z Windows.

## Zostawione budowniczemu

- Dokładna technika przypięcia do warstwy pulpitu (WorkerW/Progman) i odporność na Win+D, restart Explorera, wiele monitorów (na start: monitor główny).
- Kolejność ładowania i obsługa braku bazy (pusty stan widgetu z linkiem do aplikacji).
- Testy: logika siatki i przyciągania, kolejka próśb i losowanie frazy — testy jednostkowe; okno — ręcznie.
