#requires -Version 7.5
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('32K','64K','96K','128K')][string]$Profile='32K',
    [switch]$Apply,
    [switch]$ResearchIdle
)
$ErrorActionPreference='Stop'
if ($Apply -and !$ResearchIdle) { throw 'Confirm that research is idle before running the benchmark.' }
$core=(Resolve-Path "$PSScriptRoot/../../src/AI-08").Path
. "$core/Common.ps1"
. "$core/Session.ps1"
. "$core/Diagnostics.ps1"
. "$core/WebUI.ps1"
. "$PSScriptRoot/Workload.ps1"
$ctx=@{'32K'=32768;'64K'=65536;'96K'=98304;'128K'=131072}[$Profile]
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
if ((Get-FileHash "$core/runtime.json").Hash -ne '4E02FB2EAEB6D1F7D0F5FDA46028CF9C3D5640BCF09F3014011CAD6DAE6F1698') { throw 'Unexpected runtime manifest.' }
$hashes = Get-Content -LiteralPath "$core/runtime.json" -Raw | ConvertFrom-Json -AsHashtable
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

function Read-Hardware {
    $data=@(& $smiPath '--query-gpu=name,memory.free,temperature.gpu,utilization.gpu,power.draw' '--format=csv,noheader,nounits' 2>$null)
    if ($LASTEXITCODE -ne 0 -or $data.Count -ne 1) { throw 'GPU telemetry unavailable.' }
    $ram=(Get-CimInstance Win32_OperatingSystem -Property FreePhysicalMemory -OperationTimeoutSec 5).FreePhysicalMemory
    ConvertFrom-GpuSample $data[0] ([long][math]::Floor($ram/1024))
}
function Assert-BenchmarkIdle {
    if (@(Get-Listeners).Count -or @(Get-PanelSockets).Count) { throw 'Private ports busy.' }
    if (Get-Process -Name PrivateAI -ErrorAction SilentlyContinue) { throw 'Exit the idle Tray before benchmarking.' }
}
function Test-Resources {
    if ($child.HasExited) { throw 'Engine exited unexpectedly.' }
    Update-Metrics $metrics (Read-Hardware)
    if (@(Get-PanelSockets).Count) { throw 'Unexpected panel listener.' }
}
function Invoke-LocalJson([string]$Route,$Body=$null,[int]$Expected=200) {
    Test-Resources
    Assert-Owner
    $payload=$response=$null
    try {
        if ($null -eq $Body) { $task=$client.GetAsync($Route) }
        else {
            $payload=[Net.Http.StringContent]::new(($Body | ConvertTo-Json -Compress -Depth 6),[Text.Encoding]::UTF8,'application/json')
            $task=$client.PostAsync($Route,$payload)
        }
        while (!$task.IsCompleted) {
            if ($Route -eq 'health' -and $watch.Elapsed.TotalSeconds -gt 180) { throw 'Startup timeout.' }
            Start-Sleep -Milliseconds 100
            if ($sampleClock.ElapsedMilliseconds -ge 1000) {
                Test-Resources
                Assert-Owner
                $sampleClock.Restart()
            }
        }
        $response=$task.GetAwaiter().GetResult()
        Assert-Owner
        if ($Route -eq 'health' -and [int]$response.StatusCode -eq 503) { return $false }
        if ([int]$response.StatusCode -ne $Expected) { throw "Unexpected HTTP status $([int]$response.StatusCode)." }
        if ($Route -eq 'health') { return $true }
        if ($Expected -eq 401) { return }
        $response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
    } finally {
        if ($response) { $response.Dispose() }
        if ($payload) { $payload.Dispose() }
    }
}

$smiPath=@("$env:SystemRoot/System32/nvidia-smi.exe","$env:ProgramFiles/NVIDIA Corporation/NVSMI/nvidia-smi.exe") |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (!$smiPath) { throw 'Missing GPU telemetry.' }
if (@(Get-PanelSockets).Count) { throw 'Port 18090 busy.' }
Assert-Budget (Read-Hardware)
"PLAN OK | $Profile | $ctx tokens | FP16 KV | $free MiB free | no WebUI"
if (!$Apply -or !$PSCmdlet.ShouldProcess($Profile,'Run one local GPU benchmark')) { return }
Assert-BenchmarkIdle
if (!('PrivateAIWorkstation.SessionJob' -as [type])) { Add-Type -Path "$core/SessionJob.cs" }
$folder=Join-Path $PSScriptRoot '../../artifacts/AI-12'
$null=[IO.Directory]::CreateDirectory($folder)
$file=Join-Path $folder ("$Profile-"+[guid]::NewGuid().ToString('N')+'.json')
$metrics=[ordered]@{Samples=0;MinFreeMiB=[int]::MaxValue;MinRamMiB=[long]::MaxValue;MaxTempC=0;MaxLoadPct=0;MaxWatts=0.0}
$report=New-SessionReport
$results=[ordered]@{Context=$ctx;Verified=$null;ModelSHA256=$modelHash;Runtime='b13368';Cache='f16'
    Phase='Launch';HealthMs=$null;Metrics=$metrics;Cases=[ordered]@{};Shutdown=$report}
$child=$client=$job=$null
$created=$false
$guard=[Threading.EventWaitHandle]::new($false,'ManualReset',$eventName,[ref]$created)
if (!$created) { $guard.Dispose(); throw 'Another controller is active.' }
try {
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
    foreach ($arg in @('--model',$model,'--alias','private-qwen','--host','127.0.0.1','--port',"$port",
         '--ctx-size',"$ctx",'--parallel','1','--cache-type-k','f16','--cache-type-v','f16','--device','CUDA0','--gpu-layers','all','--fit','off',
        '--log-colors','off','--verbosity','3','--offline','--no-mmproj','--no-ui','--no-agent','--reasoning-budget','0')) {
        $psi.ArgumentList.Add($arg)
    }
    Assert-BenchmarkIdle
    $baseline=Read-Hardware
    Update-Metrics $metrics $baseline
    if ($baseline.FreeMiB -lt 11264) { throw 'Insufficient startup VRAM.' }
    $report.BeforeMiB=$baseline.FreeMiB
    $report.RequiredMiB=$baseline.FreeMiB-512
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $child=[Diagnostics.Process]::Start($psi)
    $job.Attach($child)
    $report.EnginePid=$child.Id
    $stderr=$child.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
    $stdout=$child.StandardOutput.BaseStream.CopyToAsync([IO.Stream]::Null)
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.UseProxy=$false
    $handler.AllowAutoRedirect=$false
    $client=[Net.Http.HttpClient]::new($handler)
    $client.BaseAddress=[uri]"http://127.0.0.1:$port/"
    $client.Timeout=[timespan]::FromMinutes(10)
    $client.MaxResponseContentBufferSize=8MB
    $sampleClock=[Diagnostics.Stopwatch]::StartNew()
    $results.Phase='Health'
    while ($true) {
        Test-Resources
        if ($watch.Elapsed.TotalSeconds -gt 180) { throw 'Startup timeout.' }
        if (@(Get-Listeners).Count -and (Invoke-LocalJson 'health')) { break }
        Start-Sleep -Milliseconds 500
    }
    $results.HealthMs=$watch.ElapsedMilliseconds
    $results.Phase='Authentication'
    Invoke-LocalJson 'tokenize' @{content='test'} 401
    $client.DefaultRequestHeaders.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$token)
    $results.Phase='Context'
    $results.Verified=Confirm-Context (Invoke-LocalJson 'props') $ctx
    $results.Phase='Workload'
    $report.Session='BENCHMARK_FAILED'
    Invoke-Workload $ctx $results.Cases
    Test-Resources
    $results.Phase='Complete'
    $report.Session='BENCHMARK_COMPLETE'
} finally {
    try {
        if ($client) { $client.Dispose() }
        if ($child) { Complete-EngineShutdown $report $child $job }
    } finally {
        if ($job) { $job.Dispose() }
        if ($child) { $child.Dispose() }
        $guard.Dispose()
        Write-Exclusive $file ([Text.Encoding]::UTF8.GetBytes(($results | ConvertTo-Json -Depth 8)))
        "Report: $file"
    }
}
"STOP OK | ports free | VRAM recovered | retrieval passed: $($results.Cases.Retrieval.RetrievalPass)"
