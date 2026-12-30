# SagittWidgets

Widgety Sagittarix na pulpicie Windows. Aplikacja jest bazą, a każdy widget modułem, który dodaje się i usuwa w panelu opcji. Projekt: `../docs/superpowers/specs/2026-11-25-sagittwidgets-design.md` i `../docs/superpowers/specs/2026-12-30-sagittwidgets-modules-design.md`.

## Obsługa

- Widgety leżą na siatce ikon pulpitu. Przeciągnij widget: pojawia się siatka, a po puszczeniu widget wskakuje na najbliższe wolne pole. Esc przerywa.
- Menu ikony przy zegarze: `Settings…`, `STOP`, `Neutral mode`, `Hide all` (też Ctrl+Alt+H z dowolnej aplikacji), `Quit`.
- Panel opcji (`Settings…` albo prawy przycisk na widgecie): dodawanie i usuwanie widgetów, ustawienia każdego z nich, autostart, animacje, skrót ukrywania, źródło danych, układanie od nowa. Zmiany działają od razu; panel zamyka X lub Esc.
- STOP zatrzymuje Edge, Mantrę i Spiral, wycisza Inspection do końca dnia (co najmniej 12 godzin) i wysyła `panic` do puppy/kitty. Niczego nie zeruje.
- Tryb neutralny włącza się też sam, gdy w puppy/kitty jest włączony `neutral_mode`.
- Widget niczego nie zapisuje w danych innych aplikacji: zostawia prośby (`reroll`, `panic`, `focus`) w swoim komponencie `widgets`, a aplikacje je odbierają.
- Animacje stoją przy wyłączonym ruchu w systemie, przy aplikacji pełnoekranowej i na baterii.

## Nowy moduł

Jeden plik w `lib/modules/` z opisem `WidgetModule` (identyfikator, nazwa, rozmiar w polach, ustawienia, wygląd) i jeden wpis w `lib/modules/all.dart`. Panel sam pokaże jego ustawienia. Własne dane moduł trzyma w `ModuleData` (klucz `module:<id>`). To, co działa samo przez jakiś czas, dziedziczy po `RunningState`: czeka przy ukrytych widgetach i kończy się na STOP. Identyfikatora nie zmieniaj, bo jest w zapisanych układach.

Instalator: `powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1`.

## Desktop layer

Jedno okno Flutter na obszarze roboczym monitora głównego (`lib/win/desktop_window.dart`):

- na czas panelu opcji staje się zwykłym oknem z klawiaturą, a na czas wezwania Inspection jest nad innymi oknami, ale bez klawiatury (`WindowLayer`),
- bez ramki, przezroczyste (`window_manager`), `WS_EX_TOOLWINDOW` (bez paska zadań) i `WS_EX_NOACTIVATE` (klik nie wyciąga go nad inne okna),
- właścicielem okna jest `Progman`, dzięki czemu Win+D go nie chowa,
- `SetWindowRgn` przycina okno do prostokątów widgetów, więc kliknięcia obok trafiają w pulpit,
- po restarcie Eksploratora (stary `Progman` znika) okno jest podpinane ponownie.

Sprawdzone 2026-11-25 (Windows 11, 100%): okno leży pod innymi oknami, przetrwało Win+D (`Shell.Application.ToggleDesktop`), alfa i zaokrąglenia działają, siatka ikon zgłoszona przez system: 110×80 px.
Do sprawdzenia ręcznie: restart Eksploratora, skalowanie 150%.
