# Analiza stanu projektu

Analiza z 2026-11-18, aktualizowana wraz z poprawkami. To lista robocza: po
naprawie odhaczamy punkt i dopisujemy krótką notkę. Numery linii dotyczą
SagittPuppy, a jeśli nie napisano inaczej, ten sam kod jest też w SagittKitty
(pod innym numerem linii).

Priorytety: **P0** najpierw, bo grozi szkodą lub wyciekiem. **P1** psuje główną
funkcję. **P2** ważny dług. **P3** porządki i dopracowanie.

## 1. Werdykt

- Kod jest w lepszym stanie, niż sugeruje jego rozmiar: `flutter analyze` jest
  czysty w 5 pakietach i przechodzi wszystkie 155 testów.
- Zielone testy nadal nie obejmują części miejsc ryzykownych: blokady PIN, kar w
  sesji keyholdera, synchronizacji w sagitt.puppy i kreatora.
  Właśnie tam są najpoważniejsze błędy.
- Największy problem treści to nie brak ostrości, tylko **brak twardej granicy
  wokół motywów dziecięcych**: w SagittBrowser nie ma żadnej blokady, a w pakiecie
  puppy zostały takie zadania.
- Charakter aplikacji: Puppy i Kitty startują teraz w profilu Hard, z opcją Extreme.
  Wszystkie intensywności są dostępne od początku, a pominięcie zadania kosztuje XP.
- Największy problem techniczny: dwa niemal identyczne pliki po ~20 tys. linii.
  Każdą poprawkę silnika trzeba robić dwa razy.
- SagittVelvet to dopracowana makieta, ale bez backendu, rejestracji, zgłaszania
  ludzi i weryfikacji wieku. Nie może przyjmować prawdziwych użytkowników.

## 2. Co sprawdziłem i z jakim wynikiem

| Sprawdzenie | sagittarix_core | Puppy | Kitty | Browser | Velvet |
|---|---|---|---|---|---|
| `flutter analyze` | czysto | czysto | czysto | czysto | czysto |
| `flutter test` | 23 ok | 30 ok | 33 ok | 37 ok | 32 ok |
| Build web (debug) | nie dotyczy | **błąd** | **błąd** | ok | ok |
| Uruchomienie w przeglądarce | nie dotyczy | po łatce w kopii | po łatce w kopii | ekran startowy | pełny przegląd |
| Build Android (APK debug) | nie dotyczy | ok | ok | ok | ok |
| Build Windows (debug) | nie dotyczy | nierozstrzygnięty | nierozstrzygnięty | nierozstrzygnięty | nierozstrzygnięty |

Build Windows padł we wszystkich kopiach na plikach nagłówkowych wtyczek i ścieżkach
w folderze tymczasowym, więc najpewniej winna jest bardzo długa ścieżka, a nie kod.
Nie potwierdza to ani błędu, ani poprawności bieżącego kodu. W folderach `build` są
pliki `.exe` z 17 i 18 listopada, ale mogą być starsze niż obecne zmiany. APK Puppy i
Kitty powstały z kopii z dwiema łatkami opisanymi w P1-1 i P1-2.

**Jak testowałem.** Aplikacje uruchamiałem jako buildy webowe w izolowanej
przeglądarce, a Puppy i Kitty z kopii w folderze tymczasowym. Twoich danych z
`%APPDATA%\Sagittarix` nie dotykałem i niczego poza tym README nie zmieniłem.

**Czego nie sprawdziłem.**

- Wersji Windows nie uruchamiałem, bo pisałaby do prawdziwej bazy, autostartu,
  zasobnika i skrótów globalnych. Dotyczy to też panic key i okien przypomnień.
- Nie było telefonu ani emulatora, więc zachowanie na Androidzie wynika z kodu.
- Nie testowałem prawdziwych zabawek, Lovense, Intiface ani synchronizacji między
  dwoma urządzeniami.
- W SagittBrowser nie łączyłem się z serwisami booru i nie oglądałem ich treści.
  Sprawdziłem ekran startowy (bez klucza API) oraz kod.
- Pakiety zadań przejrzałem statystycznie i wyszukiwaniem wzorców, nie zdanie po
  zdaniu. Liczby o tonie są przybliżone.

## Zrobione po analizie

- **Profile Hard i Extreme** w Puppy i Kitty (U-1). Hard jest domyślny.
- **Mały panel i okna w rogu ekranu** nie wysypują już aplikacji na Windows.
- **Bezpieczne zatrzymanie** (P0-3): panic i blokada wstrzymują zabawki, funscript,
  film i lektora, a komendy Lovense same wygasają.
- **Panel Lovense** w ustawieniach: osobne ustawienia każdej zabawki, bateria, test,
  automatyczne łączenie i własne wzorce.
- **Silniki:** wykrywanie, test i osobna moc silników (Lovense i Intiface). Sterowanie
  Edge 2 przez Lovense Remote trzeba jeszcze potwierdzić na sprzęcie.
- **Treningi z zabawką** i **równe kafelki** w Akademii oraz na Dashboardzie.

## 3. P0: naprawić najpierw

### Granica wieku

- [x] **P0-1. SagittBrowser nie ma blokady treści seksualizujących dzieci.** **Zrobione 2026-11-20:** `lib/data/content_block.dart`, niewyłączalna lista (loli, shota, child, cub, aged_down, szkoła podstawowa… i warianty), stosowana w wynikach, ulubionych, obserwowanych, folderach udostępnianych do Puppy/Kitty, synchronizacji, podpowiedziach i wyszukiwaniu; reszta treści bez zmian. Do zapytania nic nie jest dopisywane (limit tagów Danbooru). **2026-11-20, przegląd ograniczeń na prośbę autora:** to jedyne ograniczenie treści w Browserze, którego autor nie zamawiał. Zostaje jako twarda granica, ale tagi mody lolita (`gothic_lolita`, `lolita_fashion` itd.) już nie są blokowane same w sobie. Throttling zapytań, limit tagów Danbooru i limit stron to zabezpieczenia lub limity serwisów, nie filtry treści.
  Domyślnie włącza Rule34, wszystkie oceny z Explicit włącznie i pustą czarną listę
  (`SagittBrowser/lib/data/library_store.dart:246-252`). Serwisy booru zawierają
  takie rysunki pod tagami typu `loli` i `shota`. Potrzebna jest stała lista, której
  nie da się wyłączyć: dopisywana do zapytania, sprawdzana po stronie klienta i
  stosowana też do ulubionych, obserwowanych tagów, folderów udostępnianych do
  puppy oraz danych z synchronizacji. Istniejące wpisy pasujące do listy trzeba
  usuwać przy starcie. To także ryzyko prawne: w Polsce art. 202 § 4b k.k. obejmuje
  wytworzony wizerunek małoletniego. To nie jest porada prawna.
- [x] **P0-2. Pakiet puppy łączy seks z motywami dziecięcymi.** **Zamknięte decyzją autora 2026-11-20, bez zmian w treści:** ssanie kciuka to naśladowanie ssania penisa, a „little” w tytułach i frazach (np. „Good little girl.”) oznacza małość wobec Doma, nie dziecięcość. Opis poniżej zostaje jako historia. Do usunięcia:
  zadanie w `SagittPuppy/assets/packs/tasks.json:1893` (i jego kopie w `..Bazy/`),
  zadanie z kucykami w `tasks.json:1713`, fraza w `assets/packs/phrases.json:13`
  oraz określenie „little” w tytułach (9 zadań). Kitty ma to już usunięte i to
  dobry wzorzec. Pakiet kopiuje się do danych użytkownika przy starcie, więc poza
  edycją pliku potrzebna jest jednorazowa migracja istniejących danych.

### Bezpieczeństwo użytkownika

- [x] **P0-3. Panic nie zatrzymywał zabawek ani filmu.** Naprawione: panic i blokada
  wstrzymują zabawki, funscript, film i lektora do powrotu do odblokowanej aplikacji,
  a komendy Lovense same wygasają po 3 s. Bez testu na prawdziwej zabawce. Opis
  pierwotnego błędu: `_doPanic`
  (`main.dart:1946`) wysyła stop tylko raz i chowa okno. Timery dalej działają:
  panel zabawek wysyła nową moc co 100 ms (`main.dart:17553`), tak samo funscript
  (`main.dart:21266`) i tryby treningu (`main.dart:11905`, `:11923`). Zabawka rusza
  więc ponownie po ułamku sekundy, a film z Library gra dalej z dźwiękiem. Lektor
  też nie jest przerywany. Bez ustawionego PIN-u panic tylko chowa okno. Potrzebny
  jest globalny stan „wstrzymane”, którego pilnują `vibrate()`, odtwarzacz i lektor.
  Ten sam stan powinien działać przy zwykłej blokadzie.
- [ ] **P0-4. Sesja keyholdera może rosnąć bez końca, także w nocy.** Każde
  pominięte lub wygasłe zadanie dodaje domyślnie 120 minut, bez górnego limitu
  (`main.dart:19332`). Losowanie zadań nie zna ciszy nocnej (`main.dart:6920`), a na
  Windows aplikacja działa w zasobniku. Przy aktywnym auto-przydziale śpiąca osoba
  dostaje kolejne wygasające zadania, a czas blokady rośnie szybciej, niż upływa.
  Przy ukrytym timerze tego nie widać. Potrzebne: brak kar i przydziałów w ciszy
  nocnej, dzienny i całkowity limit doliczanego czasu oraz twardy maksymalny czas
  sesji. Dotyczy obu aplikacji; w puppy jest to szczególnie ważne przy fizycznej
  klatce.
- [x] **P0-5. Puppy karze za użycie wyjścia awaryjnego.** „Emergency release”
  odbiera całe XP za sesję (`main.dart:19973`). Przy bólu lub drętwieniu nie może
  być żadnej zachęty do czekania. Przenieść zachowanie z kitty: safeword bez kary i
  ekran aftercare. Dodać krótką informację, że ból, drętwienie, przebarwienie lub
  obrzęk oznaczają natychmiastowe zdjęcie. **Naprawione 2026-11-19:** emergency
  release zachowuje XP sesji (bez bonusu za czas), ostrzega o objawach i kończy się
  ekranem aftercare.

### Prywatność

- [x] **P0-6. Dane intymne mogą trafić do kopii zapasowej Google.** Żaden manifest
  Androida nie ustawia `android:allowBackup="false"`, a domyślnie kopia jest
  włączona. Obejmuje to bazę, zdjęcia dowodowe i automatyczne backupy. Wyłączyć we
  wszystkich czterech aplikacjach i dodać reguły wykluczeń. **Naprawione 2026-11-19:**
  `allowBackup="false"` w pięciu aplikacjach i w manifeście `sagittarix_core`, z
  regułami wykluczającymi wszystko z kopii w chmurze i z przenoszenia na nowe urządzenie.
- [x] **P0-7. Limit prób PIN-u praktycznie nie działa.** **Wykreślone decyzją autora 2026-11-20:** blokadę aplikacji PIN-em daje sam Android, więc własnej nie rozwijamy. Błąd liczy się dopiero po
  8 cyfrach lub Enterze (`main.dart:18197-18202`). Można wpisać 4 cyfry, skasować je
  i próbować dalej bez limitu. W teście kilka serii błędnych prób nie dało blokady
  ani komunikatu, a poprawny PIN od razu otworzył aplikację. Licznik i tak znika po
  restarcie. Liczyć próbę po osiągnięciu długości PIN-u, zapisywać licznik i
  wydłużać przerwy.
- [x] **P0-8. PIN nie chroni danych.** **Wykreślone decyzją autora 2026-11-20:** blokadę aplikacji PIN-em daje sam Android, więc własnej nie rozwijamy. To nakładka na interfejs. Baza, backupy JSON,
  zdjęcia dowodowe, klucze synchronizacji i klucze API leżą jawnie, a hash PIN-u to
  jedno SHA-256 (`main.dart:18092`), więc 4 cyfry łamie się natychmiast. Na Windows
  dane Puppy, Kitty i klucze są w jednym pliku `sagittarix.db`. Docelowo: szyfrowanie
  bazy i plików kluczem z systemowego magazynu, a dla PIN-u Argon2 lub PBKDF2.
- [x] **P0-9. Android pokazuje zawartość aplikacji na liście ostatnich.** Brak
  `FLAG_SECURE` w `MainActivity`. Dodać jako opcję, domyślnie włączoną przy PIN-ie
  lub trybie neutralnym, w Puppy, Kitty, Browser i Velvet. **Naprawione 2026-11-19
  inaczej:** plugin `sagittarix_core` chowa podgląd w każdej aplikacji. Android 13+
  nie robi migawki do listy ostatnich (zrzuty ekranu działają), starsze dostają
  `FLAG_SECURE` tylko na czas pobytu w tle. Do potwierdzenia na urządzeniu.

### SagittVelvet przed prawdziwymi ludźmi

- [ ] **P0-10. Nie wpuszczać realnych użytkowników przed spełnieniem warunków.**
  Serwerowe konta i uprawnienia, weryfikacja 18+, zgłaszanie i moderacja, RODO dla
  orientacji i zdjęć intymnych, usuwanie konta, przybliżona lokalizacja egzekwowana
  na serwerze. Dziś „18+” to tylko napis, a `assert(age >= minimumAge)` w
  `models.dart:148` znika w wersji release.

## 4. Co działa dobrze

- **Wspólny rdzeń.** Baza w WAL, osobne tabele aplikacji, kontrakt udostępniania i
  migracja danych są przemyślane i przetestowane.
- **Android między aplikacjami.** Provider sprawdza podpis obu stron, jest tylko do
  odczytu, a nazwy plików są odporne na przejście po ścieżkach.
- **Sync w założeniach jest solidny.** Scalanie trójstronne, jednorazowy kod,
  AES-GCM, osobny klucz dla urządzenia, limit prób parowania.
- **Klient booru.** Kolejki i limity na host, współdzielenie zapytań, cache, obsługa
  429 i anulowanie są na bardzo dobrym poziomie.
- **Velvet jako makieta.** Czat, filtry, galerie, spotkania i układ mobilny działają
  płynnie. `VelvetRepository` dobrze oddziela interfejs od przyszłego backendu.
- **Kitty ma lepsze zasady bezpieczeństwa niż puppy:** safeword, aftercare, jasne
  wykluczenia i udokumentowane decyzje w `RESEARCH.md`.
- **Prywatność częściowo przemyślana:** prywatne powiadomienia na Androidzie, tryb
  neutralny, brak tekstu przypomnień przy blokadzie, karta profilu domyślnie
  wyłączona w obie strony.
- **Klucz podpisu i `key.properties` nie są w repozytorium.**

## 5. Co nie działa

### Puppy i Kitty

- [x] **P1-1. Wersja web się nie kompiluje**, choć README podaje ją jako cel. Literały
  64-bitowe w `main.dart:13252` i `:13255` (Kitty `:12757`, `:12760`) są niedozwolone
  w JavaScripcie. Po podmianie hasha aplikacje startują.
- [x] **P1-2. Kreator zawiesza się przy wyłączonych animacjach.** **Naprawione 2026-11-23.** `_ms()` daje czas
  zero, a `animateToPage` tego nie akceptuje (`main.dart:18677`, feed: `:13479`). W
  buildzie debug kropka idzie dalej, ale strona zostaje. Wersji release nie
  sprawdzałem. Przy braku animacji używać `jumpToPage`.
- [ ] **P1-3. Reset nie usuwa wszystkiego** (`main.dart:9469`). Zostają zdjęcia
  dowodowe, backupy, zdjęcie profilu i miniatury. Reset po cichu kasuje też PIN.
  Komunikat „permanently deletes” jest więc nieprawdziwy.
- [ ] **P1-4. Reset wraca przez synchronizację.** `forgetBases()` powoduje, że przy
  następnym syncu nic nie liczy się jako usunięte, więc dane wracają z drugiego
  urządzenia.
- [x] **P1-5. Tryb neutralny przecieka.** **Naprawione 2026-11-23.** Przypomnienie o końcu blokady na Windows
  zawiera „good boy” niezależnie od ustawienia (`main.dart:2143`).
- [~] **P1-6. Sync rozgłasza, czym jest aplikacja.** **Częściowo 2026-11-24:** huby ogłaszają się neutralnie (`LSYNC-A` Puppy, `LSYNC-B` Kitty), a `/hello` podaje `lan-sync`. Hub nie odpowiada na stare znaczniki; klienci (Dom, telefony) wciąż o nie pytają, żeby znaleźć starsze wersje. Odpowiadanie tylko w trybie parowania nadal otwarte, bo zmienia kolejność kroków przy łączeniu. Puppy odpowiada w sieci
  `GOODBOY!`, a `/hello` bez logowania podaje `good-boy` i nazwę urządzenia
  (`main.dart:16497`, `:16551`). Kitty podaje `sagitt-kitty`. Używać neutralnej
  nazwy i odpowiadać dopiero w trybie parowania.
- [x] **P1-7. Hub potwierdza zapis, którego mogło nie być.** **Naprawione 2026-11-23 w rdzeniu.** Wynik `apply()` jest
  ignorowany (`main.dart:16659`), więc po błędzie zapisu urządzenia uznają stan za
  uzgodniony.
- [~] **P2-1. Serwer sync czyta dowolnie duże ciało żądania przed uwierzytelnieniem** **Częściowo 2026-11-20:** limit 64 MB dla `/push` i 256 KB dla reszty, odpowiedź 413; wiązanie z jednorazową wartością nadal otwarte.
  i nasłuchuje na wszystkich interfejsach (`main.dart:16475`, `:16562`). Dodać limit
  rozmiaru. Żądania i odpowiedzi warto związać ze ścieżką i jednorazową wartością,
  bo dziś ochroną przed powtórzeniem jest głównie 10-minutowe okno czasu.
- [ ] **P2-2. Keyholdera da się obejść zmianą zegara**, a PIN keyholdera ma
  nieograniczone próby. Dla blokady solo to akceptowalne, ale trzeba o tym napisać.
  Prawdziwa kontrola wymaga zdalnego keyholdera.
- [ ] **P2-3. Pełny zapis stanu przy każdej zmianie, na wątku interfejsu.** Sam stan
  po pakiecie startowym ma ok. 130 KB i rośnie z historią, a sync trzyma jego drugą
  kopię. Historię i sesje przenieść do osobnych tabel SQLite.
- [ ] **P2-4. Zdjęcie z aparatu może zostać w cache** po skopiowaniu do `proofs`
  (`main.dart:18983`). Usuwać plik tymczasowy.
- [ ] **P3-1. Przycisk SECTIONS do potwierdzenia.** W testowej przeglądarce nie
  reagował przy szerokości 768 i 1024, przy 375 działał, a test widgetowy przy 800
  przechodzi. Może to być wina środowiska. Sprawdź okno węższe niż 1200 px.

### SagittBrowser

- [x] **P1-8. Klucz API może pokazać się w komunikacie błędu.** Klucz jest w adresie
  zapytania, a błąd połączenia wkleja `$e` (`booru_client.dart:191`). Wyjątek HTTP
  zwykle zawiera adres. Czyścić adres przed pokazaniem błędu.
- [x] **P1-9. Brak PIN-u, panic i trybu prywatnego** **Wykreślone decyzją autora 2026-11-20:** blokadę aplikacji PIN-em daje sam Android, więc własnej nie rozwijamy., mimo że to najbardziej jawnie
  NSFW aplikacja w zestawie. Klucze i historia leżą jawnie.
- [x] **P2-5. Aplikacja nie korzysta ze wspólnej bazy.** Stan trzyma w
  SharedPreferences (`library_store.dart:378`), wbrew założeniu ekosystemu. **Zrobione 2026-11-20:** biblioteka, kategorie tagów i foldery offline są w komponencie `browser` wspólnej bazy Sagittarix (`lib/data/library_storage.dart`). Przy pierwszym starcie dane z SharedPreferences przechodzą do bazy, a stara kopia jest usuwana. Gdy bazy nie da się otworzyć, aplikacja startuje na SharedPreferences. Klucze API zostają w bezpiecznym magazynie systemu.
- [x] **P2-6. Czarna lista działa dopiero po pobraniu strony,** więc strony wyników
  mogą być prawie puste, a folder udostępniony do puppy nie jest nią filtrowany. **Zrobione 2026-11-20:** na rule34, gelbooru i innych serwisach Gelbooru czarna lista (do 40 tagów) i główne tagi twardej blokady idą do zapytania jako `-tag`, więc strony i licznik wyników są pełne. Danbooru zostaje przy filtrze po pobraniu, bo liczy tagi do limitu. Folder udostępniany do Puppy/Kitty pomija posty z czarnej listy.
- [x] **P3-2. README to szablon Fluttera.** Opisać funkcje, źródła i zasady treści. **Zrobione 2026-11-20.**

### SagittVelvet

- [ ] **P1-10. Błąd w konsoli na karcie profilu.** `AnimatedSize` w
  `widgets/profile_card.dart:198` zgłasza „mutated in its own performLayout” podczas
  przeglądania.
- [x] **P1-11. Nie można nikogo zgłosić.** **Zrobione 2026-11-20 (w makiecie):** „Report” w menu profilu z powodami (pilne: wygląda na <18, treści bez zgody), opisem i opcją blokady; `report` i `sentReports` w kontrakcie `VelvetRepository`, więc backend musi je obsłużyć. Menu profilu ma tylko „Block”. Kontrakt
  `VelvetRepository` nie ma zgłoszeń, rejestracji, usuwania konta ani weryfikacji.
- [ ] **P2-7. Część funkcji jest pozorna:** dodawanie zdjęcia wstawia grafikę demo,
  każda prośba o galerię jest zatwierdzana po 4 sekundach, znaczek „verified” jest
  wpisany na stałe. Na makiecie to w porządku, ale trzeba to oznaczyć przed pokazami.
- [ ] **P2-8. Tekst budzi wątpliwości co do zgody.** Oczekiwanie „Say yes first, ask
  later” (`demo_seed.dart:592`) to zły sygnał w serwisie randkowym. Zmienić.

### Dokumentacja niezgodna z kodem

- [ ] **P3-3.** `SagittPuppy/README.md` mówi, że nie ma gotowych treści, a kreator
  oferuje pakiet 222 zadań i 101 fraz.
- [ ] **P3-4.** Ten sam plik pisze, że aplikacja „does not control a device”, a ma
  sterowanie zabawkami. Chodzi o to, że nie weryfikuje stanu fizycznego.
- [ ] **P3-5.** Sprzeczności o przypomnieniach: „Windows-only” kontra pełna sekcja o
  Androidzie, a w ustawieniach „Android reminders are not available yet”
  (`main.dart:6200`).
- [ ] **P3-6.** Nieaktualne: „Icons are temporarily omitted”, „99-item catalog” kontra
  113 trofeów, „Flutter 3.13.5” (to wersja Darta).
- [ ] **P3-7.** Kitty README podaje Android id `com.sagittarix.sagitt_kitty`, a build
  używa `com.sagittarix.sagittKitty`.
- [ ] **P3-8.** `PLAN.md` nadal mówi o „Good Boy”, a pakiet, Android id i pliki nadal
  zdradzają starą nazwę (`boy_trainer`, `app.goodboy.trainer`, `good_boy_auto_`).

## 6. Czego brakuje

### Fundamenty

- [ ] **P1-12. Wspólny silnik Puppy i Kitty.** Wydzielić pakiet, np.
  `sagittarix_companion`, a treści, nazwy i różnice przekazywać konfiguracją.
- [x] **P1-13. CI.** Repozytorium nie ma żadnego workflow. **Zrobione 2026-11-20:** `.github/workflows/ci.yml`, analyze i testy sześciu pakietów na Windows. Na start: analyze, testy
  wszystkich pakietów i build web.
- [~] **P1-14. Testy ryzykownych ścieżek:** **Częściowo 2026-11-24:** outbox Doma (czekanie offline, kolejność, odrzucone polecenie bez ponawiania, odłączenie przez suba), kary keyholdera w Puppy i Kitty, neutralny znacznik huba. Panic/safeword, zabawka po panic i merge syncu miały już testy. Zostały PIN, reset, kreator bez animacji i filtr treści w Browser. Pierwotnie: panic, PIN, kary keyholdera, merge syncu
  w puppy, reset, kreator bez animacji, filtr treści w Browser.
- [ ] **P2-9. Szyfrowany eksport i backup** z hasłem.
- [x] **P2-10. Wspólna blokada i prywatność w `sagittarix_core`:** **Wykreślone decyzją autora 2026-11-20:** blokadę aplikacji PIN-em daje sam Android, więc własnej nie rozwijamy. PIN, panic, ukrycie
  podglądu, neutralna nazwa i ikona.
- [ ] **P2-11. Lokalny dziennik błędów.** Wiele `catch (_)` ukrywa awarie.

### Puppy i Kitty

- [ ] **P1-15. Filtr sytuacji przy losowaniu.** Dziś losowanie zna tylko intensywność,
  poziom, limity i wagę. Brakuje: „sam w domu / poza domem / z partnerem”, posiadanego
  sprzętu i dostępnego czasu. Kitty ma ok. 39 zadań wspominających partnera, które
  mogą trafić osobie solo.
- [ ] **P1-16. Godziny bez zadań** dla przydziału, kar i wygaśnięć.
- [ ] **P2-12. Profil granic:** kategorie i motywy na „nigdy”, szanowane przez import,
  łańcuchy i koło.
- [ ] **P2-13. Zdalny keyholder** jako druga osoba z prawdziwą kontrolą.
- [ ] **P2-14. Bezpieczne sesje długie:** okresowy check-in, przypomnienie o higienie
  i bezwarunkowe zakończenie.
- [ ] **P2-15. Blokada nakładek i lektora przy udostępnianiu ekranu** i w trybie
  prezentacji. Dziś przy włączonej opcji jawna fraza może pojawić się na pulpicie.
- [ ] **P3-9. Synchronizacja w tle na Androidzie.**

### SagittBrowser

- [x] **P2-16. Pobieranie, kolekcje offline i eksport/import biblioteki.** **2026-11-20:** eksport i import biblioteki (ulubione, obserwowane, foldery, czarna lista, presety; bez kluczy API; import tylko dopisuje i przechodzi przez twardą blokadę). Pobieranie postów do folderu było już wcześniej. **Kolekcje offline zrobione 2026-11-20:** folder ulubionych (i nieposortowane) można oznaczyć „Keep offline on this device”; pobierają się oryginały, grywalne wideo i podglądy do pamięci aplikacji, siatka, podgląd i odtwarzacz biorą pliki z dysku, usunięte posty znikają z dysku, w ustawieniach stan, zajęte miejsce i „Delete offline files”. Wybór jest per urządzenie, nie synchronizuje się.
- [x] **P3-10. Własne zestawy filtrów** (presety tagów i ocen). **Zrobione 2026-11-20:** zapis wyszukiwania z ocenami przyciskiem przy polu wyszukiwania, chipy presetów na starcie, usuwanie krzyżykiem.

### SagittVelvet

- [x] **P1-17. Rejestracja i onboarding:** dziś jest tylko „Enter the demo”. **Zrobione 2026-11-20 (w makiecie):** „Create your profile” obok demo: nick, data urodzenia (wiek liczony z daty, <18 nie wchodzi), płeć, orientacja, miasto, rola, czego szuka i zasady domu; `register` w kontrakcie `VelvetRepository`, backend musi sprawdzić wiek ponownie.
- [~] **P1-18. Narzędzia bezpieczeństwa:** **Częściowo 2026-11-20 (w makiecie):** zgłoszenia (P1-11), ukrycie statusu online, potwierdzenia odczytu (w obie strony), kto może wysyłać zdjęcia explicit (wszyscy / po rozmowie / nikt). Blokady po stronie serwera czekają na backend. zgłoszenia, blokady na serwerze, kontrola
  kto może pisać i wysyłać zdjęcia, ukrycie statusu online i potwierdzeń odczytu.
- [~] **P2-17. Zgoda w produkcie:** **Częściowo 2026-11-20:** zdjęcie „explicit” w czacie dociera rozmyte, dopóki odbiorca sam nie zdecyduje się spojrzeć; granice na profilu są (U-8). jasne granice na profilu, prośba przed zdjęciem
  intymnym, rozmycie do czasu akceptacji.
- [ ] **P2-18. Backend** jako druga implementacja `VelvetRepository`.

## 7. Czego jest za dużo

- [ ] **P1-19. Duplikacja kodu.** `main.dart` ma 20 865 linii w puppy i 20 374 w kitty,
  a podobieństwo wynosi 96,5%. Bez rozbicia na moduły każda poprawka z tej listy
  będzie robiona dwa razy.
- [ ] **P2-19. Za dużo równoległych systemów nagród:** XP, poziomy, monety, sklep,
  losowane nagrody i kary, wyzwania, serie, zamrożenia, trofea. Zostawić jedną główną
  walutę postępu i jedną walutę do wydawania, a resztę zebrać w jeden ekran.
- [ ] **P2-20. Ręczne trofea.** 99 z 113 w puppy i 100 ze 115 w kitty użytkownik
  zaznacza sam, więc nic nie znaczą. Zamienić część na automatyczne, resztę na
  osobistą listę „do zrobienia”.
- [ ] **P2-21. Ustawienia.** 12 grup w jednej sekcji. Podzielić na proste presety i
  widok zaawansowany.
- [ ] **P2-22. Powtarzalne zadania.** Puppy ma 27 tytułów z „go out”, często różniących
  się jednym elementem (szminka występuje dwa razy prawie tak samo), i 16 typu „Write…”.
  Kitty ma 12 „Write…”. Połączyć w szablony ze zmiennymi.
- [ ] **P2-23. Kategoria Public jest myląca.** Duża część to pisanie po ciele albo
  zadania w domu. Rozdzielić „wyjście”, „ślad na ciele” i „w domu”.
- [ ] **P3-11. Frazy puppy mają tylko jedną kategorię** („Sissy Trigger”, 101 sztuk),
  przez co filtry kategorii nic nie dają.
- [ ] **P3-12. Śmieci w repozytorium.** `SagittPuppy/..Podstawy` to 53 śledzone pliki
  starego szablonu, a `..Bazy` powiela pakiety z `assets/packs`.
- [ ] **P3-13. Kitty używa wielu tych samych grafik co puppy:** 26 z 37 plików w
  `assets/ui` jest identycznych.

## 8. Czy aplikacje są zbyt ugrzecznione

**Tak, ale głównie w działaniu, nie w słownictwie.** Tytuły są ostre. Łagodne są
ustawienia domyślne, konsekwencje i opisy zadań. SagittVelvet jest natomiast
ugrzeczniony w całości, a SagittBrowser ma problem odwrotny: brakuje mu dolnej
granicy.

### Co łagodziło Puppy i Kitty w chwili analizy

Pierwsze wiersze i pominięcie zostały już zmienione przez profil Hard.

| Mechanizm | Stan dziś | Skutek |
|---|---|---|
| Maksymalna intensywność | domyślnie 3 | ukryte 97 z 222 zadań puppy (44%) i 129 z 326 kitty (40%) |
| Kreator | nie pyta o intensywność | użytkownik może nie wiedzieć, że ostrzejsza część istnieje |
| Start | poziom 1, intensywność 1-2 | w puppy 41 ze startowych 75 zadań to Feminization, głównie makijaż i ubiór |
| Tempo | 500 XP na poziom, ok. 17 XP za zadanie | około 30 zadań do poziomu 2 przy domyślnym celu 1 dziennie |
| Pominięcie | bez XP i bez kary | taniej pominąć, niż pozwolić wygasnąć, bo wygaśnięcie zabiera XP |
| Kary za pominięcie, wygaśnięcie, opuszczony dzień | domyślnie wyłączone | brak presji |
| Losowa nagroda po zadaniu | szansa 0 | system nagród jest niewidoczny, dopóki ktoś go nie znajdzie |
| Bonus serii | domyślnie wyłączony | seria mało znaczy |
| „Choose another” | prowadzi do listy zadań | losowanie łatwo ominąć |

### Ostry tytuł, grzeczny opis

Udział zadań z mocnym słownictwem. Liczone prostą listą słów, więc są to wartości
orientacyjne.

| Kategoria | Puppy: tytuł / opis | Kitty: tytuł / opis |
|---|---|---|
| Humiliation | 94% / 62% | 93% / 42% |
| Oral | 100% / 14% | 71% / 7% |
| Sex | 100% / 27% | 80% / 6% |
| Punishment | 100% / 20% | 68% / 6% |
| Anal | 85% / 47% | 75% / 18% |
| Degradation | 50% / 0% | 50% / 8% |

Tytuł rozkazuje, a opis brzmi jak instrukcja obsługi. W kitty dodatkowo dziewięć
kategorii ma 0% mocnego słownictwa w tytułach, a Aftercare i Pelvic Floor wpadają do
tego samego losowania co zadania hardcore, co psuje nastrój.

### Propozycje

- [x] **U-1. Profile:** domyślnie Hard, przełączenie na Extreme w kreatorze i
  ustawieniach. Bez profilu Soft, na życzenie autora. Tabela powyżej opisuje stan
  sprzed tej zmiany.
- [ ] **U-2. Tryb Strict jednym przełącznikiem:** kara za pominięcie i wygaśnięcie,
  konsekwencja za opuszczony dzień, ograniczone przelosowania, wyższy cel dzienny.
  Safeword, pauza i cisza nocna zawsze pozostają dostępne.
- [ ] **U-3. Szybsza ścieżka dla doświadczonych:** możliwość startu od wyższego poziomu
  albo odblokowania zakresu intensywności.
- [x] **U-4. Rozdzielić polecenie od bezpieczeństwa.** **Zrobione 2026-11-20:** pole `safety` w zadaniu (pakiet, edytor, kopiowanie, „Update starter texts”), pokazywane pod opisem małym drukiem z ikoną. Nowe pole `safety`: opis może
  być w tonie aplikacji, a zasady są osobno, zawsze widoczne pod ikoną.
- [x] **U-5. Przepisać opisy Oral, Sex, Punishment, Anal i Degradation** **Zrobione 2026-11-20:** 57 opisów w Puppy i 73 w Kitty w tonie tytułów; zasady bezpieczeństwa w `safety`; istniejące instalacje przez „Update starter texts”. tak, by miały
  ton tytułów, po wcześniejszym ustaleniu słownika i granic.
- [x] **U-6. Wyjąć Aftercare i Pelvic Floor z losowania** **Zrobione 2026-11-20:** Kitty nie losuje tych kategorii; zostają w bibliotece, aftercare jest po sesji, dno miednicy ma tryb Pelvic Flow. do osobnych trybów.
- [ ] **U-7. Ostrzejszy język interfejsu w wybranym profilu:** powitania, komunikaty
  ukończenia i porażki. Neutralne pozostają tryb neutralny i powiadomienia prywatne.
- [x] **U-8. Velvet: przestać udawać randki przy winie.** **Częściowo zrobione 2026-11-20:** rola (Dom/sub/Switch/Curious), 26 kinków i twarde granice na profilu i w edytorze, % dopasowania na karcie i profilu, kolizje z granicami, filtry po roli, kinkach i „hide clashes”, typy spotkań Straight to bed, Hotel room, Play session, Kink club night. Teksty i opisy profili demo bez zmian (decyzja autora). Dziś spotkania to Drinks,
  Dinner czy Board games, a profile mówią o jazzie i gotowaniu. Dodać dla dorosłych:
  intencje, preferencje i kinki, twarde granice, dopasowanie po nich, odważniejsze opisy
  i typy spotkań. Galerie prywatne zostają za zgodą. Grafiki demo mogą pozostać
  sylwetkami dorosłych.
- [ ] **U-9. Decyzja autora: słowo „Fag” w 2 zadaniach puppy.** Kitty celowo tego nie
  ma. Jeśli ma zostać, powinno być za osobną zgodą w profilu granic.

### Czego nie luzować

Tych granic nie traktuję jako ugrzecznienia i nie będę ich osłabiać:

- żadnych dzieci ani motywów dziecięcych w kontekście seksualnym, także w rysunkach;
- żadnego angażowania osób, które się nie zgodziły, ani obnażania się przed obcymi;
- duszenie i ograniczanie oddechu oraz samookaleczanie pozostają poza pakietami;
- safeword i natychmiastowe wyjście działają zawsze i bez kary;
- zadania w miejscach publicznych nie powinny prowadzić do wykroczeń. Warto ponownie
  przejrzeć w kitty „Touch yourself in a public toilet” i „Cum in a parked car”.

## 9. Proponowana kolejność

1. **Granice i bezpieczeństwo:** P0-1, P0-4, P0-5 (P0-2 zamknięte decyzją autora).
2. **Prywatność:** P0-6, P0-7, P0-9, potem P0-8.
3. **Szybkie błędy:** P1-1, P1-2, P1-3, P1-4, P1-5, P1-6, P1-8, P1-10.
4. **Fundament:** testy i CI (P1-13, P1-14), następnie wspólny silnik (P1-12, P1-19).
5. **Charakter aplikacji:** U-2 do U-7 oraz filtr sytuacji P1-15.
6. **Velvet:** U-8, potem P1-17, P1-18 i backend, dopiero wtedy prawdziwi użytkownicy.
7. **Porządki:** nadmiar systemów, ustawienia, dokumentacja i repozytorium.
