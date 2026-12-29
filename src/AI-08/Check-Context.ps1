#requires -Version 7.2
$ErrorActionPreference='Stop'
$owners=@(Get-NetTCPConnection -State Listen | Where-Object LocalPort -eq 18089)
if (!$owners.Count) { 'Port 18089 free. No active API listener.'; return }
if ($owners.Count -ne 1 -or $owners[0].LocalAddress -ne '127.0.0.1') {throw 'Unexpected listener configuration. No request sent.'}
$server=Get-CimInstance Win32_Process -Filter "ProcessId=$($owners[0].OwningProcess)"
if ($server.ExecutablePath -ne 'D:\private-ai-workstation\bin\llama-b13368-cuda13.5\llama-server.exe') {throw 'Could not verify the private server path.'}
$ctx='unknown'
if ($server.CommandLine -match '--ctx-size[=\s]+"?(\d+)') { $ctx=$Matches[1] }
$controller=Get-CimInstance Win32_Process -Filter "ProcessId=$($server.ParentProcessId)"
$profileName='unknown'
if ($controller.Name -eq 'pwsh.exe' -and $controller.CreationDate -le $server.CreationDate -and $controller.CommandLine -match 'Start-PrivateAI\.ps1' -and $controller.CommandLine -match '-Profile\s+"?(Fast|Standard|Long)\b') { $profileName=$Matches[1] }
"Port 18089 | PID $($server.ProcessId) | started $($server.CreationDate.ToString('yyyy-MM-dd HH:mm:ss')) | requested $profileName | --ctx-size $ctx"
