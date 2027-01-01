# Gotowe pola do formularza na stronie (Dawid Roliński | Redakcja)

- **Tytuł:** `Private AI Workstation — od 8K do 128K na RTX 5070 Ti`
- **Adres wpisu:** `private-ai-workstation`
- **Krótki opis na karcie:** `Sześć profili kontekstu, lokalna obsługa PDF i licznik tokenów. Sprawdziłem, ile pamięci zostaje przy 128K na karcie 16 GB.`
- **Kategoria:** `AI / Self-hosting`
- **Tagi po przecinku:** `local-llm, privacy, gpu, windows, powershell`
- **Technologie po przecinku:** `llama.cpp, Qwen3.5-9B, Open WebUI, PowerShell 7, C#, WinForms, CUDA`
- **Środowisko:** `Laboratorium`
- **Grafika karty:** `Serwery` (lub odpowiednia dla AI/serwera lokalnego)
- **Kolejność:** `100`
- **Adres repozytorium GitHub:** https://github.com/r0lo16/private-ai-workstation./pull/1
- **Informacja do potwierdzenia (opcjonalna):** `Wyniki pochodzą z syntetycznego benchmarku na RTX 5070 Ti (16 GiB VRAM).`
- **Schemat • jeden węzeł na linię, nazwa | opis:**
```text
Użytkownik | Przeglądarka (127.0.0.1)
Panel | Open WebUI (18090)
Silnik | llama-server CUDA (18089)
Model | Qwen3.5-9B Q5_K_M
Kontroler | Private AI Tray + PowerShell 7
```

---

## TEKST MARKDOWN

## Od 32K do 128K na jednej karcie

Czy na RTX 5070 Ti z 16 GB VRAM warto ustawić 128K na stałe? W moim teście model odnalazł trzy wskazane wartości wśród 98 329 tokenów wejścia. Przy najniższym odczycie pozostało jednak tylko 182 MiB ponad przyjęty próg 2048 MiB. Dlatego do zwykłych rozmów zostawiłem 32K, a 128K oznaczyłem jako eksperymentalne.

## Jak działa stanowisko

Na Windows 11 uruchamiam sesję ręcznie z ikony Tray. PowerShell sprawdza SHA-256 silnika i modelu, właścicieli portów, odrzucenie zapytań bez klucza oraz rozmiar kontekstu zgłaszany przez serwer. llama.cpp udostępnia API na 127.0.0.1:18089, a Open WebUI działa na 127.0.0.1:18090. Po zatrzymaniu kontroler sprawdza zwolnienie portów i powrót wolnej pamięci GPU do poziomu sprzed sesji z tolerancją 512 MiB.

W wersji 1.3.0-dev4 mogę wybrać Fast 8K, Standard 16K, Long 32K, Extended 64K, Advanced 96K lub Ultra 128K. Przed startem wybieram też tryb Thinking. Domyślnie jest wyłączony.

## Co pokazały pomiary

Ryzen 7 5700X, 64 GB RAM, RTX 5070 Ti, llama.cpp b13368 i Qwen3.5-9B Q5_K_M. W każdej próbie użyłem pamięci KV w FP16 i wypełniłem około 75% okna. Test działał bez Open WebUI.

| Profil | Tokeny wejścia | Generacja (tok/s) | Minimum wolnej VRAM (MiB) |
| --- | ---: | ---: | ---: |
| 32K | 24 605 | 102,45 | 5383 |
| 64K | 49 175 | 91,62 | 4343 |
| 96K | 73 759 | 84,13 | 3287 |
| 128K | 98 329 | 76,89 | 2230 |

Wszystkie cztery próby zakończyły się poprawnym odczytem trzech wartości, zwolnieniem portów i odzyskaniem VRAM. To pojedyncze pomiary z różną długością wejścia. Nie sprawdzałem w nich jakości odpowiedzi przy pełnym oknie ani częstości halucynacji.

## PDF i licznik tokenów

Panel przekazuje wyodrębniony tekst dokumentów do rozmowy bez modelu embeddingowego. Sprawdziłem przesłanie czterech PDF-ów. Skany wymagają osobnego OCR. Po odpowiedzi panel pokazuje wykorzystanie kontekstu. W jednej rozmowie 23 215 tokenów wejścia i 6179 odpowiedzi zajęło 29 394 z 98 304 tokenów. Pozostałe 68 910 to stan po tej odpowiedzi. Kolejne załączniki też zużyją miejsce.

## Gdzie kończy się ten etap

W zadaniu programistycznym model trafnie wybrał największy dopuszczalny profil, ale wygenerowana funkcja zwracała inny format danych, niż zakładał jej własny test. Dlatego kod z odpowiedzi sprawdzam osobno.

Prace wstrzymałem na wersji rozwojowej 1.3.0-dev4. Do sprawdzenia po powrocie pozostaje między innymi dłuższa praca z Open WebUI i profilem Ultra.

[Kod, instrukcje i testy na GitHubie](https://github.com/r0lo16/private-ai-workstation./pull/1)
