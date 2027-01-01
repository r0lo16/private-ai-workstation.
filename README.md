# Private AI Workstation (Tray + Local LLM Controller)

A privacy-first local AI workstation for Windows 11 combining **llama.cpp**, **Open WebUI**, **PowerShell 7** orchestration scripts, and a lightweight **WinForms system tray controller** (`PrivateAI.exe`).

Designed to keep everything on `127.0.0.1`, verify runtime integrity before startup, and cleanly release GPU memory with a single click when you need the GPU for gaming or other workloads.

---

## Project status

**1.3.0-dev4 is an unsigned development build.** Ultra (131,072 tokens, FP16 KV) is optional. A single standalone run with 98,329 input tokens left 2,230 MiB free at minimum. Full WebUI validation is pending. Ultra requires 12,288 MiB free at launch and checks for 2,048 MiB before opening the panel. Monitor memory during chat.

- [Development notes, test evidence and the proposed context experiment](docs/AI-11/DEV2.md)
- [Development paused at 1.3.0-dev4 — measurements, tests and remaining work](docs/AI-13/PROJECT-STATUS.md)
- [Manual operation and shutdown diagnostics](src/AI-08/README.md)
- [Long conversation guide](LONG_CHAT_GUIDE.md)

## Features

- **Thinking and token usage** — Toggle Thinking before launch. The chat status reports remaining capacity after each measured reply. See [limits](src/AI-08/README.md#thinking-and-token-usage).

- **Local document attachments** — Text from PDFs is included in the chat context without a separate embedding model. See [document limits](src/AI-08/README.md#local-document-attachments).

- **Local endpoints** — Both listeners must bind to `127.0.0.1`. Offline settings do not enforce a system-wide egress policy.
- **Six Context Profiles** — Switch between `Fast` (`8,192`), `Standard` (`16,384`), `Long` (`32,768`), `Extended` (`65,536`), `Advanced` (`98,304`) and experimental `Ultra` (`131,072`) tokens.
- **Integrity & Security Checks** — Verifies SHA-256 hashes of the model and engine files, generates a fresh per-session `LLAMA_API_KEY`, and enforces `HTTP 401` on unauthenticated `/tokenize` requests.
- **Effective Context Verification** — Queries authenticated `GET /props` (`default_generation_settings.n_ctx`) and aborts startup if the reported context does not match the requested profile.
- **Clean GPU Shutdown** — Requires an operator request, confirmed process shutdown, free ports and three consecutive free VRAM readings within `512 MiB` of baseline or higher.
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
- **Shell:** PowerShell 7 x64 (7.2+ for sessions, 7.5+ for installation and audit)
- **Runtime:** .NET Framework 4.8 (for `PrivateAI.exe`)
- **GPU:** One RTX 5070 Ti (16 GiB VRAM). The current profile requires D: on NVMe disk 1, partition 2, NTFS and the existing AI-05 layout.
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

## 1.3.0-dev4 development build

Keep the entire matching AI-08 folder next to the newly built EXE. The original EN 1.2 audit manifest remains a historical baseline. Changed files and the new EXE will differ. A local development build is unsigned and has not been validated on the GPU.

From the repository root in PowerShell 7 on Windows run

```powershell
./tests/Test-Profiles.ps1
Invoke-Pester ./tests/Session.Tests.ps1
Invoke-Pester ./tests/Diagnostics.Tests.ps1
./Build-Tray.ps1
```

The build creates a new directory under artifacts and does not install or start anything. The controller attaches both children to a private Windows job immediately after startup. A controller crash between process creation and attachment can still leave an unowned child. Check both ports and GPU independently before resuming research. Engine output is drained without retaining raw logs. The latest bounded shutdown report is described in the [diagnostic guide](src/AI-08/README.md#121-dev2-diagnostics).

Stop a tray session from its own icon. For console operation use the exact session-specific command printed by the controller. See [manual operation](src/AI-08/README.md).

## Usage

### 1. Tray Application
Launch `PrivateAI.exe` from its release folder (with the companion `AI-08/` folder next to it):
- Select a profile (`Fast` / `Standard` / `Long`). Your choice is saved in `HKCU\Software\PrivateAITray\LastProfile`.
- Click **Start AI and open chat** to start the engine and Open WebUI.
- Click **Stop AI for gaming** to stop the session and verify VRAM recovery.

### 2. Read-Only Audit
To inspect the current installation and active listeners without changing anything:

```powershell
pwsh -NoProfile -File .\audit\Audit-PrivateAI.ps1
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

[MIT](LICENSE).
