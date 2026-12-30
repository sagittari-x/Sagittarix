# Grafiki do lekcji Akademii

Ten folder jest przeznaczony wyłącznie na grafiki wbudowane w aplikację jako
zasoby Fluttera. Standardowe kursy mają być importowane jako kompletne pakiety
`.gbacademy`; ich grafiki powinny znajdować się wewnątrz pakietu, a nie być
dodawane do zasobów aplikacji.

## Nazewnictwo

Dla wbudowanych grafik używaj formatu:

```text
<kurs>__<lekcja>__<numer>.<rozszerzenie>
```

Przykład:

```text
insertion-mechanics__anal-basics__01.webp
insertion-mechanics__anal-basics__02.webp
```

- `kurs` i `lekcja` to krótkie, jednoznaczne identyfikatory (slugi), a nie
  wyświetlane tytuły. Pisz małymi literami ASCII; oddzielaj wyrazy myślnikami.
- Używaj podwójnego podkreślenia (`__`) wyłącznie do oddzielenia kursu,
  lekcji i numeru grafiki.
- Numeruj grafiki dla lekcji od `01`, bez pomijania numerów. `01` jest okładką,
  kolejne numery oznaczają dodatkowe ilustracje.
- Preferuj format WebP (`.webp`). Dozwolone są także `.png`, `.jpg` i `.jpeg`.
  Rozszerzenie zapisuj małymi literami.
- Identyfikatory powinny pozostać niezmienne po zmianie tytułu lekcji. Nie
  używaj spacji, polskich znaków, dat ani losowych nazw.

## Grafiki w importowanych kursach

Pakiet kursu powinien zawierać katalog `media/`. Manifest kursu powinien
wskazywać ścieżkę każdej grafiki bezpośrednio przy stabilnym identyfikatorze
lekcji, np. `media/anal-basics__01.webp`. Nazwa pliku jest wskazówką dla osób
tworzących pakiet, ale to manifest przypisuje grafikę do lekcji. Dzięki temu
zmiana tytułu lekcji ani kolejności plików nie zmieni ich powiązań.

## Ważne: obecny stan aplikacji

Obecna Akademia obsługuje własne kursy i moduły, ale nie ma jeszcze osobnego
modelu lekcji, formatu pakietów kursów ani mechanizmu przypisywania i
wyświetlania ich grafik.
Dodanie pliku do tego folderu samo w sobie nie pokaże go w aplikacji. Przy
wdrażaniu widoku lekcji trzeba dodać stabilne identyfikatory kursu i lekcji
oraz połączyć je z powyższą konwencją nazw. Folder jest już zadeklarowany jako
zasób Flutter, więc dodane tu pliki graficzne będą dołączane do aplikacji.
To inne zastosowanie niż media kursów importowanych po instalacji.

## Struktura użyta na stronie referencyjnej

Strona Akademii prezentuje wybór kierunku, zakładki kursów, numerowaną listę
modułów oraz sekcję egzaminów końcowych. W naszej aplikacji istnieje na razie
tylko katalog kursów i modułów; kierunki, lekcje, egzaminy i widok grafik
pozostają do zaprojektowania.
