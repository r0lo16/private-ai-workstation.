#requires -Version 7.5
param([string]$TrayDir)
$ErrorActionPreference='Stop'
if (!$IsWindows) {throw 'Windows only'}
$ref=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'reference.json') -Raw | ConvertFrom-Json -AsHashtable
function Get-ProcessInfo([int]$Number) {
    Get-CimInstance Win32_Process -Filter "ProcessId=$Number" -Property Name,ProcessId,ParentProcessId,CreationDate,ExecutablePath,CommandLine
}
function Get-TrayBuild([string]$Path) {
    try {
        $hash=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        if ($ref.tray.ContainsKey($hash)) {return $ref.tray[$hash]}
        return "custom/unknown SHA256=$hash"
    } catch {return 'unreadable'}
}
function Show-Chain($Item) {
    $parent=Get-ProcessInfo $Item.ParentProcessId
    if (!$parent -or $parent.CreationDate -gt $Item.CreationDate -or $parent.Name -ne 'pwsh.exe' -or
        $parent.CommandLine -notmatch 'Start-PrivateAI\.ps1') {
        '  controller=unverified';return
    }
    $requested='unknown/default'
    if ($parent.CommandLine -match '(?:^|\s)-Profile\s+"?(Fast|Standard|Long|Extended|Advanced|Ultra)(?=["\s]|$)') {$requested=$Matches[1]}
    $tray=Get-ProcessInfo $parent.ParentProcessId
    $source='other/unknown'
    if ($tray -and $tray.Name -eq 'PrivateAI.exe' -and $tray.CreationDate -le $parent.CreationDate) {$source="Tray PID=$($tray.ProcessId)"}
    "  pwsh PID=$($parent.ProcessId) | requested=$requested | source=$source"
}
"Snapshot $(Get-Date -Format o) | read only"
try {
    $saved=Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\PrivateAITray' -Name LastProfile
    if ($saved -notin 'Fast','Standard','Long','Extended','Advanced','Ultra') {$saved='invalid'}
    "LastProfile=$saved"
} catch { 'LastProfile=absent/unreadable' }
$running=@(Get-CimInstance Win32_Process -Filter "Name='PrivateAI.exe'" -Property ProcessId,CreationDate,ExecutablePath)
"Tray processes=$($running.Count)"
foreach ($app in $running) {
    "Tray PID=$($app.ProcessId) | started=$($app.CreationDate) | file=$(Get-TrayBuild $app.ExecutablePath)"
}
if (!$TrayDir -and $running.Count -eq 1 -and $running[0].ExecutablePath) {$TrayDir=Split-Path -LiteralPath $running[0].ExecutablePath}
if ($TrayDir) {
    'Comparison against the original EN 1.2 release'
    foreach ($name in $ref.files.Keys) {
        try {
            $actual=(Get-FileHash -LiteralPath (Join-Path $TrayDir $name) -Algorithm SHA256).Hash
            $status=if ($actual -eq $ref.files[$name]) {'match'} else {'different'}
        } catch { $status='missing/unreadable' }
        "  $name | $status"
    }
}
$all=@(Get-NetTCPConnection -State Listen)
foreach ($port in 18089,18090) {
    $listeners=@($all | Where-Object LocalPort -eq $port)
    if (!$listeners.Count) { "TCP $port | no listener";continue }
    if ($listeners.Count -gt 1) {"WARNING multiple listeners on $port"}
    foreach ($l in $listeners) {
        if ($l.LocalAddress -ne '127.0.0.1') { "WARNING TCP $port | unexpected bind";continue }
        $item=Get-ProcessInfo $l.OwningProcess
        if (!$item) { "TCP $port | owner unknown";continue }
        "TCP $port | loopback | PID=$($item.ProcessId) | started=$($item.CreationDate)"
        if ($port -eq 18089 -and $item.ExecutablePath -eq 'D:\private-ai-workstation\bin\llama-b13368-cuda13.5\llama-server.exe') {
            $size='unknown'
            if ($item.CommandLine -match '(?:^|\s)--ctx-size[=\s]+"?(\d+)(?=["\s]|$)') {$size=$Matches[1]}
            "  llama-server --ctx-size=$size"
        } elseif ($port -eq 18090 -and $item.ExecutablePath -match '^D:\\private-ai-workstation\\webui08\\python\\cpython-3\.12\.16-windows-x86_64-none\\(install\\)?python\.exe$' -and $item.CommandLine -match 'panel\.py') {
            '  Open WebUI launcher path matches'
        } else { '  owner path unverified';continue }
        Show-Chain $item
    }
}
'Process arguments only. Verify effective n_ctx inside the authenticated controller. NSM state unknown.'
