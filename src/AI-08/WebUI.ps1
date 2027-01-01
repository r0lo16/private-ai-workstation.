function Get-PanelSockets {
    Get-NetTCPConnection -State Listen -ErrorAction Stop | Where-Object LocalPort -eq 18090
}
function Assert-PanelOwner {
    $listeners=@(Get-PanelSockets)
    if ($ui.HasExited -or $listeners.Count -ne 1 -or $listeners[0].OwningProcess -ne $ui.Id -or
        $listeners[0].LocalAddress -ne '127.0.0.1') { throw 'Could not verify the local WebUI listener.' }
}
function Test-PanelInstall {
    foreach ($path in @($base,"$base\packages","$base\data","$base\python","$base\installed.txt","$base\packages\open_webui\frontend\index.html")) {
        if (!(Test-Entry $path)) { throw 'Run Install-WebUI.ps1 first.' }
    }
    $py=[IO.File]::ReadAllText("$base\installed.txt")
    if ($py -notin @("$base\python\cpython-3.12.16-windows-x86_64-none\python.exe","$base\python\cpython-3.12.16-windows-x86_64-none\install\python.exe") -or !(Test-Entry $py)) {throw 'Invalid Python path.'}
    if (@(Get-PanelSockets).Count) {throw 'Port 18090 in use. Other processes were left running.'}
    return $py
}
function Start-Panel {
    $url='http://127.0.0.1:18090'
    $uiInfo=[Diagnostics.ProcessStartInfo]::new($python)
    $uiInfo.UseShellExecute=$false
    $uiInfo.CreateNoWindow=$true
    $uiInfo.WorkingDirectory=$base
    $uiInfo.RedirectStandardInput=$true
    $uiInfo.StandardInputEncoding=[Text.UTF8Encoding]::new($false)
    $uiInfo.RedirectStandardOutput=$true
    $uiInfo.RedirectStandardError=$true
    foreach ($k in @($uiInfo.Environment.Keys)) {
        if ($k -notmatch '^(SystemRoot|windir|SystemDrive|TEMP|TMP|USERPROFILE|LOCALAPPDATA|APPDATA|ProgramData|ProgramFiles|ProgramFiles\(x86\)|COMSPEC|NUMBER_OF_PROCESSORS|PROCESSOR_ARCHITECTURE|USERNAME|COMPUTERNAME|HOMEDRIVE|HOMEPATH|PATHEXT)$') { $null=$uiInfo.Environment.Remove($k) }
    }
    $uiInfo.Environment['PATH']="$(Split-Path $python);$env:SystemRoot\System32;$env:SystemRoot"
    foreach ($a in @('-I','-X','utf8',(Join-Path $PSScriptRoot panel.py))) {$uiInfo.ArgumentList.Add($a)}
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.UseProxy=$false
    $handler.AllowAutoRedirect=$false
    $http=[Net.Http.HttpClient]::new($handler)
    $http.Timeout=[timespan]::FromSeconds(10)
    $ui=$null
    try {
        Assert-Owner
        Assert-SessionActive
        if (@(Get-PanelSockets).Count) {throw 'WebUI startup canceled.'}
        $ui=[Diagnostics.Process]::Start($uiInfo)
        $report.PanelPid=$ui.Id
        $report.Panel='WEBUI_RUNNING'
        $job.Attach($ui)
        $outTask=$ui.StandardOutput.BaseStream.CopyToAsync([IO.Stream]::Null)
        $errTask=$ui.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
        $secrets=@{token=$token;context=$actual;thinking=[bool]$Thinking}
        if ($password) { $secrets.password=[Net.NetworkCredential]::new('',$password).Password }
        $ui.StandardInput.WriteLine(($secrets | ConvertTo-Json -Compress))
        $ui.StandardInput.Flush()
        $secrets.Clear()
        "Starting Open WebUI | PID=$($ui.Id) | waiting for readiness"
        $watch=[Diagnostics.Stopwatch]::StartNew()
        $ready=$false
        while ($true) {
            $null=$stop.WaitOne(1000)
            if ($ui.HasExited) {throw "Open WebUI exited with code $($ui.ExitCode)."}
            Assert-SessionActive
            Assert-Owner
            $sockets=@(Get-PanelSockets)
            if (!$ready -and $watch.Elapsed.TotalSeconds -gt 240) {throw 'WebUI startup timed out.'}
            if (!$ready -and !$sockets.Count) {continue}
            if ($sockets.Count -ne 1 -or $sockets[0].OwningProcess -ne $ui.Id -or $sockets[0].LocalAddress -ne '127.0.0.1') {throw 'Could not verify the local WebUI listener.'}
            if (!$ready) {
                $res=Wait-LocalTask ($http.GetAsync("$url/ready"))
                if ([int]$res.StatusCode -eq 503) {continue}
                if (!$res.IsSuccessStatusCode) {throw 'WebUI readiness check failed.'}
                Assert-PanelOwner
                $config=(Wait-LocalTask ($http.GetStringAsync("$url/api/config"))) | ConvertFrom-Json -AsHashtable
                if ($config.version -ne '0.14.3' -or $config.features.auth -ne $true -or $config.features.enable_signup -ne $false -or $config['onboarding']) {throw 'Could not verify the version, account or registration settings.'}
                Assert-SessionActive
                Assert-Owner
                Assert-PanelOwner
                if (!(Test-Entry "$base\account.ok")) { Write-Exclusive "$base\account.ok" ([byte[]]@(1)) }
                if ($ctx -ge 65536) { Assert-ProfileMemory $ctx (Get-FreeVRAM) -Loaded }
                $report.ReadyGpu=Get-GpuSnapshot
                $report.Session='SESSION_FAILED'
                $ready=$true
                if ($trayReady) { $null=$trayReady.Set() }
                "PANEL OK | $url | login admin@example.com | model private-qwen"
                if ($trayReady) { 'Stop this session from its tray icon.' }
                else { "Run Stop-PrivateAI.ps1 -SessionId $sessionId in another window." }
            }
            if ($openRequest -and $openRequest.WaitOne(0)) {
                $null=$openRequest.Reset()
                Assert-Owner
                Assert-PanelOwner
                Assert-SessionActive
                $browser=[Diagnostics.ProcessStartInfo]::new($url)
                $browser.UseShellExecute=$true
                try {
                    $window=[Diagnostics.Process]::Start($browser)
                    if ($window) { $window.Dispose() }
                } catch { "Browser unavailable. Open $url manually." }
            }
        }
    } catch [OperationCanceledException] {
        if ($_.Exception.Data['PrivateAIStop']) { $report.Session='OPERATOR_STOP' }
        throw
    } finally {
        if ($trayReady) { $null=$trayReady.Reset() }
        $http.Dispose()
        if ($ui) {
            $report.Panel='WEBUI_SHUTDOWN_FAILED'
            try {
                if ($ui.HasExited) { throw 'WebUI exited unexpectedly.' }
                $ui.StandardInput.Close()
                if (!$ui.WaitForExit(20000)) {
                    $report.Panel='WEBUI_SHUTDOWN_TIMEOUT'
                    $ui.Kill($true)
                    if (!$ui.WaitForExit(5000)) { throw 'WebUI shutdown unconfirmed.' }
                    $report.Panel='WEBUI_FORCED_STOP'
                    throw 'WebUI required forced shutdown. Check data before restarting.'
                }
                if ($ui.ExitCode -ne 0) { throw "WebUI shutdown failed with code $($ui.ExitCode)." }
            } finally { $ui.Dispose() }
            if (@(Get-PanelSockets).Count) {throw 'Check port 18090 after shutdown.'}
            $report.Panel='WEBUI_STOPPED'
            'PANEL STOP OK | port 18090 free'
        }
    }
}
