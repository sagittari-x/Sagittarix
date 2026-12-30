# SagittWidgets: baza, moduły i panel opcji — projekt

Data: 2026-12-30 · Status: zaakceptowany 2026-12-30 · Rozszerza: `2026-11-25-sagittwidgets-design.md`

## Po co

Autor chce skupić się na widgetach: aplikacja ma być tylko bazą, a każdy widget modułem, który można dodać i usunąć. Z menu ikony przy zegarze ma się otwierać szerszy panel, w którym łatwo zmienia się ustawienia. Do tego nowe widgety w tonie trenera/właściciela, przydatne także wtedy, gdy Puppy i Kitty nie ma na komputerze.

## Cele

- Baza nie zna żadnego konkretnego widgetu. Nowy widget = jeden plik i jeden wpis na liście modułów.
- Panel opcji: dodawanie i usuwanie widgetów, ustawienia każdego z nich, ustawienia ogólne.
- Sześć nowych modułów działających samodzielnie: Edge, Permission, Denial, Inspection, Mantra, Spiral.
- STOP zawsze pod ręką, także bez widgetu Stop i bez Puppy/Kitty.

## Poza zakresem

- Widgety pobierane osobno, od innych autorów, własne skórki.
- Dwa egzemplarze tego samego widgetu.
- Lock, Verdict i Marks (wymagają Puppy lub Kitty): następny etap.
- Zmiany w Puppy, Kitty, Dom i Browser.

## Czego nie wolno zepsuć

- Obecny układ po aktualizacji zostaje. **Uwaga:** wersja 1.0.0 zapisuje układ dopiero po pierwszym przeciągnięciu, więc istniejąca instalacja może nie mieć żadnego zapisu. Taka instalacja dostaje siedem obecnych widgetów, a nie pusty pulpit.
- Widget nadal niczego nie zapisuje w danych innych aplikacji.
- STOP zawsze wygrywa i nigdy nic nie kosztuje.
- W trybie neutralnym nie ma dosadnych treści.

## Podejścia

**Moduły**

| Podejście | Za | Przeciw |
|---|---|---|
| **A. Wszystkie moduły w jednym programie, włączane w panelu** (moja propozycja) | Jeden proces, wspólne dane i animacje, mały instalator | Nowy widget wymaga nowej wersji programu |
| B. Każdy widget osobno instalowany | Prawdziwa niezależność | Flutter nie dograje kodu do gotowego programu, więc każdy widget byłby osobnym procesem (obecny zajmuje ok. 150 MB) |

**Panel**

| Podejście | Za | Przeciw |
|---|---|---|
| **A. Panel w tym samym oknie, które na ten czas wychodzi na wierzch i przyjmuje klawiaturę** (moja propozycja) | Jedna kopia ustawień, zmiany widać od razu na widgetach | Póki panel jest otwarty, widgety też są nad innymi oknami |
| B. Osobny proces z ustawieniami | Zwykłe okno Windows | Każdy proces trzyma ustawienia w pamięci i zapisuje całość, więc nadpisywałyby się nawzajem |
| C. Rozbudowane menu przy zegarze | Najmniej pracy | Nie zmieści suwaków, list ani tekstów; autor chce szerszego panelu |

## Projekt

### Baza

Okno pulpitu, siatka i przeciąganie, menu przy zegarze, panel, tryb neutralny, ukrywanie, odczyt danych aplikacji, STOP.

### Moduł

Opisuje siebie: identyfikator, nazwa, jedno zdanie opisu, ikona, rozmiar w polach, czego potrzebuje (nic / Puppy lub Kitty / Dom / Browser), kolor, lista ustawień i wygląd. Identyfikatory siedmiu obecnych widgetów zostają takie jak w zapisanych układach.

- Dodany moduł trafia na najbliższe wolne miejsce. Gdy miejsca brak, panel mówi to wprost i nic nie zmienia.
- Usunięty moduł przestaje działać w tle. Jego ustawienia i liczniki zostają.
- Świeża instalacja zaczyna od pustego pulpitu z otwartym panelem.

### Menu przy zegarze

`Settings…` · `STOP` · `Neutral mode` · `Hide all` · `Quit`. Źródło danych, autostart i układanie przechodzą do panelu. Prawy przycisk na widgecie: `Settings…` i `Remove`.

### Panel opcji

Szkic układu zatwierdzany razem z tym dokumentem; wygląd jak w innych aplikacjach Sagittarix (ciemne szkło, akcent).

- **Widgets:** po lewej lista modułów z przełącznikiem i rozmiarem, po prawej ustawienia wybranego. Ta lista zastępuje osobną galerię.
- **General:** autostart, tryb neutralny, animacje, skrót ukrywania (do zmiany), źródło danych (Puppy/Kitty), `Tidy up the layout` (układa dodane widgety od nowa, niczego nie dodaje ani nie usuwa).
- Zmiany działają od razu, bez przycisku „Zapisz”. Panel można przesuwać; zamyka go X lub Esc. Po zamknięciu okno wraca pod inne okna i oddaje klawiaturę.
- STOP jest też w panelu.

### Nowe moduły

| Moduł | Działanie | Ustawienia (domyślnie) |
|---|---|---|
| Edge 3×2 | Na zmianę „go” i „hands off” w losowych odstępach. Przycisk „I'm on the edge” zalicza krawędź i wymusza przerwę. Po czasie lub po celu koniec. | długość 5–60 min (20), go do 90 s (60), przerwa od 10 s (20), cel 1–15 (5) |
| Permission 2×2 | Pytanie „May I cum?” i losowa odpowiedź: nie / najpierw krawędzie / zmarnuj / tak. „Nie” blokuje pytanie. | szansa na „tak” 0–100% (10), blokada 1–12 h (4) |
| Denial 2×2 | Dni od ostatniego orgazmu i rekord. Przyznanie się wymaga potwierdzenia i zeruje licznik. | brak |
| Inspection 2×2 | Wezwanie o losowej porze, potwierdzenie na czas. Liczy zaliczone i przegapione, bez kar. | godziny (18–23), wezwań dziennie 1–6 (3), czas 20–180 s (60), teksty |
| Mantra 3×2 | Przytrzymaj i powtórz na głos; licznik do kompletu. | powtórzeń 5–100 (20), przytrzymanie 2–10 s (3), teksty |
| Spiral 3×3 | Spirala ze zdaniami w środku. Przy pierwszym włączeniu ostrzeżenie o migotaniu, jak w transie w rdzeniu. | tempo 1–10 (4), koniec po 5–60 min (15), teksty |

- Teksty wbudowane są po angielsku, dosadne, w tonie właściciela. Własne listy edytuje się w panelu.
- Tryb neutralny: nazwy i treści zakryte, Inspection milczy.
- Wezwanie Inspection pokazuje się nad innymi oknami, ale nie zabiera klawiatury. Na początku widać tylko „You're being called”; polecenie pojawia się po `Report`.
- Inspection milczy także przy pełnym ekranie i ukrytych widgetach. Przegapione wtedy wezwania się nie liczą.
- Ukrycie widgetów wstrzymuje Edge, Mantrę i Spiral.
- Przy wyłączonych animacjach spirala stoi, a zdania nadal się zmieniają.

### STOP

Zatrzymuje na miejscu Edge, Mantrę i Spiral, wycisza Inspection do końca dnia (i co najmniej na 12 godzin, bo północ bywa za chwilę) i wysyła `panic` do Puppy/Kitty, gdy jest skąd. Działa z widgetu, menu i panelu. Niczego nie zeruje i nie zalicza jako porażki.

## Zostawione budowniczemu

- Jak rozpoznać istniejącą instalację 1.0.0 bez zapisanego układu.
- Technika wyniesienia okna na wierzch i oddania klawiatury po zamknięciu panelu.
- Podział na pliki i testy: lista modułów, zachowanie układu po aktualizacji, dodawanie i usuwanie, logika czasu i losowania, STOP.

## Sprawdzenie i wydanie

Testy lokalnie. Program buduje GitHub Actions, bo na komputerze autora nie ma narzędzi do budowania. Panel, klawiaturę i kolejność okien trzeba sprawdzić na zbudowanej wersji. Wydanie: `widgets-v1.1.0`.
