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
if ($controller.Name -eq 'pwsh.exe' -and $controller.CreationDate -le $server.CreationDate -and $controller.CommandLine -match 'Start-PrivateAI\.ps1' -and $controller.CommandLine -match '-Profile\s+"?(Fast|Standard|Long|Extended|Advanced|Ultra)\b') { $profileName=$Matches[1] }
"Port 18089 | PID $($server.ProcessId) | started $($server.CreationDate.ToString('yyyy-MM-dd HH:mm:ss')) | requested $profileName | --ctx-size $ctx"
$verified='unknown'
$map=$view=$process=$null
try {
    $process=[Diagnostics.Process]::GetProcessById($server.ProcessId)
    $access=[IO.MemoryMappedFiles.MemoryMappedFileAccess]::Read
    $map=[IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting("Local\PAW121-Context-$($server.ProcessId)",[IO.MemoryMappedFiles.MemoryMappedFileRights]::Read)
    $view=$map.CreateViewAccessor(0,24,$access)
    $actual=$view.ReadInt32(16)
    if ($view.ReadInt32(20) -eq 121 -and $view.ReadInt64(0) -eq $process.StartTime.ToFileTimeUtc() -and
        $controller -and $controller.ProcessId -eq $view.ReadInt32(8) -and $controller.CreationDate -le $server.CreationDate -and
        $actual -in 8192,16384,32768,65536,98304,131072 -and $view.ReadInt32(12) -eq $actual -and "$actual" -eq $ctx -and !$process.HasExited) {
        $verified=$actual
    }
} catch { $verified='unknown' }
finally { foreach ($item in @($view,$map,$process)) { if ($item) { $item.Dispose() } } }
"Controller-reported n_ctx at startup: $verified (not a live API query)"
