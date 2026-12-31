# AI-08 | Local Open WebUI

The tray app uses this folder. Keep all files together. For manual operation,
exit the tray first and open PowerShell in this folder. Use a standard Windows
account. Keep NSM research paused throughout installation and inference.
The ResearchIdle flag records your confirmation. It does not detect research.

## Installation

Skip installation if already installed. A preview checks drive D, the package
list, the target folder and ports. After PLAN OK, run the second command.
Allow 15 GiB of free space. Setup downloads uv 0.14.0, Python 3.12.16 and
Open WebUI 0.14.3 with pinned packages from GitHub and PyPI. If setup fails,
inspect the partial folder before retrying. Keep all existing data.

    pwsh -NoProfile -File .\Install-WebUI.ps1
    pwsh -NoProfile -File .\Install-WebUI.ps1 -Apply -ResearchIdle

## Start and verify

Run the preview first. After PLAN OK run the second command.
Fast uses 8,192 tokens, Standard 16,384 and Long 32,768.

    pwsh -NoProfile -File .\Start-PrivateAI.ps1 -Profile Standard
    pwsh -NoProfile -File .\Start-PrivateAI.ps1 -Profile Standard -Apply -ResearchIdle

On first launch, set a unique password for the local admin@example.com account.
Use 14–64 printable ASCII characters without spaces. Keep the password safe.
If interrupted after account creation, use the same password when retrying.
The script does not reset an existing password.

After PANEL OK open http://127.0.0.1:18090 and select private-qwen.
Test a short message and a follow-up. The API at 127.0.0.1:18089/v1 uses a
temporary key supplied by the controller. Do not configure external providers.
Offline mode does not enforce a system-wide block on outgoing traffic.
Avoid plugins, tools, secrets and NSM data. The app does not encrypt chat history.
Protect the data folder D:\private-ai-workstation\webui08\data and its backups.

## Shutdown

Finish generation. Stop tray sessions from the owning tray icon. For a console
session, copy the exact command printed by the controller into a second PowerShell
window in this folder. Replace the placeholder with that session's ID.

    pwsh -NoProfile -File .\Stop-PrivateAI.ps1 -SessionId <session-id>

Acknowledgement only confirms receipt. Wait for STOP OK in the original console.
If shutdown fails, verify processes, ports and GPU before resuming NSM.
The controller requires three consecutive readings no more than 512 MiB
below its pre-launch free VRAM. A forced panel shutdown requires investigation.

    Get-NetTCPConnection -State Listen | Where-Object LocalPort -in 18089,18090
    nvidia-smi --query-gpu=memory.free --format=csv

After shutdown, you can return to the previous edition or AI-07D.
Back up local data only with both processes stopped.

## 1.2.1-dev2 diagnostics

After a session that launched the engine, check the Tray status and
`D:\private-ai-workstation\webui08\PrivateAI-dev2-last.json`. This file
is replaced on shutdown, with a 16 KiB limit. Verify StartedUtc and ControllerPid
before relying on it. If the controller crashes or writing fails, the previous
report may remain. A leftover .pending file blocks publication until reviewed.

The report records fixed status codes, timestamps, PIDs and memory statistics.
It excludes prompts, command lines, API keys, passwords and raw process logs.
BeforeGpu, ReadyGpu and AfterGpu are best-effort Windows snapshots of up to
16 PIDs with the most dedicated GPU memory across adapters. Missing counters
produce null. PID reuse and shared allocations limit attribution. These values
do not establish the cause of a deficit.

ENGINE_STOPPED and JOB_EMPTY describe process cleanup. VRAM_RECOVERY_TIMEOUT
means fewer than three consecutive samples met the threshold before timeout.
VRAM_READ_FAILED means sampling failed. AfterMiB is the last successful sample
or -1 when unavailable. The 512 MiB tolerance remains unchanged. Keep research
paused if any check fails. Do not terminate unrelated processes.
