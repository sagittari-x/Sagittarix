# Grafiki interfejsu

Aplikacja ma trzy wbudowane zestawy grafik, przełączane w Slut Settings →
Appearance → Artwork:

- `places/` — lokacje (buduar, kasyno, biblioteka akademii…), domyślny,
- `objects/` — przedmioty (neonowe serce, ruletka, puchar…),
- `sluts/` — szczupły, wyraźnie dorosły sissy od stóp do głowy w czarnym,
  błyszczącym lateksie (bez skóry i twarzy), z różową bielizną, korkami i
  klatką noszonymi na lateksie
  (`tool/generate_ui_art.py`). Ma też własne trofea z zabawkami w
  `sluts/trophies/`; brakujące kategorie biorą grafikę z `trophies/`.

Plik wrzucony bezpośrednio do `assets/ui/` (np. `assets/ui/hero.png`) ma
pierwszeństwo przed wszystkimi zestawami — tak podmienisz pojedynczą grafikę.

Wrzuć tutaj grafiki (np. z ComfyUI), a aplikacja pokaże je automatycznie
zamiast pasiastych pól zastępczych. Nazwa pliku decyduje, gdzie trafi grafika.
Obsługiwane rozszerzenia: `.webp`, `.png`, `.jpg`, `.jpeg` (małymi literami).
Jeśli istnieje kilka wersji, wygrywa kolejność: webp → png → jpg → jpeg.

| Plik | Miejsce | Proporcje |
|---|---|---|
| `hero.*` | duża karta na ekranie głównym | 16:9 (np. 1600×900) |
| `card_tasks.*` | karta „Task roulette” | 16:10 (np. 960×600) |
| `card_phrases.*` | karta „Dirty Talk” | 16:10 |
| `card_trophies.*` | karta „Slut Trophies” | 16:10 |
| `card_academy.*` | karta „Sissy Academy” | 16:10 |
| `card_chastity.*` | karta „Chastity log” | 16:10 |
| `card_progress.*` | karta „Progress & counters” | 16:10 |
| `sidebar_mascot.*` | grafika w menu bocznym (szeroki ekran) | 1.6:1 (np. 640×400) |

Grafiki są przycinane do proporcji pola (`BoxFit.cover`), więc ważny motyw
trzymaj blisko środka. Po dodaniu pliku zrestartuj aplikację (hot reload nie
odświeża listy zasobów).
