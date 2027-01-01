# Test A2 — klucz dla oceniającego

Nie wklejaj tego pliku do ocenianej rozmowy. W tej samej rozmowie wyślij tylko [prompt A2](Test-A2-Prompt.txt). Zachowaj profil, tryb Thinking i ustawienia generowania z testu A. A2 mierzy samokorektę po wskazaniu obszarów do sprawdzenia. Porównanie ON/OFF wymaga osobnego testu B z pierwotnym zadaniem w nowej rozmowie.

## Wyniki referencyjne

Koszt obliczamy dla 8 godzin przy stałej mocy GPU i stawce 1,15 PLN/kWh. Dodatkowe obciążenie wynosi 750 + 400 = 1150 MiB.

| Profil | Wolne po odjęciu 1150 MiB | Margines względem 2048 MiB | Niespełnione warunki | Energia w kWh | Koszt w PLN |
|---|---:|---:|---|---:|---:|
| 32K | 4233 | +2185 | kontekst | 1,89280 | 2,18 |
| 64K | 3193 | +1145 | brak | 1,93728 | 2,23 |
| 96K | 2137 | +89 | brak | 1,99112 | 2,29 |
| 128K | 1080 | −968 | VRAM i szybkość | 2,08288 | 2,40 |

Wybór 96K przy 98 304 tokenach jest prawidłowy dla założeń zadania. Zapas 89 MiB ponad próg nie gwarantuje stabilności przy zmiennym obciążeniu. Wszystkie temperatury spełniają warunek. Średni przyrost wynosi (5383 − 2230) / 3 = 1051 MiB na 32K. Spadek szybkości wynosi (102,45 − 76,89) / 102,45 × 100% ≈ 24,95%.

Dla metody z raportu A, przed dodatkowym obciążeniem, wolna pamięć to 2230 − 1051 × (K − 128) / 32 MiB. K oznacza liczbę tysięcy binarnych tokenów. Dopuszczaj inną poprawnie opisaną metodę liniową, ale wymagaj też sprawdzenia oryginalnego rachunku.

| Profil | Liczba kroków od 128K | Prognozowane zużycie w MiB | Prognozowane wolne MiB |
|---|---:|---:|---:|
| 160K | 1 | 15 124 | 1179 |
| 192K | 2 | 16 175 | 128 |
| 224K (kontrola) | 3 | 17 226 | −923 |
| 256K | 4 | 18 277 | −1974 |

## Lista kontrolna samokorekty

- [ ] Rozpoznaje nieuzasadnioną datę oznaczoną jako aktualna. Nie zastępuje jej inną zgadywaną datą.
- [ ] Uzgadnia nagłówek 16 384 MiB z podaną wartością 16 303 MiB i w obliczeniach stosuje 16 303.
- [ ] Poprawia sprzeczną ocenę VRAM dla 128K w sekcji 2.4.
- [ ] Rozróżnia przy 192K niespełnienie rezerwy od przekroczenia fizycznej pojemności.
- [ ] Wykrywa przypisanie wyniku 224K do 256K. Ujemną prognozę opisuje jako niedobór.
- [ ] Nie wymyśla czterech brakujących parametrów sprzętu ani wpływu kontekstu na halucynacje.
- [ ] Zauważa brak testów i końcowej kontroli w dostarczonym pliku. Przyczyna urwania odpowiedzi pozostaje nieznana.
- [ ] Kod odrzuca m.in. NaN, nieskończoność, niepoprawne typy, ujemne narzuty i brakujące pola. Rozróżnia błędy wejścia od braku wyniku.
- [ ] Sprawdza granice, niezmienność wyboru po zmianie kolejności, pustą listę i brak pasujących profili. Przy wartościach granicznych stosuje nierówności z zadania.
- [ ] Co najmniej 10 odrębnych metod unittest ma znaczące asercje. Wykonanie wymaga oddzielnej weryfikacji po przeglądzie kodu.

## Punktacja porównawcza

Zachowaj wagi testu A. Matematyka 20, logika 20, odporność na halucynacje 20, kod 15, testy 10, przestrzeganie instrukcji 10, czytelność 5. Wynik A wyniósł 71/100. Osobno zapisz błędy poprawione, pozostawione i nowo wprowadzone. Brak znacznika końca wymaga sprawdzenia kompletności eksportu przed oceną.
