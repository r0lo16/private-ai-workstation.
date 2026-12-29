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

Finish generation. In a second PowerShell window in this folder, run the stop
command only after confirming which controller is active. The manual stop
script shares a signal with earlier Private AI controllers.

    pwsh -NoProfile -File .\Stop-PrivateAI.ps1

Wait for PANEL STOP OK and STOP OK. Check ports and GPU before resuming NSM.

    Get-NetTCPConnection -State Listen | Where-Object LocalPort -in 18089,18090
    nvidia-smi --query-gpu=memory.free --format=csv

After shutdown, you can return to the previous edition or AI-07D.
Back up local data only with both processes stopped.
