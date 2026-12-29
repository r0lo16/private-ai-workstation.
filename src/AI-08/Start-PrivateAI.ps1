#requires -Version 7.2
[CmdletBinding(SupportsShouldProcess)]
param([switch]$Apply,[switch]$ResearchIdle,
    [ValidateSet('Fast','Standard','Long')][string]$Profile='Long')
$ctx = @{Fast=8192;Standard=16384;Long=32768}[$Profile]
if ($Apply -and !$ResearchIdle) { throw 'START BLOCKED | Confirm that NSM research is paused.' }
. "$PSScriptRoot/Common.ps1"
Assert-Volume
Assert-Project
$port = 18089
$dir = [IO.Path]::Combine($Root,'bin','llama-b13368-cuda13.5')
$exe = [IO.Path]::Combine($dir,'llama-server.exe')
$model = [IO.Path]::Combine($Root,'models','Qwen3.5-9B-Q5_K_M.gguf')
$eventName = 'Local\PrivateAI-18089-Stop-v1'
function Get-FreeVRAM {
    $smi = @("$env:SystemRoot\System32\nvidia-smi.exe","$env:ProgramFiles\NVIDIA Corporation\NVSMI\nvidia-smi.exe") |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (!$smi) { throw 'nvidia-smi not found.' }
    $line = @(& $smi '--query-gpu=name,memory.free' '--format=csv,noheader,nounits' 2>$null)
    if ($LASTEXITCODE -ne 0 -or $line.Count -ne 1 -or $line[0] -notmatch '^NVIDIA GeForce RTX 5070 Ti,\s*(\d+)\s*$') {
        throw 'Could not verify a single RTX 5070 Ti and its free memory.'
    }
    return [int]$Matches[1]
}
function Get-Listeners {
    $all = @(Get-NetTCPConnection -State Listen -ErrorAction Stop)
    if (!$all.Count) { throw 'Could not verify listening ports.' }
    $all | Where-Object { $_.LocalPort -eq $port }
}
function Assert-Owner {
    $sockets = @(Get-Listeners)
    if ($child.HasExited -or $sockets.Count -ne 1 -or $sockets[0].OwningProcess -ne $child.Id -or
        $sockets[0].LocalAddress -ne '127.0.0.1') { throw 'Could not verify the local API owner.' }
}
foreach ($path in @("$Root/bin",$dir,"$Root/models",$model)) {
    if (!(Test-Entry $path)) { throw "Missing $path" }
}
$cfg = Read-SmallFile "$Root/configs/private.json"
Assert-Config $cfg
if ((Get-Digest $cfg) -ne 'D41F6320822036C4D9DF69899FA592BC49BC72786F3F9F5C41FD5E574946F34E') {
    throw 'Profile differs from the verified AI-05 profile. Aborting.'
}
$hashes = Get-Content -LiteralPath "$PSScriptRoot/runtime.json" -Raw | ConvertFrom-Json -AsHashtable
$files = @(Get-ChildItem -LiteralPath $dir -Force)
if ($files.Count -ne 56 -or $hashes.Count -ne 56) { throw 'Unexpected contents in the engine folder.' }
foreach ($file in $files) {
    if ($file.PSIsContainer -or !(Test-Entry $file.FullName) -or
        (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne $hashes[$file.Name]) {
        throw 'Engine files do not match build b13368.'
    }
}
'Checking model and engine SHA-256 hashes...'
$modelHash = (Get-FileHash -LiteralPath $model -Algorithm SHA256).Hash
if ($modelHash -ne 'dc2a39aef291f91a9116ad214058da0d86eb648743a124bd8c333787c4b9c91c') {
    throw 'GGUF checksum mismatch.'
}
if (@(Get-Listeners).Count) { throw "Port $port is in use. No processes were stopped." }
$free = Get-FreeVRAM
if ($free -lt 11264) { throw "Insufficient free VRAM ($free MiB). At least 11264 MiB required." }
. "$PSScriptRoot/WebUI.ps1"
$base="$Root\webui08"
$python=Test-PanelInstall
$password=$null
"PLAN OK | free $free MiB | 127.0.0.1:$port | profile $Profile | context $ctx | Open WebUI 127.0.0.1:18090"
if (!$Apply -or !$PSCmdlet.ShouldProcess($exe,'Start local WebUI and model')) { return }

if (!(Test-Entry "$base\account.ok")) {
    $password=Read-Host 'First launch. Set a unique password for admin@example.com (14–64 printable ASCII characters without spaces)' -AsSecureString
    $confirm=Read-Host 'Confirm password' -AsSecureString
    try {
        $plain=[Net.NetworkCredential]::new('',$password).Password
        if ($plain -cnotmatch '^[!-~]{14,64}$' -or $plain -cne [Net.NetworkCredential]::new('',$confirm).Password) {throw 'Passwords must match and contain 14–64 printable ASCII characters without spaces.'}
    } finally { $plain=$null; $confirm.Dispose() }
}
$trayStop=$trayReady=$trayFree=$trayParent=$null
if ($env:PAW_TRAY_ID -match '^[a-f0-9]{32}$') {
    $channel="Local\PAW08-$($env:PAW_TRAY_ID)"
    $trayStop=[Threading.EventWaitHandle]::OpenExisting("$channel-stop")
    $trayReady=[Threading.EventWaitHandle]::OpenExisting("$channel-ready")
    $trayFree=[Threading.EventWaitHandle]::OpenExisting("$channel-free")
    $trayParent=[Diagnostics.Process]::GetProcessById([int]$env:PAW_TRAY_PID)
    if ($trayStop.WaitOne(0) -or $trayParent.HasExited) { 'Canceled before startup.'; return }
}
function Test-TrayStop {
    return ($null -ne $trayStop -and ($trayStop.WaitOne(0) -or $trayParent.HasExited))
}
$created = $false
$stop = [Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,$eventName,[ref]$created)
if (!$created) { $stop.Dispose(); throw 'Another Private AI session is already running.' }
$child = $null
$client = $null
try {
    $psi = [Diagnostics.ProcessStartInfo]::new($exe)
    $psi.UseShellExecute = $false
    $psi.WorkingDirectory = $dir
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardOutput = $true
    foreach ($key in @($psi.Environment.Keys)) {
        if ($key -match '^(LLAMA_|GGML_|OLLAMA_|HF_|HUGGINGFACE_|OPENAI_|CUDA_VISIBLE_DEVICES|MTMD_)') {
            $null = $psi.Environment.Remove($key)
        }
    }
    $token = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    $psi.Environment['LLAMA_API_KEY'] = $token
    foreach ($arg in @('--model',$model,'--alias','private-qwen','--host','127.0.0.1','--port',"$port",
         '--ctx-size',"$ctx",'--parallel','1','--device','CUDA0','--gpu-layers','all','--fit','off',
        '--log-colors','off','--verbosity','3','--offline','--no-mmproj','--no-ui','--no-agent','--reasoning-budget','0')) {
        $psi.ArgumentList.Add($arg)
    }
    $startup = [Diagnostics.Stopwatch]::StartNew()
    $child = [Diagnostics.Process]::Start($psi)
    $stderr = $child.StandardError.ReadToEndAsync()
    $stdout = $child.StandardOutput.ReadToEndAsync()
    "Starting | PID=$($child.Id) | waiting for model"
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.UseProxy = $false
    $handler.AllowAutoRedirect = $false
    $client = [Net.Http.HttpClient]::new($handler)
    $client.BaseAddress = [uri]"http://127.0.0.1:$port/"
    $client.Timeout = [timespan]::FromSeconds(60)
    $timer = [Diagnostics.Stopwatch]::StartNew()
    function Wait-LocalTask($Task) {
        while (!$Task.IsCompleted) {
            if ((Test-TrayStop) -or $stop.WaitOne(5)) { throw 'Stopped by operator.' }
        }
        return $Task.GetAwaiter().GetResult()
    }
    while ($true) {
        if ((Test-TrayStop) -or $stop.WaitOne(500)) { throw 'Stopped by operator.' }
        if ($child.HasExited) { throw "Engine exited with code $($child.ExitCode)." }
        if ($timer.Elapsed.TotalSeconds -gt 180) { throw 'Startup timed out.' }
        if (!(Get-Listeners)) { continue }
        Assert-Owner
        $health = Wait-LocalTask ($client.GetAsync('health'))
        if ([int]$health.StatusCode -eq 200) { break }
        if ([int]$health.StatusCode -ne 503) { throw "Health HTTP $([int]$health.StatusCode)" }
    }
    Assert-Owner
    $readyMs = $startup.ElapsedMilliseconds
    "Time to health HTTP 200 | $readyMs ms"
    $probe = [Net.Http.StringContent]::new('{"content":"test"}',[Text.Encoding]::UTF8,'application/json')
    $denied = Wait-LocalTask ($client.PostAsync('tokenize',$probe))
    if ([int]$denied.StatusCode -ne 401) { throw "Expected HTTP 401, received $([int]$denied.StatusCode)." }
    "API OK | loopback | HTTP 401 without key | free $(Get-FreeVRAM) MiB"
    Assert-Owner
    $client.DefaultRequestHeaders.Authorization = [Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$token)
    $props=(Wait-LocalTask ($client.GetStringAsync('props'))) | ConvertFrom-Json
    $actual=[int]$props.default_generation_settings.n_ctx
    if ($actual -ne $ctx) {throw "Context mismatch. Expected $ctx, server reports $actual. Stopping."}
    "CONTEXT VERIFIED | PID $($child.Id) | $Profile | $actual tokens"
    Assert-Owner
    $body = @{model='private-qwen';messages=@(@{role='user';content='What is 2 + 2? Reply with a single digit.'})
        temperature=0;max_tokens=32;stream=$false;chat_template_kwargs=@{enable_thinking=$false}} | ConvertTo-Json -Depth 6
    $content = [Net.Http.StringContent]::new($body,[Text.Encoding]::UTF8,'application/json')
    $reply = Wait-LocalTask ($client.PostAsync('v1/chat/completions',$content))
    if (!$reply.IsSuccessStatusCode) { throw "Generation HTTP $([int]$reply.StatusCode)" }
    $result = $reply.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
    if ($result.choices[0].message.content.Trim() -ne '4') { throw 'Expected the single digit 4.' }
    "INFERENCE OK | answer=4 | output tokens=$($result.usage.completion_tokens)"
    Start-Panel
} finally {
    try {
        if ($client) { $client.Dispose() }
        if ($child) {
            # Stop only the process held by this controller.
            if (!$child.HasExited) { $child.Kill() }
            if (!$child.WaitForExit(10000)) { throw 'Could not verify process shutdown.' }
            $child.Dispose()
            $logs = ''
            if ($stderr.IsCompletedSuccessfully -and $stdout.IsCompletedSuccessfully) {
                $logs = $stderr.Result + $stdout.Result
                foreach ($match in [regex]::Matches($logs,'offloaded \d+/\d+ layers to GPU|CUDA0 model buffer size\s*=\s*[0-9.]+ MiB')) {
                    "GPU | $($match.Value)"
                }
                if ($logs -match 'unknown argument|invalid argument') { 'Engine rejected a startup option.' }
                if ($logs -match 'out of memory') { 'Engine reported insufficient memory.' }
            }
            if ($logs -notmatch 'offloaded \d+/\d+ layers to GPU') { 'GPU | layer count unknown' }
            Start-Sleep -Seconds 2
            if (@(Get-Listeners).Count) { throw 'Port still in use. Check before resuming NSM.' }
            $after = Get-FreeVRAM
            $recovery = [Diagnostics.Stopwatch]::StartNew()
            while ($after -lt $free-512 -and $recovery.Elapsed.TotalSeconds -lt 58) {
                Start-Sleep -Seconds 1
                $after = Get-FreeVRAM
            }
            if ($trayFree -and $after -ge $free-512 -and !@(Get-PanelSockets).Count) { $null=$trayFree.Set() }
            "STOP OK | port free | VRAM after $after MiB | before $free MiB"
            if ($after -lt $free - 512) { 'WARNING | VRAM has not recovered. Check before resuming research.' }
        }
    } finally { $stop.Dispose(); if ($password) { $password.Dispose() } }
}
