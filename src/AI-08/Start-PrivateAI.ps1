#requires -Version 7.2
[CmdletBinding(SupportsShouldProcess)]
param([switch]$Apply,[switch]$ResearchIdle,[switch]$Thinking,
    [ValidateSet('Fast','Standard','Long','Extended','Advanced','Ultra')][string]$Profile='Long')
. "$PSScriptRoot/Session.ps1"
. "$PSScriptRoot/Diagnostics.ps1"
$ctx = Get-ProfileContext $Profile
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
Assert-ProfileMemory $ctx $free
. "$PSScriptRoot/WebUI.ps1"
$base="$Root\webui08"
$python=Test-PanelInstall
$password=$null
"PLAN OK | free $free MiB | 127.0.0.1:$port | profile $Profile | context $ctx | thinking $([bool]$Thinking) | Open WebUI 127.0.0.1:18090"
if (!$Apply -or !$PSCmdlet.ShouldProcess($exe,'Start local WebUI and model')) { return }

if (!(Test-Entry "$base\account.ok")) {
    $password=Read-Host 'First launch. Set a unique password for admin@example.com (14–64 printable ASCII characters without spaces)' -AsSecureString
    $confirm=Read-Host 'Confirm password' -AsSecureString
    try {
        $plain=[Net.NetworkCredential]::new('',$password).Password
        if ($plain -cnotmatch '^[!-~]{14,64}$' -or $plain -cne [Net.NetworkCredential]::new('',$confirm).Password) {throw 'Passwords must match and contain 14–64 printable ASCII characters without spaces.'}
    } finally { $plain=$null; $confirm.Dispose() }
}
if (!('PrivateAIWorkstation.SessionJob' -as [type])) { Add-Type -Path "$PSScriptRoot/SessionJob.cs" }
$openRequest=$trayReady=$trayFree=$trayParent=$ack=$stop=$canceled=$null
$sessionId=[guid]::NewGuid().ToString('N')
$created=$false
$guard=[Threading.EventWaitHandle]::new($false,'ManualReset',$eventName,[ref]$created)
if (!$created) { $guard.Dispose(); throw 'Another Private AI session is already running.' }
$job=$child=$client=$contextMap=$contextView=$null
$operatorStop=$false
$report=New-SessionReport
$resultMap=$null
try {
    if ($env:PAW_TRAY_ID -match '^[a-f0-9]{32}$') {
        $channel="Local\PAW08-$($env:PAW_TRAY_ID)"
        $resultMap=[IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting("$channel-dev4")
        $stop=[Threading.EventWaitHandle]::OpenExisting("$channel-stop")
        $openRequest=[Threading.EventWaitHandle]::OpenExisting("$channel-open")
        $canceled=[Threading.EventWaitHandle]::OpenExisting("$channel-canceled")
        $trayReady=[Threading.EventWaitHandle]::OpenExisting("$channel-ready")
        $trayFree=[Threading.EventWaitHandle]::OpenExisting("$channel-free")
        $trayParent=[Diagnostics.Process]::GetProcessById([int]$env:PAW_TRAY_PID)
    } else {
        $channel="Local\PAW121-$sessionId"
        $stop=[Threading.EventWaitHandle]::new($false,'ManualReset',"$channel-stop")
        $ack=[Threading.EventWaitHandle]::new($false,'ManualReset',"$channel-ack")
        "To request shutdown run Stop-PrivateAI.ps1 -SessionId $sessionId"
    }
    Assert-SessionActive
    $job=[PrivateAIWorkstation.SessionJob]::new()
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
    $budget=if ($Thinking) { '-1' } else { '0' }
    foreach ($arg in @('--model',$model,'--alias','private-qwen','--host','127.0.0.1','--port',"$port",
         '--ctx-size',"$ctx",'--parallel','1','--device','CUDA0','--gpu-layers','all','--fit','off',
        '--log-colors','off','--verbosity','3','--offline','--no-mmproj','--no-ui','--no-agent','--reasoning-budget',$budget)) {
        $psi.ArgumentList.Add($arg)
    }
    if (@(Get-Listeners).Count -or @(Get-PanelSockets).Count) { throw 'Session ports busy.' }
    if ($ctx -ge 65536) {
        foreach ($option in '--cache-type-k','f16','--cache-type-v','f16') { $psi.ArgumentList.Add($option) }
    }
    $report.BeforeGpu=Get-GpuSnapshot
    $free=Get-FreeVRAM
    $report.BeforeMiB=$free
    $report.RequiredMiB=$free-512
    Assert-ProfileMemory $ctx $free
    Assert-SessionActive
    $startup = [Diagnostics.Stopwatch]::StartNew()
    $child = [Diagnostics.Process]::Start($psi)
    $report.EnginePid=$child.Id
    $report.Engine='ENGINE_RUNNING'
    $job.Attach($child)
    $stderr = $child.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
    $stdout = $child.StandardOutput.BaseStream.CopyToAsync([IO.Stream]::Null)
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
            $null=$stop.WaitOne(5)
            Assert-SessionActive
        }
        return $Task.GetAwaiter().GetResult()
    }
    while ($true) {
        $null=$stop.WaitOne(500)
        Assert-SessionActive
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
    $actual=Confirm-Context $props $ctx
    $contextMap=[IO.MemoryMappedFiles.MemoryMappedFile]::CreateNew("Local\PAW121-Context-$($child.Id)",24)
    $contextView=$contextMap.CreateViewAccessor()
    $contextView.Write(0,[long]$child.StartTime.ToFileTimeUtc())
    $contextView.Write(8,[int]$PID)
    $contextView.Write(12,[int]$ctx)
    $contextView.Write(16,[int]$actual)
    $contextView.Write(20,[int]121)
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
    $report.Session='WEBUI_START_FAILED'
    if ($ctx -ge 65536) { Assert-ProfileMemory $ctx (Get-FreeVRAM) -Loaded }
    Start-Panel
    throw 'Panel returned without a shutdown request.'
} catch [OperationCanceledException] {
    if (!$_.Exception.Data['PrivateAIStop']) { throw }
    $operatorStop=$true
    $report.Session='OPERATOR_STOP'
} finally {
    try {
        if ($client) { $client.Dispose() }
        if ($child) {
            Complete-EngineShutdown $report $child $job
            $after=$report.AfterMiB
            if ($operatorStop) {
                if ($trayFree) { $null=$trayFree.Set() }
                "STOP OK | ports free | VRAM after $after MiB | before $free MiB"
            }
        } elseif ($operatorStop) {
            if ($canceled) { $null=$canceled.Set() }
            'Canceled before engine launch.'
        }
    } finally {
        if ($job) { $job.Dispose() }
        try {
            if ($child) {
                $report.AfterGpu=Get-GpuSnapshot
                $saved=Save-SessionReport $report $base
                Publish-SessionReport $report $resultMap $saved
            }
        } catch { 'Diagnostic summary unavailable.' }
        foreach ($resource in @($resultMap,$contextView,$contextMap,$child,$stop,$ack,$openRequest,$trayReady,$trayFree,$canceled,$trayParent,$password,$guard)) {
            if ($resource) { $resource.Dispose() }
        }
    }
}
