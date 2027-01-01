# Only fixed status labels and numeric telemetry enter the report.
function New-SessionReport {
    [ordered]@{
        StartedUtc=[datetime]::UtcNow.ToString('o')
        ControllerPid=$PID; EnginePid=0; PanelPid=0
        Session='START_FAILED'; Panel='WEBUI_NOT_STARTED'; Engine='ENGINE_NOT_STARTED'
        Job='JOB_NOT_CHECKED'; Ports='PORTS_NOT_CHECKED'; Vram='VRAM_NOT_CHECKED'
        BeforeMiB=-1; AfterMiB=-1; RequiredMiB=-1; Samples=0; Stable=0
        BeforeGpu=$null; ReadyGpu=$null; AfterGpu=$null
    }
}

function Get-GpuSnapshot {
    try {
        $totals=@{}
        $samples=(Get-Counter '\GPU Process Memory(*)\Dedicated Usage' -ErrorAction Stop).CounterSamples
        foreach ($sample in $samples) {
            if ($sample.InstanceName -match '^pid_(\d+)_' -and $sample.CookedValue -gt 0) {
                $id=[int]$Matches[1]
                $totals[$id]+=[long]$sample.CookedValue
            }
        }
        $rows=@(foreach ($entry in $totals.GetEnumerator()) {
            [pscustomobject]@{Pid=$entry.Key; DedicatedMiB=[math]::Round($entry.Value/1MB,1)}
        })
        return [ordered]@{Utc=[datetime]::UtcNow.ToString('o'); Count=$rows.Count
            Top=@($rows | Sort-Object DedicatedMiB -Descending | Select-Object -First 16)}
    } catch { return $null }
}

function Save-SessionReport($Report,[string]$Directory) {
    $path=Join-Path $Directory 'PrivateAI-dev2-last.json'
    $pending="$path.pending"
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes(($Report | ConvertTo-Json -Depth 6 -Compress))
        if ($bytes.Length -gt 16384) { return $false }
        $null=Test-Entry $path
        $null=Test-Entry $pending
        # Never truncate an existing file or follow a hard link.
        Write-Exclusive $pending $bytes
        [IO.File]::Move($pending,$path,$true)
        return $true
    } catch { return $false }
}

function Publish-SessionReport($Report,$Map,[bool]$Saved) {
    $reading=if ($Report.AfterMiB -ge 0) { $Report.AfterMiB } else { 'unknown' }
    $summary=@($Report.Session,$Report.Panel,$Report.Engine,$Report.Job,$Report.Ports,$Report.Vram,
        "Free VRAM (MiB): before $($Report.BeforeMiB), required $($Report.RequiredMiB), last $reading, stable $($Report.Stable)/3",
        $(if ($Saved) {'PrivateAI-dev2-last.json saved'} else {'Diagnostic file unavailable'})) -join [Environment]::NewLine
    if ($Map) {
        $bytes=[Text.Encoding]::ASCII.GetBytes($summary)
        $view=$Map.CreateViewAccessor()
        try {
            for ($i=0; $i -lt $bytes.Length; $i++) { $view.Write(4+$i,[byte]$bytes[$i]) }
            $view.Write(0,[int]$bytes.Length)
        } finally { $view.Dispose() }
    }
    $summary
}

function Complete-EngineShutdown($Report,$Engine,$SessionJob) {
    $Report.Engine='ENGINE_SHUTDOWN_FAILED'
    $unexpected=$Engine.HasExited
    if (!$unexpected) { $Engine.Kill($true) }
    if (!$Engine.WaitForExit(10000)) { throw 'Engine shutdown unconfirmed.' }
    $Report.Engine=if ($unexpected) { 'ENGINE_EXITED_UNEXPECTEDLY' } else { 'ENGINE_STOPPED' }
    $Report.Job='JOB_CLEANUP_FAILED'
    $deadline=[Diagnostics.Stopwatch]::StartNew()
    while ($SessionJob.ActiveProcesses -ne 0 -and $deadline.ElapsedMilliseconds -lt 1500) {
        Start-Sleep -Milliseconds 100
    }
    if ($SessionJob.ActiveProcesses -ne 0) { throw 'Session processes still active.' }
    $Report.Job='JOB_EMPTY'
    $Report.Ports='PORT_CHECK_FAILED'
    if (@(Get-Listeners).Count -or @(Get-PanelSockets).Count) { throw 'Session port still busy.' }
    $Report.Ports='PORTS_FREE'
    try {
        $null=Wait-VramRecovery $Report.BeforeMiB -Report $Report
    } finally {
        $Report.Ports='PORT_CHECK_FAILED'
        if (@(Get-Listeners).Count -or @(Get-PanelSockets).Count) { throw 'Session port reused.' }
        $Report.Ports='PORTS_FREE'
    }
    if ($unexpected) { throw 'Engine exited before controlled shutdown.' }
}
