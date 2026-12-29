# Private AI Workstation (Tray + Local LLM Controller)

A privacy-first local AI workstation for Windows 11 combining **llama.cpp**, **Open WebUI**, **PowerShell 7** orchestration scripts, and a lightweight **WinForms system tray controller** (`PrivateAI.exe`).

Designed to keep everything on `127.0.0.1`, verify runtime integrity before startup, and cleanly release GPU memory with a single click when you need the GPU for gaming or other workloads.

---

## Features

- **100% Local & Private** — Runs exclusively on loopback (`127.0.0.1`). No cloud APIs, no telemetry, no remote exposure.
- **Three Context Profiles** — Switch between `Fast` (`8,192`), `Standard` (`16,384`), and `Long` (`32,768`) tokens.
- **Integrity & Security Checks** — Verifies SHA-256 hashes of the model and engine files, generates a fresh per-session `LLAMA_API_KEY`, and enforces `HTTP 401` on unauthenticated `/tokenize` requests.
- **Effective Context Verification** — Queries authenticated `GET /props` (`default_generation_settings.n_ctx`) and aborts startup if the reported context does not match the requested profile.
- **Clean GPU Shutdown** — Stops only the process owned by its controller and checks that VRAM recovers within a `512 MiB` tolerance.
- **Read-Only Audit Tool** — Includes `Audit-PrivateAI.ps1` to inspect running tray build, file hashes against `reference.json`, listener ownership, and `--ctx-size` without modifying the system or leaking secrets.

---

## Architecture

```text
Browser
  └─▶ Open WebUI (127.0.0.1:18090)
        └─▶ llama-server (127.0.0.1:18089/v1, Bearer LLAMA_API_KEY)
              └─▶ Qwen3.5-9B (Q5_K_M GGUF, CUDA0)

PrivateAI.exe (WinForms, .NET Framework 4.8)
  └─▶ pwsh.exe (AI-08/Start-PrivateAI.ps1)
        ├─▶ Starts & verifies llama-server
        └─▶ Starts & verifies Open WebUI
```

---

## Requirements

- **OS:** Windows 11 Pro x64
- **Shell:** PowerShell 7.2+ (7.5+ recommended for `Audit-PrivateAI.ps1`)
- **Runtime:** .NET Framework 4.8 (for `PrivateAI.exe`)
- **GPU:** NVIDIA GPU with CUDA support (tested on RTX 5070 Ti, 16 GiB VRAM)
- **Minimum Free VRAM at Startup:** `11,264 MiB`

---

## Context Profiles & Benchmarks

Tested on **Ryzen 7 5700X · 64 GiB RAM · RTX 5070 Ti (16 GiB VRAM)**:

| Profile | Context (`n_ctx`) | Short Gen (median) | Long Prompt | Long Gen | Min Free VRAM |
|---|---:|---:|---:|---:|---:|
| `Fast` | 8,192 | 117.59 tok/s | 6,144 tok | 114.13 tok/s | 5,887 MiB |
| `Standard` | 16,384 | 117.58 tok/s | 12,288 tok | 110.96 tok/s | 5,625 MiB |
| `Long` | 32,768 | 117.74 tok/s | 24,576 tok | 104.53 tok/s | 5,097 MiB |

---

## Usage

### 1. Tray Application
Launch `PrivateAI.exe` from its release folder (with the companion `AI-08/` folder next to it):
- Select a profile (`Fast` / `Standard` / `Long`). Your choice is saved in `HKCU\Software\PrivateAITray\LastProfile`.
- Click **Start AI and open chat** to start the engine and Open WebUI.
- Click **Stop AI for gaming** to stop the session and verify VRAM recovery.

### 2. Read-Only Audit
To inspect the current installation and active listeners without changing anything:

```powershell
pwsh -NoProfile -File .\Codex-PrivateAI\Audit-PrivateAI.ps1
```

Checks:
- `LastProfile` registry value
- Running `PrivateAI.exe` process and SHA-256 build identification
- File hashes compared to `reference.json`
- Listeners on `127.0.0.1:18089` and `127.0.0.1:18090`
- Parent controller process (`pwsh.exe`), requested `-Profile`, and `--ctx-size`

---

## Security & Privacy Notes

- Never commit model weights (`*.gguf`), Open WebUI databases (`webui.db`), session keys, or personal paths to Git.
- Add those paths to `.gitignore` before pushing.
- No autostart, no extra Windows services, and no LAN/WAN access are configured by this project.

---

## License

Add your preferred license (e.g., MIT) before publishing.
