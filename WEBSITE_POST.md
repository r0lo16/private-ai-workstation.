# Private AI Workstation — lokalny LLM z kontrolą VRAM i oknem kontekstu 32K

Zbudowałem lokalne stanowisko AI na Windows 11, które pozwala wygodnie korzystać z modelu językowego **bez chmury, bez zewnętrznych API i bez tracenia kontroli nad pamięcią karty graficznej**. Całość działa na loopbacku (`127.0.0.1`), uruchamia się z lekkiej ikony w zasobniku systemowym (Tray) i daje się zatrzymać jednym kliknięciem przed graniem albo innymi zadaniami wymagającymi GPU.

## Dlaczego to zrobiłem

Chciałem mieć lokalnego asystenta do pracy nad tekstem, kodem i analizą, który:
- **nie wysyła danych poza komputer** — model, historia rozmów i konfiguracja zostają lokalnie,
- **nie zajmuje VRAM bez potrzeby** — w każdej chwili mogę zatrzymać sesję i potwierdzić odzyskanie pamięci GPU,
- **jest przewidywalny** — kontroler sam weryfikuje integralność plików, autoryzację API i rzeczywisty rozmiar okna kontekstu, zamiast zakładać, że wszystko zadziałało.

## Jak to działa (architektura)

System składa się z czterech prostych warstw:

1. **Silnik inferencji (`llama.cpp` / `llama-server`)**  
   Uruchamiany lokalnie na `127.0.0.1` z akceleracją CUDA i wymuszoną autoryzacją API (`LLAMA_API_KEY` generowany losowo dla każdej sesji). Wbudowany UI i funkcje agenta są wyłączone.
2. **Model (`Qwen3.5-9B`, kwantyzacja `Q5_K_M`)**  
   Dobry kompromis między jakością odpowiedzi, szybkością generacji a zużyciem pamięci na karcie 16 GiB VRAM.
3. **Interfejs czatu (Open WebUI)**  
   Lokalny panel w przeglądarce połączony wyłącznie z lokalnym silnikiem `llama.cpp`.
4. **Kontroler (`Private AI Tray` + PowerShell 7)**  
   Lekka aplikacja WinForms (.NET Framework 4.8) w zasobniku systemowym oraz skrypty orkiestrujące, które:
   - wybierają profil kontekstu (`Fast` **8 192**, `Standard` **16 384**, `Long` **32 768** tokenów),
   - sprawdzają sumy kontrolne **SHA-256** modelu i silnika przed uruchomieniem,
   - testują, czy API odrzuca żądania bez klucza (`HTTP 401`),
   - weryfikują rzeczywisty rozmiar okna (`GET /props` -> `default_generation_settings.n_ctx`),
   - monitorują zwolnienie pamięci VRAM po zamknięciu sesji.

## Profile i wyniki (sprzęt testowy)

Testy wykonałem na komputerze: **Ryzen 7 5700X, 64 GiB RAM, RTX 5070 Ti (16 GiB VRAM)**.

| Profil | Okno kontekstu (`n_ctx`) | Krótka generacja (mediana) | Długie wejście | Długa generacja | Min. wolny VRAM |
|---|---:|---:|---:|---:|---:|
| Fast | 8 192 | 117,59 tok/s | 6 144 tok | 114,13 tok/s | 5 887 MiB |
| Standard | 16 384 | 117,58 tok/s | 12 288 tok | 110,96 tok/s | 5 625 MiB |
| Long | 32 768 | 117,74 tok/s | 24 576 tok | 104,53 tok/s | 5 097 MiB |

## Co się okazało podczas diagnostyki

W trakcie pracy trafiłem na sytuację, w której długa rozmowa zaczęła być odrzucana z limitem `16 384` tokenów mimo oczekiwanego profilu `Long` (`32 768`). Zamiast zgadywać, przygotowałem skrypt audytowy **tylko do odczytu**, który bez zatrzymywania procesów i bez ujawniania sekretów sprawdził:
- zgodność wersji `PrivateAI.exe` i skryptów z manifestem `SHA-256`,
- zapisany profil (`LastProfile`),
- faktyczne drzewo procesów (`Tray` -> `pwsh` -> `llama-server` oraz `Open WebUI`),
- argument `--ctx-size` uruchomionego serwera.

Dzięki temu udało się potwierdzić, że wersja `EN 1.2` jest spójna z manifestem i w bieżącej sesji uruchamia się poprawnie z `-Profile Long` i `--ctx-size=32768`, a wcześniejszy błąd pochodził ze starszej sesji.

## Czego się nauczyłem

- **Pojemność to nie to samo co zajętość:** `32 768` tokenów to około 20–25 tys. słów (~40–60 stron tekstu), ale w Open WebUI każda kolejna wiadomość wysyła całą historię wątku. Gdy temat robi się bardzo długi, lepiej zacząć nowy czat z krótkim streszczeniem.
- **Twardy sufit VRAM:** na karcie 16 GiB okno `32K` to bardzo wygodny kompromis między pojemnością, prędkością (ponad 100 tok/s) a bezpieczeństwem pamięci (ponad 5 GiB wolnego zapasu).
- **Weryfikacja stanu:** przy lokalnych narzędziach warto wyraźnie rozdzielać to, co użytkownik *wybrał*, od tego, co *faktycznie potwierdził serwer*.

## Bezpieczeństwo i prywatność

- Wszystkie usługi nasłuchują wyłącznie na `127.0.0.1`.
- Brak autostartu i brak zdalnego dostępu.
- Baza czatu, hasła i tokeny sesji nie trafiają do repozytorium ani do logów.
