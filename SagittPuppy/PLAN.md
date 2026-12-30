# Good Boy — plan dokończenia aplikacji

> **⏸ Wstrzymane od 2026-11-25:** otwarte punkty tego planu są do wdrożenia w przyszłości (patrz `PLAN.md` w katalogu głównym).

Źródła: `..Bazy/` (zadania, frazy, trofea), `..Podstawy/functionalities.json` (brief produktu).
Kolejność = kolejność wdrażania. Status: ☐ do zrobienia · ◐ w trakcie · ☑ zrobione.

## Zrobione wcześniej ☑
- F1 Kopia zapasowa, przywracanie, reset bazy.
- F2 Spójne selektory (pigułki, szklane listy rozwijane).
- F3 Okno Windows bez ramki, własne przyciski, F11.
- F4 Zewnętrzne strony w Akademii (WebView2) + Sync zapisu Sissy Academy.
- F5 Biblioteka zadań: wyszukiwarka, filtry, masowe akcje, aktualizacja przy imporcie.

## G1. Ikony i porządki ☑
- Ikony w nawigacji, na kafelkach statystyk i w hubie.
- Usunięcie nieaktualnych napisów „planned/not implemented”.

## G2. Trofea automatyczne ☑
- 5 trofeów śledzonych z `..Bazy/achivements.json` + kamienie milowe (zadania, seria, poziom, XP, chastity, Akademia).
- Automatyczne odblokowanie (przełącznik w ustawieniach, domyślnie włączony) z efektem „odblokowano”.

## G3. Frazy v2 + harmonogram ☑
- Model frazy: kategoria, intensywność, waga, okno godzinowe, pokazywanie w banerze / powiadomieniu.
- Import `..Bazy/triggers.json` (mapowanie pól).
- Rotacja frazy na ekranie głównym (ważone losowanie, limit intensywności i poziomu).
- Harmonogram: aktywne godziny, cisza nocna, limit na godzinę, minimalny odstęp; powiadomienia Windows.

## G4. Windows: zasobnik i start ☑
- Ikona w zasobniku: zamknięcie chowa do zasobnika; menu (pokaż, następna fraza, +Leaked, +Cock Mind, zakończ).
- Uruchamianie przy logowaniu (przełącznik).

## G5. Przebieg zadania ☑
- Animowana ruletka przy losowaniu, efekt awansu poziomu.
- Dźwięki ukończenia: import własnych plików, podgląd, włącz/wyłącz.

## G6. Postępy ☑
- Porównania tydzień do tygodnia i miesiąc do miesiąca, skuteczność (ukończone vs pominięte/wygasłe).
- Historia z filtrem wyniku (completed / skipped / expired).

## G7. Locked Up v2 ☑
- Tryb sesji, korek (stan, rozmiar), elementy stroju i zapisane zestawy, czas poza domem.
- Udokumentowane zasady XP za sesję, historia sesji.

## G8. Trening ☑
- Tryby treningowe: Keep the Beat (metronom), Hold Challenge, Reach the Count, Edging timer.
- Dzienny trening z serią, rekordy osobiste, XP po potwierdzeniu.
- Widok celów zaimportowanych z Sissy Academy.

## G9. Library + grafiki na panelach ☑
- Sekcja Library: foldery z mediami, feed pionowy jak TikTok (wideo przez media_kit, zdjęcia), ulubione, filtry, losowo/po kolei.
- Źródła jako interfejs (`_MediaSource`) — miejsce na zewnętrzne biblioteki.
- Banery z grafiką zestawu na każdej sekcji; karty Library i Training w hubie.

## G10. Grafiki ☑
- `card_library`, `card_training`, `card_settings` w obu zestawach (Places / Objects).
- Grafiki kategorii trofeów (`assets/ui/trophies/`), wyszarzone dla zablokowanych.

## G11. Tryb immersyjny ☑
- Trening z tłem z Library (filmy i zdjęcia na zmianę), przyciemnienie, wyjście w każdej chwili.

## G12. Urządzenia (Intiface Central) ☑
- Opcjonalne, domyślnie wyłączone: połączenie z Intiface Central (protokół Buttplug v3 przez WebSocket).
- Lista urządzeń, test, limit mocy, globalny STOP; Keep the Beat = impuls na każde uderzenie, Edging = stała wibracja poza przerwą.
- Rozłączenie, pauza, koniec lub wyjście zawsze zatrzymuje urządzenia.

## G13. Przypomnienia w tle ☑
- Wspólny planer: frazy (wg harmonogramu), koniec zadania za 5 min, nowe zadanie, codzienny check-in.
- Android / iOS: plan na 3 dni oddany systemowi (`flutter_local_notifications`, alarmy niedokładne, przeżywają restart telefonu), odświeżany przy otwarciu i każdej zmianie.
- Windows: praca w zasobniku, start przy logowaniu ukryty (`--background`), popup w rogu ekranu (okno zamienia się w małą kartę zawsze na wierzchu), powiadomienie Windows lub oba; w otwartej aplikacji karta wsuwa się w rogu.

## G14. Synchronizacja urządzeń (LAN) ☑
- Komputer z Windows jako hub (HTTP w sieci lokalnej, port 47123, wykrywanie UDP 47124); telefon i inne komputery jako klienci.
- Parowanie jednorazowym kodem (5 min), potem stały klucz 256-bit; cały ruch szyfrowany AES-GCM.
- Scalanie po stronie klienta (3-way merge względem ostatniego wspólnego stanu): rekordy po ID, usunięcia się propagują, XP i liczniki dnia sumują przyrosty z obu stron, reszta „nowsza zmiana wygrywa”.
- Ustawienia per urządzenie (Library, zabawki, dźwięki, okno, styl przypomnień) nie są synchronizowane.
- Auto-sync: przy starcie, po zmianach, co 5 min i po powrocie do aplikacji.

## G15. Lovense Remote + panel sterowania ☑
- Drugi backend zabawek: Lovense Remote (Game Mode, lokalne API `/command`, HTTPS `*.lovense.club:30010` z fallbackiem na HTTP `:20010`), obok Intiface Central — wspólny interfejs `_ToyHub`.
- Lista zabawek z baterią i funkcjami; każda funkcja (Vibrate, Rotate, Pump, Thrusting, Suction…) skalowana do swojego zakresu.
- Panel „Toy control”: wzorce Steady / Pulse / Wave / Heartbeat / Escalate / Tease, intensywność (w ramach limitu mocy), tempo, timer, STOP; wyjście zawsze zatrzymuje.
- Opcjonalny „reward buzz” po ukończonym zadaniu.

## Runda H — rozwój (kolejność wdrażania)

### H1. Przed codziennym używaniem ☑
- Identyfikator aplikacji `app.goodboy.trainer` (Android, iOS); w exe „GoodBoy” zamiast „com.example” + automatyczne skopiowanie danych Windows do nowego folderu (`%APPDATA%\GoodBoy\Good Boy`, stary plik zostaje).
- Codzienna automatyczna kopia zapasowa (7 dni), lista kopii i przywracanie jednym kliknięciem; przed przywróceniem zapisywany jest bieżący stan.
- Blokada PIN-em (4–8 cyfr, hash z solą), ponowna blokada po czasie nieobecności, Windows Hello / odcisk palca, ochrona przed zgadywaniem.
- Panic key Ctrl+Shift+Space (globalny w Windows) i pozycja w menu zasobnika: stop zabawek, zamknięcie przypomnień, ukrycie i blokada.
- Powiadomienia Androida jako „prywatne” (bez treści na ekranie blokady); przypomnienia bez treści, gdy aplikacja jest zablokowana.
- Kreator pierwszego uruchomienia: imię, kolor, pakiet startowy (222 zadania, 101 fraz w `assets/packs/`), przypomnienia, PIN.
- Instalator Windows (Inno Setup, instalacja bez uprawnień administratora): `tool/build_installer.ps1` → `build/installer/GoodBoySetup-*.exe`.
- Naprawa buildów Windows przy przełączaniu debug ↔ release (`windows/flutter/remove_unpack_stamps.cmake`).

### H2. Zadania v2 ☑
- Zadania zaplanowane (dni tygodnia + godzina): przydzielane o czasie (do 6 h spóźnienia), poza losowaniem; przypomnienia na telefonie.
- Dowód wykonania: zdjęcie (aparat na telefonie, plik na PC, podgląd w historii) albo minimalny czas przed zaliczeniem.
- Łańcuchy: po ukończeniu od razu przydzielane jest wskazane zadanie.
- Wzorzec zabawki przypisany do zadania (przycisk na karcie zadania).

### H3. Keyholder (Chastity v3) ☑
- Losowy czas zwolnienia z zakresu, opcjonalnie ukryty; koło fortuny raz dziennie (±czas, zadanie); kara za pominięte/wygasłe zadanie.
- Przerwa higieniczna (15 min, raz dziennie; spóźnienie = kara); PIN keyholdera do wcześniejszego zwolnienia; awaryjne zwolnienie zawsze dostępne (bez XP, w logu).
- Bonus +50 XP za dotrwanie; przypomnienie o czasie zwolnienia.

### H4. Conditioning ☑
- Mantra: przepisywanie frazy N razy (XP za linie i dokładność, liczy się do serii treningów).
- Błyski fraz na pulpicie Windows (gdy aplikacja w zasobniku): przezroczysty dla kliknięć pasek u góry ekranu na 3 s, wg harmonogramu fraz.
- Lektor (systemowy TTS) dla przypomnień, błysków i Mantry.

### H5. Grywalizacja v2 ☑
- Monety (5 + intensywność za zadanie, nagrody z wyzwań), 3 wyzwania dzienne i 2 tygodniowe, sklep z własnymi nagrodami i historią zakupów.
- Streak freeze (60 monet) używany automatycznie za wczorajszy dzień; heatmapa aktywności z 6 miesięcy.

### H6. Media + zabawki ☑
- `film.funscript` obok `film.mp4` steruje zabawką w rytm wideo w feedzie Library (prędkość ruchu → moc, w ramach limitu).

### H7. Widżety ☑
- Mini-panel Windows (przycisk w pasku okna lub menu zasobnika): bieżące zadanie, odliczanie, liczniki; zawsze na wierzchu, przeciągany.
- Widżet Androida: zadanie, poziom, postęp dnia, seria, monety (prywatny tekst przy PIN-ie lub trybie neutralnym).

### Później
- Konto w chmurze (furtka gotowa — patrz niżej), zdalny keyholder, synchronizacja w tle na Androidzie.

## Furtka: konto w chmurze ☐ (na przyszłość)
- Zdalne źródło to interfejs `_SyncRemote` (`pull()` → stan + wersja, `push(stan, ifVersion)` → nowa wersja lub konflikt). Serwer niczego nie scala — tylko przechowuje stan z numerem wersji.
- Chmura = nowa klasa `_CloudRemote` + rodzaj `'cloud'` w `_SyncRemoteInfo.remote()` + logowanie. Merge, bazy i UI listy połączeń zostają bez zmian.
