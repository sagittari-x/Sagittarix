<div align="center">

<img src="SagittDom/assets/art/hero.webp" alt="Sagittarix" width="100%">

# Sagittarix

**Prywatny ekosystem aplikacji dla dorosłych (18+), zbudowany we Flutterze.**
Pięć aplikacji w jednym neonowym stylu, jeden wspólny pakiet `sagittarix_core`
i jedna lokalna baza danych. Wszystko zostaje na Twoich urządzeniach.

`Flutter` · `Dart` · `SQLite` · `Windows` · `Android` · `web`

</div>

> [!WARNING]
> Treści w tych aplikacjach są wyłącznie dla dorosłych: dosadne, wulgarne i seksualne.
> Instalatory nie są publikowane. Wiek odbiorcy sprawdzany jest osobiście przed
> przekazaniem instalatora.

---

## Spis treści

- [Aplikacje w skrócie](#aplikacje-w-skrócie)
- [Architektura](#architektura)
- [sagitt.puppy](#sagittpuppy)
- [sagitt.kitty](#sagittkitty)
- [Sagitt.Dom](#sagittdom)
- [SagittBrowser](#sagittbrowser)
- [Sagitt.Velvet](#sagittvelvet)
- [sagittarix_core](#sagittarix_core)
- [Budowanie](#budowanie)
- [Dokumenty projektu](#dokumenty-projektu)

---

## Aplikacje w skrócie

| | Aplikacja | Folder | Czym jest | Platformy | Stan |
|---|---|---|---|---|---|
| 🐶 | **sagitt.puppy** | [`SagittPuppy/`](SagittPuppy) | Trener zadań, postępów i treningu z XP, trofeami i sterowaniem zabawkami | Windows, Android, web | działa |
| 🐱 | **sagitt.kitty** | [`SagittKitty/`](SagittKitty) | Ten sam silnik w wersji dla kobiet, z własną treścią | Windows, Android, web | działa |
| ⛓️ | **Sagitt.Dom** | [`SagittDom/`](SagittDom) | Aplikacja Doma: podgląd i kontrola huba suba w sieci lokalnej | Android, Windows | działa (do testu na urządzeniach) |
| 🪟 | **SagittWidgets** | [`SagittWidgets/`](SagittWidgets) | Widgety Sagittarix na pulpicie jako moduły dodawane w panelu opcji: Edge, Permission, Denial, Inspection, Mantra, Spiral, fraza, postęp, zadania, link Doma, slajdy, Stop, timer; przyciągane do siatki ikon | Windows | działa (do testu ręcznego) |
| 🔎 | **SagittBrowser** | [`SagittBrowser/`](SagittBrowser) | Przeglądarka serwisów booru z folderami, obserwowanymi tagami i synchronizacją | Windows, Android, web | działa |
| 💜 | **Sagitt.Velvet** | [`SagittVelvet/`](SagittVelvet) | Portal niezobowiązujących, dyskretnych znajomości | web, Android | makieta na danych demo |
| 🧩 | **sagittarix_core** | [`sagittarix_core/`](sagittarix_core) | Wspólny pakiet: baza, motyw, synchronizacja, zabawki | — | biblioteka |

---

## Architektura

<p align="center"><img src="docs/img/ecosystem.svg" alt="Architektura ekosystemu Sagittarix" width="100%"></p>

Każda aplikacja zależy od lokalnego pakietu `sagittarix_core` (ścieżką `../sagittarix_core`),
więc zmiana w rdzeniu trafia do wszystkich aplikacji przy następnym buildzie.

- **Jedna baza.** Na Windows wszystkie aplikacje otwierają `%APPDATA%\Sagittarix\sagittarix.db`
  (SQLite w trybie WAL). Każda pisze tylko do swoich tabel (`puppy_*`, `kitty_*`, `browser_*`),
  a tabele `sagittarix_*` zmienia wyłącznie rdzeń.
- **Wspólny wygląd.** Ciemne szkło, jeden neonowy akcent do wyboru, okno bez ramki na desktopie.
- **Lokalnie i prywatnie.** Brak chmury. Synchronizacja między urządzeniami idzie tylko przez
  sieć lokalną i jest szyfrowana (AES-GCM).

<p align="center"><img src="docs/img/sharing.svg" alt="Wymiana danych między aplikacjami" width="100%"></p>

Aplikacje mogą się dzielić danymi wyłącznie przez udokumentowane kontrakty z rdzenia:
folder ulubionych z SagittBrowser staje się źródłem Library w sagitt.puppy i sagitt.kitty, Dom
rozmawia z hubem suba tylko przez kanały roli `dom`, a Velvet
może (za zgodą) udostępnić kartę profilu. Na Androidzie, gdzie aplikacje nie widzą
swoich plików, wymiana idzie przez `ContentProvider`, który odpowiada tylko aplikacjom
podpisanym tym samym kluczem.

---

## sagitt.puppy

*Dawniej „Good Boy”.* Prywatny towarzysz zadań, postępów i treningu dla dorosłych. Losuje
zadania z Twojej biblioteki, odlicza czas, nagradza XP i monetami, karze za pominięcia,
prowadzi sesje chastity z keyholderem i steruje zabawkami.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/puppy-dashboard.jpg" alt="sagitt.puppy – Dashboard"><br><sub><b>Dashboard</b> – aktywne zadanie z odliczaniem, frazy, statystyki i karty sekcji</sub></td>
<td width="50%"><img src="docs/screenshots/puppy-tasks.jpg" alt="sagitt.puppy – Tasks & Rewards"><br><sub><b>Tasks & Rewards</b> – biblioteka 222 zadań startowych z filtrami i importem JSON</sub></td>
</tr>
<tr>
<td><img src="docs/screenshots/puppy-academy.jpg" alt="sagitt.puppy – Sissy Academy"><br><sub><b>Sissy Academy</b> – tryby treningu, kursy i import postępów</sub></td>
<td><img src="docs/screenshots/puppy-chastity.jpg" alt="sagitt.puppy – Chastity Sessions"><br><sub><b>Chastity Sessions</b> – dziennik sesji z XP i trybem keyholdera</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/screenshots/puppy-wizard.jpg" alt="sagitt.puppy – kreator" width="60%"><br><sub><b>Kreator powitalny</b> – profil Hard/Extreme i pakiety startowe</sub></td>
</tr>
</table>

**Sekcje**

- **Dashboard** – poziom, aktywne zadanie z odliczaniem lub losowanie, baner fraz, kafelki
  statystyk, dzienne wyzwania i liczniki.
- **Tasks & Rewards** – biblioteka zadań (intensywność, poziom, XP, waga, cooldown, limit
  dzienny, czas, kara), harmonogramy, dowody wykonania, łańcuchy zadań, Dirty Talk, nagrody,
  kary i sklep za monety.
- **Progress & Counters** – XP, poziomy, cele, serie, wykresy 12-tygodniowe i mapa aktywności.
- **Slut Trophies** – 113 trofeów: kamienie milowe odblokowywane automatycznie i katalog osobisty.
- **Sissy Academy** – Keep the Beat, Hold Challenge, Reach the Count, Edging, Mantra, Trance; kursy
  z JSON i import zapisu Sissy Academy.
- **Library** – pionowy feed Twoich filmów i zdjęć w stylu TikToka, z funscriptem. Źródła to foldery,
  serwery WebDAV (NAS, komputer; „Add server”) i foldery z innych aplikacji. Hasło do serwera zostaje
  na urządzeniu: nie trafia do kopii zapasowej ani synchronizacji.
- **Chastity Sessions** – sesje z trybem, plugiem i strojem; keyholder z ukrytym czasem,
  kołem fortuny i karami.
- **Devices** – Lovense Remote i Intiface Central: limity mocy, własne wzorce, osobne silniki,
  STOP ALL.

**Bezpieczeństwo:** PIN lub biometria, na Androidzie opcjonalnie neutralna ikona „Notes”, klawisz paniki `Ctrl+Shift+Space` (zatrzymuje zabawki,
film i lektora), komendy Lovense wygasają same po 3 s, emergency release bez utraty XP i z ekranem
aftercare, codzienne kopie zapasowe. Na Androidzie dane nie trafiają do kopii Google, a podgląd
aplikacji na liście ostatnich jest ukryty.

Szczegóły: [`SagittPuppy/README.md`](SagittPuppy/README.md)

---

## sagitt.kitty

Ten sam silnik co sagitt.puppy, z treścią przebudowaną dla dorosłych kobiet: upokorzenie,
publiczne wyzwania, kary, anal, oral, denial, bondage i kitten play, od łagodnych po ekstremalne.
Dane są całkowicie oddzielne od puppy.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/kitty-dashboard.jpg" alt="sagitt.kitty – Dashboard"><br><sub><b>Dashboard</b> – aktywne zadanie, frazy i karty sekcji</sub></td>
<td width="50%"><img src="docs/screenshots/kitty-academy.jpg" alt="sagitt.kitty – Kitten Academy"><br><sub><b>Kitten Academy</b> – treningi (z Pelvic Flow), własne cele i kursy</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/screenshots/kitty-trophies.jpg" alt="sagitt.kitty – Slut Trophies" width="60%"><br><sub><b>Slut Trophies</b> – 115 trofeów, kamienie milowe AUTO</sub></td>
</tr>
</table>

**Czym różni się od puppy**

- **Denial Sessions** zamiast chastity: czas, opcjonalny gadżet, strój i zasady keyholdera
  (ukryty czas zwolnienia, koło dnia, PIN, jeden oddech dziennie).
- **Kitten Academy** z trybami Pelvic Flow i Trance, własnymi celami z terminem i karą oraz linkami
  do OMGYES, Dipsea i Quinn.
- Liczniki **Slipped** i **Needy**.
- Pakiety startowe: 326 zadań, 106 fraz, 30 nagród, 28 kar i 11 kursów.
- Safeword kończy sesję keyholdera w każdej chwili; każda sesja kończy się przypomnieniem
  o aftercare.

Szczegóły: [`SagittKitty/README.md`](SagittKitty/README.md)

---

## Sagitt.Dom

Aplikacja osoby dominującej. Paruje się z hubem **jednego** suba (sagitt.puppy albo sagitt.kitty)
w sieci lokalnej, pokazuje, co sub robi, i pozwala przejąć kontrolę.

<p align="center"><img src="docs/img/dom-link.svg" alt="Połączenie Sagitt.Dom z hubem suba" width="100%"></p>

<table>
<tr>
<td width="33%"><img src="SagittDom/assets/art/card_session.webp" alt="Lock & keys"><br><sub><b>Lock & keys</b></sub></td>
<td width="33%"><img src="SagittDom/assets/art/card_orders.webp" alt="Orders"><br><sub><b>Orders</b></sub></td>
<td width="33%"><img src="SagittDom/assets/art/card_toy.webp" alt="Toy"><br><sub><b>Toy</b></sub></td>
</tr>
</table>

**Sekcje**

- **Overview**:
  - poziom, XP, seria i postęp dnia;
  - karta profilu suba;
  - bieżący rozkaz i sesja z prawdziwym końcem (nawet gdy sub ma go ukrytego);
  - błagania suba z przyciskami Allow / Deny;
  - „Say it to them”, czyli krótkie zdanie od Doma na ekran suba.
- **Lock & keys**:
  - zdalny keyholder: dodaj lub odejmij czas z powodem, ukryj timer, zatwierdź lub odrzuć prośbę o wcześniejsze zwolnienie;
  - „Lock them up”, czyli zamknięcie suba z własnymi ustawieniami.
- **Orders**:
  - zadania z biblioteki suba, od razu albo do kolejki;
  - „Show me”, czyli żądanie zdjęcia albo filmu (do minuty);
  - „Watch this”, czyli film z Library suba do obejrzenia;
  - „Send them under”, czyli sesja Trance u suba z mantrą, którą sub musi potem wpisać; Dom widzi trafność.
- **Discipline**:
  - kary i nagrody z list suba;
  - stałe zasady, które aplikacja suba egzekwuje sama, także gdy Dom nie patrzy;
  - dzienny cel i profil Hard/Extreme.
- **Toy**: sterowanie zabawką suba na żywo, ręcznie albo wzorem, nigdy powyżej jego limitu.
- **Suggestions**: nowe zadania, kary i nagrody, które sub musi zatwierdzić.
- **Rituals & plans**:
  - polecenia na godzinę, jednorazowo albo codziennie; wykonuje je aplikacja suba, także gdy Dom jest wyłączony;
  - rytuały, czyli kilka poleceń pod jedną nazwą;
  - check-in w trakcie sesji.
- **History** i **Connection**:
  - pełna historia obu stron z filtrami i zdjęciami dowodowymi;
  - parowanie i kolejka niewysłanych poleceń.

**Stan:**
- Etapy D1–D3 są zrobione (szczegóły w [`PLAN.md`](PLAN.md)).
- Sub włącza Doma w ustawieniach Puppy/Kitty („Give my Dom control”) i widzi na pulpicie kartę Doma: sugestie, błaganie, zasady i log.
- Polecenia docierają do suba także poza aplikacją. Na Androidzie hub działa w tle, gdy Dom ma dostęp.
- Safeword, emergency release i panic suba zawsze wygrywają, a Dom dodaje najwyżej 12 h dziennie. Dom dostaje o nich natychmiastowy alert, a safeword odwołuje też jego plany.
- Poza domem Dom łączy się przez Tailscale albo WireGuard (opis w [`SagittDom/README.md`](SagittDom/README.md)).
- Bez sparowanego suba Dom działa na danych demo.

Szczegóły: [`SagittDom/README.md`](SagittDom/README.md)

---

## SagittBrowser

Przeglądarka serwisów booru (Rule34.xxx, Danbooru, Gelbooru, Safebooru i własne źródła)
z ulubionymi, folderami i obserwowanymi tagami.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/browser-browse.jpg" alt="SagittBrowser – Browse"><br><sub><b>Browse</b> – wyszukiwanie po tagach i ocenach (tu bez klucza API)</sub></td>
<td width="50%"><img src="docs/screenshots/browser-following.jpg" alt="SagittBrowser – Following"><br><sub><b>Following</b> – obserwowane tagi i foldery z licznikiem nowości</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/screenshots/browser-settings.jpg" alt="SagittBrowser – Settings" width="60%"><br><sub><b>Settings</b> – wygląd, liczba postów na stronę i źródła</sub></td>
</tr>
</table>

- **Browse**:
  - wyszukiwanie po tagach, filtry ocen, sortowanie i stronicowanie;
  - zapisane wyszukiwania, pule (silnik Danbooru), „More like this”;
  - historia obejrzanych i „Hide seen”, zaznaczanie wielu postów;
  - podgląd zdjęć i filmów z pokazem slajdów i ustawieniami wideo.
- **Following** – obserwowane tagi i foldery-feedy łączące kilka tagów, z powiadomieniami
  o nowych postach (na Androidzie przez WorkManager, bez stałego powiadomienia).
- **Favorites**:
  - ulubione w folderach, wykrywanie tego samego pliku zapisanego dwa razy (MD5);
  - folder można oznaczyć „Keep offline” albo udostępnić jako źródło Library w sagitt.puppy i sagitt.kitty.
- **Settings** – akcent, rozmiar miniatur, źródła z kluczami API, czarna lista (na serwisach
  Gelbooru idzie do zapytania), eksport i import biblioteki.
- **Dane** – biblioteka leży we wspólnej bazie Sagittarix (komponent `browser`); klucze API
  w bezpiecznym magazynie systemu. Ulubione, foldery, tagi, czarna lista, źródła i klucze jadą
  razem z synchronizacją sagitt.puppy.
- **Twarda granica** – treści seksualizujące dzieci (loli, shota i pokrewne) są zawsze
  odfiltrowane: w wynikach, ulubionych, obserwowanych, folderach dla Library i w synchronizacji.
  Tego filtra nie da się wyłączyć.

---

## Sagitt.Velvet

Portal dla dorosłych szukających niezobowiązujących, dyskretnych znajomości. Obecnie to
dopracowana makieta: fikcyjne osoby, neonowe grafiki bez twarzy zamiast zdjęć i timery,
które grają drugą stronę rozmowy. Nic nie jest nigdzie wysyłane.

<table>
<tr>
<td width="50%"><img src="docs/screenshots/velvet-welcome.jpg" alt="Sagitt.Velvet – ekran powitalny"><br><sub><b>Powitanie</b></sub></td>
<td width="50%"><img src="docs/screenshots/velvet-discover.jpg" alt="Sagitt.Velvet – Discover"><br><sub><b>Discover</b> – karty osób szukających tego samego dziś wieczorem</sub></td>
</tr>
<tr>
<td><img src="docs/screenshots/velvet-profile.jpg" alt="Sagitt.Velvet – profil"><br><sub><b>Profil</b> – o mnie, czego szukam, dostępność, preferencje</sub></td>
<td><img src="docs/screenshots/velvet-messages.jpg" alt="Sagitt.Velvet – wiadomości"><br><sub><b>Messages</b> – rozmowy z potwierdzeniami odczytu</sub></td>
</tr>
</table>

- Sekcje: Discover, Nearby, Online, Meetups, Messages, Favorites, My profile, Settings.
- UI rozmawia tylko z interfejsem `VelvetRepository`; backend dodaje się, implementując tę klasę.
- Dane portalu nie trafiają do wspólnej bazy Sagittarix (poza kartą profilu udostępnianą za zgodą).

> [!IMPORTANT]
> Przed wpuszczeniem prawdziwych ludzi potrzebne są: konta i reguły dostępu po stronie serwera,
> weryfikacja wieku, zgłaszanie i moderacja, obsługa RODO oraz przybliżona lokalizacja.
> Szczegóły w [`SagittVelvet/README.md`](SagittVelvet/README.md).

---

## sagittarix_core

Wspólny kod całego ekosystemu. Zasada: jeśli druga aplikacja też by tego chciała, to trafia tutaj.

| Moduł | Zawartość |
|---|---|
| `store/` | Wspólna baza SQLite, rejestracja komponentów, `localStorage` na web, most Androida |
| `ui/` | `SagittarixColors`, motyw, efekty szkła i neonu, okno bez ramki, karta profilu, klocki UI, heatmapa aktywności |
| `shared/` | `SharedCollections`, `SharedProfiles`, `SyncDocuments` |
| `sync/` | Synchronizacja LAN: scalanie trójstronne, parowanie kodem, szyfrowanie, `SyncService`, panel ustawień |
| `toys/` | Lovense, Intiface (Buttplug v3), funscript, `ToySafety` i panele zabawek |
| `library/`, `reminders/` | Wspólny feed mediów i przypomnienia |
| `dom/` | Połączenie z Sagitt.Dom: `SubStatus`, `DomCommand`, `DomInbox`, `DomLink`, panele suba |
| `android/` | Plugin: `HubKeepAliveService` (hub w tle), `SharedCollectionsProvider`, ukrywanie podglądu |

Szczegóły: [`sagittarix_core/README.md`](sagittarix_core/README.md)

---

## Budowanie

Wymagany Flutter z Dart SDK `^3.13.5`. Każdą aplikację buduje się z jej folderu:

```bash
cd SagittPuppy
flutter pub get
flutter run -d windows
```

```bash
flutter analyze
flutter test
```

To samo dla wszystkich sześciu pakietów robi CI na GitHubie (`.github/workflows/ci.yml`, Windows).

Instalator Windows (wszystkie aplikacje poza Velvet; wymaga Inno Setup 6):

```bash
powershell -ExecutionPolicy Bypass -File tool/build_installer.ps1
```

Wszystkie aplikacje poza Velvet można zbudować i umieścić w `Releases` jednym uruchomieniem
pliku `Build-Releases.bat` z katalogu głównego. Skrypt pobiera wersje z `pubspec.yaml`,
tworzy instalatory Windows i APK (SagittWidgets tylko instalator), po czym przenosi je do `Releases`. Nazwy mają postać
`<folder aplikacji>Setup-<wersja>.exe` i `<folder aplikacji>-<wersja>.apk`, np. `SagittDomSetup-0.1.0.exe`.
Wymaga Fluttera, Inno Setup 6 oraz Android SDK z zaakceptowanymi licencjami.

Gotowe pliki leżą w wydaniach (GitHub Releases) tego prywatnego repozytorium, osobno dla każdej aplikacji.
Nowe wydanie robi GitHub Actions (`.github/workflows/release.yml`): wypchnięcie taga z wersją z `pubspec.yaml`,
np. `puppy-v0.3.0`, buduje aplikację i wrzuca pliki do szkicu wydania. Po sprawdzeniu szkic trzeba opublikować ręcznie.

Buildy release na Androida dla wszystkich aplikacji muszą być podpisane jednym kluczem,
inaczej aplikacje nie wymienią się kolekcjami.

> [!NOTE]
> Wersje web sagitt.puppy i sagitt.kitty obecnie się nie kompilują przez 64-bitowe literały
> w `sagittarix_core/lib/src/library/library.dart` (linie 947 i 950). Zrzuty powyżej powstały z kopii z tymczasową
> łatką. Sagitt.Dom nie ma jeszcze skonfigurowanej platformy web.

---

## Dokumenty projektu

| Plik | Zawartość |
|---|---|
| [`PLAN.md`](PLAN.md) | Stan w liczbach, najważniejsze kroki, decyzje dla autora, plan każdej aplikacji |
| [`docs/ANALIZA.md`](docs/ANALIZA.md) | Analiza stanu projektu z listą błędów P0–P3 |
| [`SagittPuppy/PLAN.md`](SagittPuppy/PLAN.md) | Plan sagitt.puppy z historią rund G i H |
| [`SagittKitty/RESEARCH.md`](SagittKitty/RESEARCH.md) | Uzasadnienie wyborów treści w sagitt.kitty |

**Stan na 2026-11-23:** ok. 80 tys. linii Dart w sześciu pakietach, ok. 290 testów, brak cykli
importów. Prace z 19–20 listopada (Sagitt.Dom, prywatność, CI, nowy Browser) są na gałęzi
`sagittarix-shared-heatmap` i czekają na scalenie do `main`. Szczegóły w [`PLAN.md`](PLAN.md).

Graf kodu do analizy (graphify) buduje się lokalnie do `graphify-out/` poleceniem
`graphify update .` i nie trafia do repozytorium.

<sub>Zrzuty ekranu: wersje web na świeżych danych, listopad 2026. SagittBrowser pokazany bez
połączenia z serwisami booru.</sub>
