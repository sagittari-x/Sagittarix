# Sagittarix: plan kolejnych wdrożeń

Stan na 2026-11-23. Pełna analiza: kod, historia gita i graf kodu z graphify (`graphify-out/`, zbudowany z commitu `baaa9ba`).
Lista błędów P0–P3 jest w `docs/ANALIZA.md`, plan samego sagitt.puppy z rundami G i H w `SagittPuppy/PLAN.md`.

> **⏸ Wstrzymane od 2026-11-25:** dalsze zmiany w sagitt.puppy, sagitt.kitty, Sagitt.Dom i SagittBrowser. Ich otwarte plany (K1, B, W, reszta P1-6 i P1-14, decyzje z sekcji 3) są do wdrożenia w przyszłości. Bez zmian zostają Velvet i sam rdzeń poza tymi planami.

## 1. Stan w liczbach

| Pakiet | Wersja | Kod w `lib/` | Testy (pliki / przypadki) | Stan |
|---|---|---|---|---|
| `sagittarix_core` | 1.0.0 | 11 311 linii, 36 plików | 15 / 73 | biblioteka |
| sagitt.puppy | 0.3.0+3 | 21 581 linii, 6 plików (`main.dart` 18 831) | 4 / 14 | działa |
| sagitt.kitty | 0.1.0+1 | 21 195 linii, 5 plików (`main.dart` 18 848) | 6 / 24 | działa |
| Sagitt.Dom | 0.1.0+1 | 4 749 linii, 16 plików | 2 / 8 | D1–D3 gotowe, bez testu na urządzeniach |
| SagittBrowser | 1.0.0+1 | 12 976 linii, 35 plików | 24 / 125 | działa |
| Sagitt.Velvet | 0.1.0+1 | 7 708 linii, 23 pliki | 7 / 42 | makieta na danych demo |

- Przypadki testowe policzone wyszukiwaniem `test(` i `testWidgets(`, więc liczby są przybliżone. Testów nie uruchamiałem lokalnie, pilnuje ich CI (`.github/workflows/ci.yml`: analyze i testy sześciu pakietów na Windows).
- Graf kodu: 7 912 węzłów, 10 538 krawędzi, 319 społeczności, **brak cykli importów**. Największe społeczności to nadal dwa pliki `main.dart`, co potwierdza, że głównym długiem jest monolit Puppy/Kitty.
- Wydzielanie do rdzenia działa: `main.dart` puppy spadł z 22 182 do 18 831 linii, a kitty z 21 670 do 18 848. Oba pliki różnią się dziś w ok. 2 100 liniach (`diff`), czyli nadal są w ~90% wspólne.

## 2. Najważniejsze teraz

1. **Scalić gałąź `sagittarix-shared-heatmap` do `main`.** Ma ponad 60 commitów, których nie ma w `main`: cały Sagitt.Dom D1–D3, P0-1, P0-5, P0-6, P0-9, CI, Browser 2026-11-20 i Velvet U-8. Nowe funkcje z sekcji N i szybkie poprawki z 2026-11-23 też są na tej gałęzi.
2. **Test na urządzeniach.** Nic z poniższego nie było uruchomione na sprzęcie:
   - Kotlin: `HubKeepAliveService` (hub w tle), ukrywanie podglądu na liście ostatnich, WorkManager w Browserze;
   - parowanie Doma telefon ↔ komputer w obie strony, firewall Windows przy pierwszym hubie, hub na telefonie suba;
   - polecenia Doma, zabawka na żywo, zdjęcia dowodowe;
   - Browser: migracja do wspólnej bazy, autoodtwarzanie, `order:` na Danbooru bez konta;
   - wideo, eksport do folderu i synchronizacja kluczy między dwoma urządzeniami (z etapu 0).
3. **Szybkie błędy** (szczegóły w `docs/ANALIZA.md`):
   - ☑ **P1-7** (2026-11-23): `SyncService` sprawdza wynik `apply()`. Hub po nieudanym zapisie odpowiada 500, a urządzenie zgłasza błąd i nie przesuwa bazy, więc następna synchronizacja próbuje ponownie. Test w `sagittarix_core/test/sync_service_test.dart`;
   - ☑ **P1-5** (2026-11-23): przypomnienie o końcu blokady (Puppy) i odmowy (Kitty) w trybie neutralnym brzmi „Your timer has ended.”. Teksty w samej aplikacji bez zmian;
   - ☑ **P1-2** (2026-11-23): przy wyłączonych animacjach kreator Puppy/Kitty i feed Library przechodzą `jumpToPage`;
   - ☑ **Web Puppy/Kitty** (2026-11-23): hash miniatur w `library.dart` nie ma już 64-bitowych literałów, a wynik na Androidzie i Windows jest identyczny. Build web niesprawdzony, bo mogą być inne blokery;
   - **P1-10** (`SagittVelvet/lib/widgets/profile_card.dart:208`) i **P2-8** (`SagittVelvet/lib/data/demo_seed.dart:686`) są nadal otwarte.
4. ◐ **P1-6, neutralny znacznik w sieci** (2026-11-24). Huby ogłaszają się jako `LSYNC-A` (Puppy) i `LSYNC-B` (Kitty), `/hello` podaje `lan-sync`. Nowy hub nie odpowiada na `GOODBOY` / `SAGITTKITTY`, ale klienci (Dom i telefony) wciąż o nie pytają (`legacyDiscoveryTags`, `SubHubKind.legacyTag`), więc znajdują starsze huby. Starszy klient nie znajdzie nowego huba, adres trzeba wpisać ręcznie. Otwarte: odpowiadać tylko w trybie parowania. Stare znaczniki można usunąć, gdy żadne urządzenie nie będzie miało starej wersji.

## 3. Decyzje dla autora

Te punkty zmieniają istniejące działanie albo treść, więc czekają na decyzję:

- **P0-4, keyholder solo bez limitów.** Dom ma limit 12 h dziennie (`dom_inbox.dart:85`, `dailyAddCap`), ale sesja solo nadal nie ma dziennego ani całkowitego limitu doliczanego czasu, twardego maksimum sesji ani ciszy nocnej dla przydziałów, kar i wygaśnięć. Cisza nocna istnieje tylko dla fraz (`phrase_quiet_*`).
- **U-2, tryb Strict** jednym przełącznikiem.
- **P1-3 i P1-4**: reset nie usuwa wszystkiego i wraca przez synchronizację.
- **U-9**: słowo „Fag” w 2 zadaniach puppy.
- **Identyfikator puppy na Androidzie:** `applicationId` to `app.goodboy.trainer`, a `namespace` i pakiet Kotlina to `com.example.boy_trainer`. Zmiana `applicationId` oznacza nową instalację obok starej i utratę danych bez migracji. Sam `namespace` można zmienić bez tego skutku.

## 4. Wspólny silnik (K1) ◐ ⏸ do wdrożenia w przyszłości

Cel: jedna poprawka silnika zamiast dwóch. Treść (zadania, frazy, kursy, akademie, sesje) zostaje w aplikacjach.

**Już w `sagittarix_core`:**
- zabawki: Lovense, Intiface, `ToyHub`, panele, `Funscript`, `ToySafety` (`toys.dart`);
- synchronizacja LAN w całości: scalanie, szyfrowanie, parowanie, `SyncService`, `SyncSettingsPanel` (`lan_sync.dart`);
- klocki UI (`GlassSurface`, `PillTabs` i inne) z aliasami w aplikacjach;
- Library (`library.dart`) z `LibrarySettings` i `LibraryHost`;
- przypomnienia (`reminders.dart`);
- heatmapa aktywności (`ActivityHeatmap`);
- Dom: `SubStatus`, `DomCommand`, `DomInbox`, `DomLink`, `DomAccessPanel` (`dom_link.dart`).

**Zostało:**
- wyzwania i sklep (krok 2d);
- `profile_card_share.dart`, dopiero razem z modelem trofeów, bo katalogi trofeów się różnią;
- potem większe sekcje: zadania i losowanie, sesje chastity/denial, keyholder. Każda przez własny interfejs danych, jak Library.

Wspólnej blokady PIN-em nie budujemy (decyzja z 2026-11-20): blokadę aplikacji daje Android. Istniejący PIN i biometria w Puppy/Kitty zostają, jak są.

## 5. Aplikacje

### sagitt.puppy i sagitt.kitty ⏸ do wdrożenia w przyszłości
- Zrobione: K2 (grafiki), K3 (logo stron), K4 (cele w Kitten Academy), T (ton tekstów), U-1, U-4, U-5, U-6, P0-3, P0-5.
- Foldery z Browsera działają jako źródło Library w obu aplikacjach, bo Library i `SharedCollections` są w rdzeniu. Do sprawdzenia na urządzeniu w Kitty.
- Otwarte: P1-15 (filtr sytuacji przy losowaniu), P1-16 (godziny bez zadań), P2-12 (profil granic), P2-3 (pełny zapis stanu na wątku UI), P2-4 (zdjęcie w cache), P2-15 (nakładki przy udostępnianiu ekranu), U-3, U-7.
- Później: konto w chmurze (furtka `_SyncRemote` jest gotowa).

### Sagitt.Dom ☑ D1–D3, do testu na urządzeniach; ⏸ do wdrożenia w przyszłości

Dom paruje się z hubem jednego suba (puppy **albo** kitty) w sieci lokalnej. Android + Windows, bez web.

**Jak się łączy**
- Dom jest klientem huba suba (`SyncService` z rdzenia). Sub klika „Give my Dom control” i pokazuje kod. Hub zapisuje urządzenie z rolą `dom`, osobno od zwykłych urządzeń synchronizacji.
- Dom nie dostaje całego stanu i nie robi `/push`. Ma szyfrowane kanały: `/status`, `/command`, `/catalog` i `/proof`.
- Każde polecenie wykonuje aplikacja suba własną logiką, zapisuje je w historii i pokazuje subowi.
- Polecenia czekają w outboxie Doma, gdy hub suba jest nieosiągalny.

**Co jest zrobione**
- D1: podgląd stanu suba (profil, zadanie, sesja z prawdziwym końcem, liczniki, zabawka, historia).
- D2: zadania i kolejka, kary i nagrody, sugestie do zatwierdzenia, keyholder (czas, timer, prośba o zwolnienie), hub w tle na Androidzie.
- D2+: zamknięcie suba, stałe zasady egzekwowane przez aplikację suba co 30 s, dzienny cel i profil, powiadomienia w obie strony.
- D2++: zdjęcia dowodowe i „Show me”.
- D3: zabawka na żywo z wzorami Pulse, Wave, Tease i Escalate, bez WebSocketu.
- Dodatki: wiadomości od Doma, błaganie o orgazm i dotyk, karta profilu suba, filtry historii, tygodniowy werdykt.

**Bezpieczeństwo (nienaruszalne)**
- Safeword, emergency release i panic suba zawsze wygrywają i zatrzymują zabawkę (`ToySafety`).
- Sterowanie nigdy nie przekracza limitów mocy suba.
- Dom dodaje najwyżej 12 h dziennie i 7 dni jednym poleceniem.
- Sub w każdej chwili odłącza Doma i widzi w historii wszystko, co Dom zrobił.

**Dalej**
- Test na urządzeniach (punkt 2.2).
- WebSocket `/live` tylko wtedy, gdy 5-sekundowe odświeżanie okaże się za wolne.
- Testy: 8 przypadków to mało jak na aplikację, która steruje drugą osobą. Dopisać testy outboxu i odrzucania poleceń po panic.

Ton Sagitt.Dom: dominujący, dosadny, jak w Puppy/Kitty (zasada T).

### SagittBrowser ◐ ⏸ do wdrożenia w przyszłości
- Zrobione 2026-11-19/20: twarda blokada treści z dziećmi (P0-1), klucz API wycięty z błędów (P1-8), wspólna baza (P2-5), czarna lista w zapytaniu (P2-6), eksport i import biblioteki (P2-16), zapisane wyszukiwania (P3-10), kolekcje offline, sortowanie, pokaz slajdów, zapis posta, zaznaczanie wielu postów, historia i „Hide seen”, „More like this”, pule (Danbooru), ustawienia wideo, powiadomienia o nowych postach (WorkManager), duplikaty po MD5.
- Odrzucone przez autora: systemowe „Udostępnij”.
- Otwarte: synchronizacja przez `SyncService` z rdzenia zamiast osobnej ścieżki.
- Zaplanowane 2026-11-23: Browser jako biblioteka ekosystemu (sekcja B niżej): bez Gelbooru i Safebooru, nowy silnik RedGifs, Hypnotube przez przeglądarkę w aplikacji i import po linku, pliki pobierane przy zapisie i wysyłane do Library w Puppy i Kitty.

### Sagitt.Velvet ☐
- Zrobione w makiecie: rejestracja 18+ (P1-17), zgłaszanie (P1-11), część narzędzi prywatności (P1-18), rozmycie zdjęć explicit (P2-17), role, kinki, granice i % dopasowania (U-8).
- **P0-10:** żadnych prawdziwych użytkowników przed backendem (`VelvetRepository`), weryfikacją wieku po stronie serwera, moderacją i RODO.
- Otwarte: P1-10, P2-7 (oznaczyć funkcje pozorne przed pokazami), P2-8.
- ◐ **Backend, etap 1** (2026-11-25), tylko lokalnie i na danych testowych: `SagittVelvet/server` (Dart, shelf, Postgres), `docker-compose.yml` (web z nginx na :8081, API na :8080, Postgres), `ApiRepository` w aplikacji, włączany przez `--dart-define=VELVET_API`. Działają konta (e-mail i hasło), wiek sprawdzany na serwerze, profile, wyszukiwanie i zgłoszenia z flagą pilności. Serwer trzyma tylko miasto, bez dokładnej pozycji. Testy: 5 w serwerze i 4 dla aplikacji z serwerem. Obrazów Dockera nie zbudowano, bo na tym komputerze nie ma Dockera, a `PgStore` nie był uruchomiony na prawdziwej bazie.
  - Następne etapy: zdjęcia (MinIO, prywatne galerie z zgodą), blokady i ulubione na serwerze, wiadomości (WebSocket), spotkania, powiadomienia, usuwanie konta i eksport danych (RODO), limit prób logowania, panel moderacji. Weryfikacja 18+ u zewnętrznego dostawcy i P0-10 nadal przed prawdziwymi ludźmi.

### N. Nowe funkcje (zlecone 2026-11-23) ☑, do testu na urządzeniach

Kolejność według zaleceń: najpierw to, co prawie nie wymaga kodu albo chroni suba. `flutter analyze` jest czysty we wszystkich sześciu pakietach. Testy: rdzeń 78, Puppy 34, Kitty 43, Dom 10, wszystkie przechodzą (7 nowych).

1. ☑ **Dom poza domem** przez Tailscale albo WireGuard. Hub nasłuchuje na wszystkich interfejsach, panel „Give my Dom control” pokazuje także adres VPN, a Dom paruje się po wpisanym adresie (port dopisuje się sam). Bez nowego kodu, opis w `SagittDom/README.md` („Away from home”). Do sprawdzenia: czy firewall Windows przepuszcza hub na karcie Tailscale.
2. ☑ **Alert bezpieczeństwa:** nowy rodzaj wpisu `HistoryKind.safety`. Panic, emergency release (Puppy) i safeword (Kitty) trafiają do Doma jako powiadomienie i czerwony baner na Overview („I'm on it”). Safeword i emergency release odwołują też wszystkie zaplanowane polecenia, panic nie.
3. ☑ **Polecenia na godzinę:** `DomCommandType.schedule` i `cancelScheduled`, model `ScheduledOrder`. Plan trzyma i wykonuje aplikacja suba (co 30 s, razem ze stałymi zasadami), także codziennie o tej samej porze. Limit 12 h/dzień liczy się w chwili wykonania. Polecenie spóźnione o ponad godzinę (aplikacja była wyłączona) nie wykona się: zapisuje się jako pominięte. Najwyżej 30 planów, do 30 dni naprzód. Sub widzi plany na karcie Doma.
4. ☑ **Rytuały:** `DomCommandType.ritual`, do 12 kroków, każdy wykonany własną logiką aplikacji suba. Sub dostaje jeden komunikat na cały rytuał. Dom trzyma rytuały u siebie (sekcja „Rituals & plans”, edytor kroków), z dwoma gotowymi: „Bedtime” i „Morning inspection”. Rytuał można uruchomić od razu albo zaplanować.
5. ☑ **Check-in:** `setCheckIn` (co 1–12 h albo wyłączony). Liczy się tylko w trakcie sesji. Sub melduje się przyciskiem na karcie Doma. Spóźniony meldunek daje Domowi alert bezpieczeństwa (raz) i przypomnienie u suba, bez kary.
6. ☑ **Film z Library jako rozkaz:** katalog Doma zawiera do 80 filmów z Library suba (najpierw ulubione, tylko z już przeskanowanych folderów). Dom wybiera film w Orders → „Watch this”, a sub otwiera go z karty Doma w feedzie Library (`openLibraryAt`), z funscriptem, jeśli ma go włączony.
7. ☑ **Dowód wideo:** przełącznik Photo/Video w „Show me”. Sub nagrywa do 60 s (najwyżej 80 MB). Dom odtwarza film w History (`media_kit`, nowa zależność Doma w tych samych wersjach co w Puppy). Nagrania audio nie ma, bo wymagałoby nowej wtyczki.
8. ☑ **Neutralna ikona i nazwa** na Androidzie w Puppy i Kitty: ustawienia → „Neutral icon and name” przełącza wpis w launcherze na „Notes” z szarą ikoną notatnika. Dwa aliasy w manifeście, przełączane przez plugin rdzenia. Filtr MAIN/LAUNCHER przy `MainActivity` zostaje w pliku z `tools:node="remove"`, bo bez niego `flutter run` nie znajduje aktywności. **Do sprawdzenia na urządzeniu:** po pierwszej instalacji tej wersji launcher może raz zgubić przypiętą ikonę; Kotlin i scalanie manifestu nie były budowane.

Nie ruszałem istniejących zachowań i tekstów. Wyjątkiem jest manifest launchera w Puppy i Kitty (punkt 8), bez którego zmiana ikony nie działa.

### H. Trance w Puppy i Kitty (2026-11-23) ☑, do testu na urządzeniach

Zamiast osobnej aplikacji Sagitt.Trance moduł w rdzeniu (`sagittarix_core/lib/src/trance/`, import `package:sagittarix_core/trance.dart`). W obu aplikacjach jest kafelek „Trance” w Academy, obok Mantry.
- **Ustawienia sesji:**
  - długość 5 / 10 / 20 / 30 min, a Dom może zlecić do 60;
  - mantry, jedna w wierszu, wstępnie trzy losowe frazy suba. Pierwsza to ta, którą sub wpisuje na koniec;
  - film pod spodem z Library suba (te same filmy, które widzi Dom);
  - głos (istniejący `_speak` przez `flutter_tts`), spirala, zabawka.
- **Sesja:**
  - pełny ekran, mantra zmienia się co 10 s i jest czytana na głos;
  - spirala obraca się raz na 14 s i nigdy nie miga. Przy wyłączonych animacjach stoi;
  - zabawka narasta i opada co 8 s, od 25% do 100% limitu suba (`libraryHost.toyCap()`).
- **Bezpieczeństwo:**
  - przycisk Stop zawsze widoczny;
  - panic i blokada (`ToySafety.signal`) przerywają sesję i zatrzymują zabawkę, głos i film;
  - przed pierwszą spiralą jednorazowe ostrzeżenie o padaczce i zawrotach głowy.
- **Koniec:** sub wpisuje pierwszą mantrę z pamięci, a `mantraAccuracy` liczy podobieństwo bez wielkości liter i interpunkcji.
  - XP: 1 za minutę (maks. 30) i +10 za co najmniej 90% trafności. Tylko pełna sesja daje XP i zapisuje się jako trening `trance`.
- **Dom:** nowe polecenie `DomCommandType.trance` (`minutes`, `mantra`).
  - W Orders jest karta „Send them under”, a w rytuałach krok „Send into trance”. Polecenie da się też zaplanować.
  - Sub widzi na karcie Doma „Go under”. Długość i mantra Doma są wtedy zablokowane.
  - Dom dostaje „Trance 20 min · mantra 92%” albo „Trance stopped after …”. Po przerwanej sesji polecenie zostaje otwarte.
- Testy: `sagittarix_core/test/trance_test.dart` i nowy przypadek w `dom_inbox_test.dart` oraz w `SagittDom/test/link_test.dart`.
- **Do sprawdzenia na urządzeniu:**
  - płynność spirali na telefonie;
  - głos na Windows i Androidzie razem z filmem pod spodem;
  - czy sesja trwa przy wygaszonym ekranie. Ekran nie jest trzymany włączony, bo nie ma do tego wtyczki.
- **Pominięte:** nagrywanie własnego głosu (wymaga wtyczki do nagrywania) i same pliki audio. Library skanuje tylko filmy i obrazy, więc pod sesją może być tylko film.

### B. Browser jako biblioteka ekosystemu (plan, 2026-11-23) ☐ nie zaczęte; ⏸ do wdrożenia w przyszłości

Cel: SagittBrowser jest jedną biblioteką mediów dla całego ekosystemu. Z niego wysyłasz foldery do Library w sagitt.puppy i sagitt.kitty. Źródła:
- serwisy z API, z pełną integracją: Danbooru, Rule34.xxx, RedGifs;
- serwisy bez API, z zapisem pojedynczych filmów: Hypnotube.

Zamiast nich znikają Gelbooru i Safebooru.

**Co już jest:**
- kontrakt `SharedCollection` w rdzeniu (`sagittarix_core/lib/src/shared/shared_collection.dart`): folder ulubionych Browsera to źródło Library, a element to `url`, czyli link http(s) albo ścieżka lokalna;
- foldery offline, które pobierają oryginały na dysk;
- `ContentProvider` na Androidzie dla aplikacji podpisanych tym samym kluczem;
- twarda blokada treści z dziećmi (P0-1).

**Zasada: wspólnym mianownikiem jest plik na dysku.**
- Serwisy, których linki do plików nie wygasają (Danbooru, Rule34), mogą udostępniać linki tak jak dziś.
- Serwisy z wygasającymi linkami (RedGifs, Hypnotube) **pobierają plik przy zapisie**. Do Puppy i Kitty trafia wtedy ścieżka lokalna.
- Puppy i Kitty nie muszą wiedzieć, skąd jest film.

**Etapy**
- **B1. Usunięcie Gelbooru i Safebooru z wbudowanych** (`BooruSource.builtIns`). Silnik „Gelbooru 0.2” zostaje dla Rule34.xxx i własnych źródeł.
  - Migracja: jeśli użytkownik ma z nich ulubione, obserwowane tagi albo dane logowania, aplikacja raz zamienia każde z nich na **własne źródło** o tym samym id. Stare posty dalej się otwierają, a na liście wyboru zostają tylko wtedy, gdy były używane.
  - Bez danych serwis po prostu znika. Ochrona `BooruSource.removed` zostaje jako zabezpieczenie.
- **B2. Model posta dla serwisów bez liczbowych id.** RedGifs ma id słowne, np. `gleamingflamboyantbird`.
  - Nowe opcjonalne pole `Post.slug`, a `key` = `redgifs:<slug>`. Stare zapisy bez zmian.
  - Flagi możliwości silnika: oceny, kategorie tagów, MD5, pule, wygasające linki. Ekrany ukrywają to, czego serwis nie ma, a duplikaty po MD5 pomijają takie posty.
- **B3. Silnik RedGifs:**
  - **Token:** anonimowy token `/v2/auth/temporary` (24 h), trzymany w pamięci razem z User-Agent, bo token jest z nim powiązany. Po 401 aplikacja pobiera nowy. Ogranicznik żądań ten sam co dziś (`RequestThrottle`), 429 jak dziś.
  - **Wyszukiwanie:** `/v2/gifs/search` po tagach, sortowanie trending / latest / top.
  - **Obserwowanie:** tagi, a także **twórców** (wyszukiwanie po użytkowniku). Powiadomienia o nowych postach przez sortowanie „latest”.
  - **Odtwarzanie:** przed odtworzeniem z ulubionych świeży link po id (`/v2/gifs/{id}`), bo linki do plików wygasają.
  - **Blokada P0-1:** obejmuje tagi RedGifs tak samo jak booru.
  - Do sprawdzenia: czy wyszukiwanie przyjmuje kilka tagów naraz i czy jest podpowiadanie tagów.
- **B4. Zapis równa się pobranie dla serwisów z wygasającymi linkami.** Folder udostępniony Puppy i Kitty podaje ścieżki lokalne. Plik nie jest gotowy, dopóki się nie pobierze. Element pokazuje stan pobierania, a do Library trafia dopiero po pobraniu.
  - **Do sprawdzenia przed kodem:** czy Puppy i Kitty na Androidzie czytają pliki z prywatnego folderu Browsera przez `ContentProvider`, czy trzeba to dopisać.
- **B5. Rozpoznanie Hypnotube**, bez kodu produkcyjnego:
  - jak strona filmu podaje plik (`og:video`, `<video src>`, JSON-LD `contentUrl`, zaszyfrowane flashvars);
  - czy jest Cloudflare albo wymóg logowania;
  - czy link wygasa;
  - skąd wziąć tytuł i tagi.

  Od wyniku zależy, czy B6 i B7 zadziałają bez obejść.
- **B6. Przeglądarka w aplikacji** (nowa zakładka). Lista dozwolonych stron, na start tylko Hypnotube.
  - Na stronie filmu przycisk „Zapisz do folderu”: aplikacja bierze adres pliku z odtwarzacza, pobiera go i zapisuje tytuł, źródło oraz tagi odczytane ze strony z możliwością edycji.
  - Blokada P0-1 sprawdza tytuł i tagi przed zapisem.
  - Bez obserwowania i bez naszej siatki wyników.
  - Nowa zależność: WebView na Androidzie (`webview_flutter`) i WebView2 na Windows. WebView2 jest w Windows 11.
  - Logowanie na stronie zostaje w WebView, a aplikacja nie zapisuje hasła.
- **B7. Import po linku.** Wklejony adres strony filmu przechodzi przez to samo wykrywanie pliku co B6.
- **B8. Opis w Library.** Opcjonalne pola w `SharedMediaItem`: tytuł, źródło, tagi. Starsze wersje je pomijają, więc wersja formatu zostaje 1. Puppy i Kitty pokazują w feedzie, skąd jest film. Przydadzą się też Domowi przy „Watch this”.

**Decyzje dla autora**
- Regulaminy RedGifs i Hypnotube mogą zabraniać pobierania. Użycie jest prywatne, ale to Twoja decyzja.
- Czy lista stron w B6 jest zamknięta (tylko Hypnotube i to, co dopiszemy), czy można wpisać dowolny adres.
- Limit miejsca na pobrane pliki i co robić, gdy się skończy.

**Ryzyka**
- RedGifs w przeszłości cofał klucze nieoficjalnym klientom i ogranicza tokeny (429). Jeśli zablokuje anonimowy token, ten serwis przestanie się wczytywać, ale reszta zadziała. Oficjalna droga to klucz klienta (`/v2/oauth/client`) po kontakcie z RedGifs.
- Hypnotube może zmienić stronę albo zaszyfrować link do pliku. Wtedy B6 i B7 trzeba poprawiać, a pobrane pliki zostają.
- Pobrane filmy zajmują dużo miejsca, zwłaszcza na telefonie.

Kolejność: B1 i B5 od razu (B5 to tylko rozpoznanie), potem B2–B4 (RedGifs), potem B6–B8.

Źródła: wiki API RedGifs (github.com/Redgifs/api: „Client tokens”, „Requesting media links”), zgłoszenia w redlib #61 (token a User-Agent), bulk-downloader-for-reddit #939 (429), gallery-dl #3081, Voyager #671 (klucz klienta).

### W. Sagitt.Wear: zegarek (plan i analiza, 2026-11-23) ☐ nie zaczęte; ⏸ do wdrożenia w przyszłości

Cel: najważniejsze rzeczy z nadgarstka, bez sięgania po telefon. Sub widzi czas blokady, melduje się, ma panic i safeword. Dom dostaje alert bezpieczeństwa, widzi stan suba i dodaje lub odejmuje czas. Priorytet: **zegarki Huawei** (autor ich używa), potem **Wear OS**.

**Zasada architektury.** Zegarek jest tylko pilotem. Prawdą jest aplikacja na telefonie (Puppy, Kitty albo Dom). Zegarek nie trzyma sesji ani zasad i niczego nie liczy sam. Pokazuje ostatni stan wysłany przez telefon i odsyła akcje. Dzięki temu:
- logika i limity (12 h dziennie, limit mocy zabawki, safeword zawsze wygrywa) zostają w jednym miejscu;
- dwa systemy zegarków różnią się tylko transportem.

**Specyfikacja platform (stan z 2026-11-23, do potwierdzenia na sprzęcie)**

| | Huawei Watch 4/5/Ultimate | Huawei Watch GT/Fit | Wear OS |
|---|---|---|---|
| System | HarmonyOS / HarmonyOS NEXT („smart wearable”) | LiteOS („lite wearable”) | Wear OS 3+ (obecnie 7) |
| Język aplikacji na zegarku | ArkTS / ArkUI | HML / JS / CSS (Lite Wearable SDK) | Kotlin; Flutter działa, ale nieoficjalnie (flutter/flutter#2057) |
| Narzędzia | DevEco Studio, instalacja na zegarek przez Wi-Fi | DevEco Studio, symulator | Android Studio / `flutter run` |
| Łączność z telefonem | Wear Engine P2P przez Huawei Health | Wear Engine P2P przez Huawei Health | Data Layer API (`MessageClient`) |
| Kafelek / tarcza | Widżet ArkUI | Brak, tylko aplikacja | Tiles (Kotlin, albo `wear_os_tiles` 0.1.0 z Darta, częściowo) i od Wear OS 7 Wear Widgets |
| Dystrybucja | Raczej tylko instalacja deweloperska. Sklep z aplikacją 18+ jest mało prawdopodobny | jw. | APK przez adb, ewentualnie Play |

Co z tego wynika:
- **Huawei to dwa osobne programy.** Seria GT/Fit według jednego raportu nie przyjmuje aplikacji ArkTS (niezweryfikowane). Na GT będzie więc wersja okrojona w JS: tekst stanu, check-in, panic.
- **Wear Engine wymaga:**
  - konta deweloperskiego Huawei;
  - wniosku o uprawnienie w AppGallery Connect, z ręczną recenzją, która może trwać długo;
  - zgody użytkownika w czasie działania;
  - zainstalowanego Huawei Health na telefonie.

  Według forum deweloperów osoba prywatna dostaje tylko podstawowe zakresy: informacje o urządzeniu i wiadomości P2P. Nam wystarczą, bo potrzebujemy tylko wiadomości. Nie wiadomo, czy recenzja przejdzie dla aplikacji dla dorosłych. To największe ryzyko całego punktu W.
- **Wear OS:** sama aplikacja może być we Flutterze i korzystać z rdzenia. Kafelek i odbiór wiadomości w tle wymagają Kotlina. Flutter nie uruchamia Darta dla kafelka, więc telefon musi wypychać gotowe dane.

**Protokół (wspólny, nowy moduł `sagittarix_core/lib/src/watch/`)**

Małe wiadomości JSON z wersją, szyfrowane kluczem parowania jak `DomLink`. Transport wiadomości zegarkowych nie jest nasz, a Huawei Health widzi ich treść.
- **Telefon → zegarek, `WatchState`:**
  - aplikacja (puppy / kitty / dom);
  - koniec blokady albo „ukryty”;
  - bieżące zadanie, w trybie neutralnym bez tytułu;
  - termin check-inu;
  - alert bezpieczeństwa (dla Doma);
  - moc zabawki i limit;
  - czas wysłania, żeby zegarek pokazał „nieaktualne”, gdy stan jest stary.
- **Zegarek → telefon, `WatchAction`:**
  - `checkIn`;
  - `panic`;
  - `safeword` / `emergencyRelease`;
  - dla Doma: `ackSafety`, `lockTime ±minuty`, `toyLevel`.
- **Obsługa po stronie telefonu:** akcje wywołują istniejące funkcje (`DomInbox.checkIn`, `_domSafety`, emergency release, polecenia `DomController`). Nie powstaje żadna nowa logika.
- **Panic i safeword wymagają przytrzymania**, żeby nie wcisnąć ich przypadkiem. Zegarek pokazuje potwierdzenie dopiero po odpowiedzi telefonu.
- **Dwa adaptery transportu w pluginie rdzenia (Kotlin):**
  - `WearOsBridge` (Data Layer);
  - `HuaweiWearBridge` (Wear Engine, biblioteka z repozytorium Maven Huawei).

  Ten sam kanał metod do Darta dla obu.

**Etapy**
- **W0. Powiadomienia na każdym zegarku**, bez aplikacji na zegarek. Huawei Health i Wear OS same przekazują powiadomienia z telefonu.
  - Osobny kanał z mocną wibracją dla alertu bezpieczeństwa w Domie (`dom_alerts.dart`).
  - Przypomnienie o check-inie 10 min **przed** terminem, a nie tylko po spóźnieniu.
  - Przycisk „Check in” w powiadomieniu. Działa na Wear OS. Na Huawei zwykle widać tylko treść, bez przycisków.
  - Tryb neutralny obejmuje też tekst na zegarku, co już dziś wynika z powiadomień.
- **W1. Protokół w rdzeniu** (`WatchState` / `WatchAction`) z testami i adapter Wear OS. Telefon wysyła stan przy każdej zmianie i co minutę w trakcie sesji.
- **W2. Aplikacja Wear OS dla suba** (Flutter + rdzeń) z kafelkiem w Kotlinie: czas, check-in, panic. Potem wariant dla Doma: stan suba, alert, ±1 h, moc zabawki.
- **W3. Rozpoznanie Huawei**, zanim powstanie kod produkcyjny:
  - ustalić model zegarka autora;
  - założyć konto deweloperskie;
  - złożyć wniosek o Wear Engine;
  - zrobić „hello” P2P: telefon wysyła tekst, zegarek odsyła przycisk.

  Jeśli wniosek nie przejdzie, na Huawei zostaje W0.
- **W4. Aplikacja Huawei:**
  - Watch 4/5/Ultimate: ArkTS, pełny zakres z W2;
  - GT/Fit: JS, tylko stan, check-in i panic.

  Neutralna nazwa „Notes” na zegarku od początku.

**Ryzyka i otwarte sprawy**
- Recenzja Wear Engine dla aplikacji 18+ i wymóg Huawei Health na telefonie.
- Aplikacja suba w tle. Jeśli system zabije Puppy/Kitty, akcja z zegarka może nie dojść.
  - Wear OS: `WearableListenerService` budzi aplikację.
  - Huawei: do sprawdzenia, prawdopodobnie potrzebna usługa pierwszoplanowa jak `HubKeepAliveService`.

  Panic i safeword muszą wtedy działać także bez Fluttera, natywnie w Kotlinie, albo zegarek musi wyraźnie pokazać „nie doszło”.
- Flutter na Wear OS nie jest oficjalnie wspierany. Wear Widgets (Wear OS 7) nie mają jeszcze wsparcia we Flutterze.
- Podpis aplikacji. Wear Engine P2P łączy aplikacje po nazwie pakietu i odcisku certyfikatu. Puppy ma `applicationId` `app.goodboy.trainer` (patrz decyzje w sekcji 3), więc zmiana identyfikatora po W4 zerwie łączność z zegarkiem.
- Bateria: stan wysyłany tylko przy zmianie plus raz na minutę w sesji, bez ciągłego połączenia.

**Decyzje dla autora przed W1:**
- model zegarka;
- czy na zegarku zawsze tylko tekst neutralny;
- czy Dom ma sterować zabawką z zegarka;
- czy zakładasz konto deweloperskie Huawei, które jest na Twoje dane.

Źródła: dokumentacja Wear Engine (developer.huawei.com, „Getting Started - Wear Engine”), forum deweloperów Huawei (zakresy uprawnień, typy zegarków), projekt Home-Assistant-HarmonyOS-Next (Wear Engine P2P na Watch 4/5, GT bez ArkTS), pakiet `wear_os_tiles`, blog Android Developers o Wear OS 7 (maj 2026).

## 6. Fundament i porządki
- ◐ **P1-14, testy ryzykownych ścieżek** (2026-11-24): dopisane testy outboxu Doma, kar keyholdera (Puppy i Kitty) i neutralnego znacznika huba. Panic/safeword, zabawka po panic i merge syncu miały już testy. Zostały: reset (czeka na decyzję P1-3/P1-4), kreator bez animacji, PIN.
- **P2-11, dziennik błędów:** 106 bloków `catch (_)` w kodzie Dart ukrywa awarie.
- **P2-9:** szyfrowany eksport i backup z hasłem.
- **P3-12, śmieci w repo:** `SagittPuppy/..Podstawy` (53 śledzone pliki starego szablonu) i `SagittPuppy/..Bazy` (7 plików, kopie pakietów).
- **P3-3 do P3-8:** nieaktualna dokumentacja w `SagittPuppy/README.md` i `SagittKitty/README.md`.
- **`docs/ANALIZA.md`:** odhaczyć zrobione punkty (np. P3-5 jest zrobione według planu, a w analizie nadal otwarte).
- **Graf kodu:** po większych zmianach `graphify update .` (bez kosztu, tylko AST). `graphify-out/` jest lokalny i nie trafia do repo.

## 7. Proponowana kolejność

Punkty dotyczące sagitt.puppy, sagitt.kitty, Sagitt.Dom i SagittBrowser są wstrzymane (⏸, 2026-11-25).
1. Scalenie gałęzi do `main` (2.1).
2. Test na urządzeniach (2.2) i poprawki z niego.
3. ☑ Szybkie błędy P1-7, literały web, P1-2, P1-5 (2026-11-23). ◐ P1-6 (2026-11-24).
4. Decyzje autora (3): P0-4 i U-2 razem, bo Dom ma potem dociskać tryb Strict, a nie obchodzić limity.
5. ◐ Testy ryzykownych ścieżek (P1-14): reszta po decyzji o resecie.
6. K1: wyzwania i sklep, potem zadania i sesje.
7. Browser na `SyncService` z rdzenia.
8. Velvet: backend i warunki P0-10, dopiero wtedy prawdziwi ludzie.
9. Browser jako biblioteka (B): B1 i B5 od razu, B2–B4 (RedGifs), potem B6–B8 (Hypnotube).
10. Sagitt.Wear (W): W0 można zrobić od razu, W1–W2 po teście na urządzeniach, W3 (rozpoznanie Huawei) równolegle, bo czeka na recenzję Huawei.
