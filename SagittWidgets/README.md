# SagittWidgets

Widgety Sagittarix na pulpicie Windows (projekt: `../docs/superpowers/specs/2026-11-25-sagittwidgets-design.md`).

## Obsługa

- Widgety leżą na siatce ikon pulpitu. Przeciągnij widget: pojawia się siatka, a po puszczeniu widget wskakuje na najbliższe wolne pole. Esc przerywa.
- Menu w zasobniku: `Neutral mode`, `Hide all` (też Ctrl+Alt+H z dowolnej aplikacji), `Source: puppy / kitty`, `Start with Windows`, `Reset layout`, `Quit`.
- Tryb neutralny włącza się też sam, gdy w puppy/kitty jest włączony `neutral_mode`.
- Widget niczego nie zapisuje w danych innych aplikacji: zostawia prośby (`reroll`, `panic`, `focus`) w swoim komponencie `widgets`, a aplikacje je odbierają.
- Animacje stoją przy wyłączonym ruchu w systemie, przy aplikacji pełnoekranowej i na baterii.

Instalator: `powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1`.

## Desktop layer

Jedno okno Flutter na obszarze roboczym monitora głównego (`lib/win/desktop_window.dart`):

- bez ramki, przezroczyste (`window_manager`), `WS_EX_TOOLWINDOW` (bez paska zadań) i `WS_EX_NOACTIVATE` (klik nie wyciąga go nad inne okna),
- właścicielem okna jest `Progman`, dzięki czemu Win+D go nie chowa,
- `SetWindowRgn` przycina okno do prostokątów widgetów, więc kliknięcia obok trafiają w pulpit,
- po restarcie Eksploratora (stary `Progman` znika) okno jest podpinane ponownie.

Sprawdzone 2026-11-25 (Windows 11, 100%): okno leży pod innymi oknami, przetrwało Win+D (`Shell.Application.ToggleDesktop`), alfa i zaokrąglenia działają, siatka ikon zgłoszona przez system: 110×80 px.
Do sprawdzenia ręcznie: restart Eksploratora, skalowanie 150%.
