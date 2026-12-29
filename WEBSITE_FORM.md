# Gotowe pola do formularza na stronie (Dawid Roliński | Redakcja)

- **Tytuł:** `Private AI Workstation — lokalny LLM z kontrolą VRAM i oknem 32K`
- **Adres wpisu:** `private-ai-workstation`
- **Krótki opis na karcie:** `Lokalne stanowisko AI na Windows 11 z llama.cpp, Open WebUI i kontrolerem Tray, które działa wyłącznie na 127.0.0.1 i zwalnia VRAM jednym kliknięciem.`
- **Kategoria:** `AI / Self-hosting`
- **Tagi po przecinku:** `local-llm, privacy, gpu, windows, powershell`
- **Technologie po przecinku:** `llama.cpp, Qwen3.5-9B, Open WebUI, PowerShell 7, C#, WinForms, CUDA`
- **Środowisko:** `Laboratorium`
- **Grafika karty:** `Serwery` (lub odpowiednia dla AI/serwera lokalnego)
- **Kolejność:** `100`
- **Adres repozytorium GitHub:** *(wklej link po utworzeniu repozytorium)*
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

```markdown
## Problem i cel

Chciałem uruchamiać lokalny model językowy na Windows 11 **bez chmury, zewnętrznych API i telemetrii**, a jednocześnie zachować pełną kontrolę nad pamięcią karty graficznej (16 GiB VRAM). Celem było stworzenie lekkiego stanowiska, które:

- działa wyłącznie na loopbacku (`127.0.0.1`),
- pozwala wybrać rozmiar okna kontekstu (`8K` / `16K` / `32K`),
- przed startem panelu weryfikuje integralność plików, autoryzację API i realny rozmiar kontekstu,
- zatrzymuje sesję jednym kliknięciem i sprawdza odzyskanie pamięci VRAM.

## Architektura

Całość rozdzieliłem na lekkie warstwy działające lokalnie:

- **Private AI Tray** (`C#`, WinForms, `.NET Framework 4.8`) — ikona w zasobniku systemowym do wyboru profilu, uruchamiania i bezpiecznego zatrzymywania sesji.
- **Orkiestracja** (`PowerShell 7`) — skrypty startowe, zatrzymujące i audytowe (tylko do odczytu).
- **Silnik inferencji** (`llama.cpp` / `llama-server`, CUDA) — nasłuch na `127.0.0.1:18089` z wymuszoną autoryzacją `Bearer` i losowym kluczem generowanym dla każdej sesji.
- **Model** (`Qwen3.5-9B`, `Q5_K_M GGUF`) — dobry kompromis między jakością, szybkością i zużyciem VRAM.
- **Panel czatu** (`Open WebUI`) — lokalny interfejs w przeglądarce na `127.0.0.1:18090`.

## Implementacja

Kontroler przed udostępnieniem panelu wykonuje serię sprawdzeń:

1. **Integralność plików** — weryfikacja sum kontrolnych `SHA-256` silnika i modelu.
2. **Profile kontekstu** — `Fast` (`8 192`), `Standard` (`16 384`), `Long` (`32 768` tokenów). Wybór użytkownika zapisywany jest w `HKCU\Software\PrivateAITray\LastProfile`.
3. **Weryfikacja bezpieczeństwa** — test `HTTP 401` na `/tokenize` bez klucza API.
4. **Weryfikacja kontekstu** — autoryzowane zapytanie `GET /props` i sprawdzenie `default_generation_settings.n_ctx`. Przy niezgodności start jest przerywany.
5. **Audyt tylko do odczytu** — osobny skrypt `Audit-PrivateAI.ps1` sprawdza wersję aplikacji, zgodność plików z manifestem `reference.json`, właścicieli portów `18089`/`18090` oraz argument `--ctx-size` bez zatrzymywania procesów i bez ujawniania sekretów.

## Rezultat

Testy na **Ryzen 7 5700X, 64 GiB RAM, RTX 5070 Ti (16 GiB VRAM)**:

| Profil | Okno (`n_ctx`) | Krótka generacja | Długie wejście | Długa generacja | Min. wolny VRAM |
|---|---:|---:|---:|---:|---:|
| Fast | 8 192 | 117,59 tok/s | 6 144 tok | 114,13 tok/s | 5 887 MiB |
| Standard | 16 384 | 117,58 tok/s | 12 288 tok | 110,96 tok/s | 5 625 MiB |
| Long | 32 768 | 117,74 tok/s | 24 576 tok | 104,53 tok/s | 5 097 MiB |

Okno **32 768 tokenów** okazało się optymalnym kompromisem — zapewnia ponad **100 tok/s** i ponad **5 GiB** zapasu VRAM przy pełnej prywatności. Po zatrzymaniu sesji porty są zwalniane, a kontroler potwierdza powrót wolnej pamięci GPU w tolerancji `512 MiB`.
```
