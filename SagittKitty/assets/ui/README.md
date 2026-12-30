# Grafiki interfejsu

Aplikacja ma dwa wbudowane zestawy grafik, przełączane w Slut Settings →
Appearance → Artwork:

- `places/` — puste wnętrza z rekwizytami (buduar, kasyno, biblioteka
  akademii…), domyślny,
- `objects/` — przedmioty z bliska (neonowe serce, ruletka, puchar…).

Na żadnej grafice nie ma postaci, tylko przedmioty i miejsca. To te same
grafiki co w sagitt.puppy (`SagittPuppy/assets/ui`): `card_denial` to
puppy'owe `card_chastity`, a trofea Kitty biorą najbliższe tematem trofea
Puppy (denial ← chastity, dares ← public, explore ← anal,
pleasure ← oral, edge ← extreme, power ← pegging, sensual ← cuckold,
tease ← prostate).

Plik wrzucony bezpośrednio do `assets/ui/` (np. `assets/ui/hero.png`) ma
pierwszeństwo przed oboma zestawami — tak podmienisz pojedynczą grafikę.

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
| `card_academy.*` | karta „Kitten Academy” | 16:10 |
| `card_denial.*` | karta „Denial log” | 16:10 |
| `card_progress.*` | karta „Progress & counters” | 16:10 |
| `sidebar_mascot.*` | grafika w menu bocznym (szeroki ekran) | 1.6:1 (np. 640×400) |

Grafiki są przycinane do proporcji pola (`BoxFit.cover`), więc ważny motyw
trzymaj blisko środka. Po dodaniu pliku zrestartuj aplikację (hot reload nie
odświeża listy zasobów).
