#requires -Version 7.2
Describe 'Session diagnostics' {
    BeforeEach {
        . "$PSScriptRoot/../src/AI-08/Common.ps1"
        . "$PSScriptRoot/../src/AI-08/Session.ps1"
        . "$PSScriptRoot/../src/AI-08/Diagnostics.ps1"
        $r=New-SessionReport
        $r.BeforeMiB=13690
        $r.RequiredMiB=13178
        $r.Session='OPERATOR_STOP'
        $r.Panel='WEBUI_STOPPED'
        $fake=[pscustomobject]@{HasExited=$false}
        $fake | Add-Member ScriptMethod Kill { $this.HasExited=$true }
        $fake | Add-Member ScriptMethod WaitForExit { $this.HasExited }
        $group=@{ActiveProcesses=0}
        function Get-Listeners {}
        function Get-PanelSockets {}
        function Start-Sleep([int]$Seconds) {}
        function Get-FreeVRAM { 13178 }
    }
    It 'records a successful stop at exactly 512 MiB below baseline' {
        Complete-EngineShutdown $r $fake $group
        $r.Engine | Should Be 'ENGINE_STOPPED'
        $r.Ports | Should Be 'PORTS_FREE'
        $r.Job | Should Be 'JOB_EMPTY'
        $r.Vram | Should Be 'VRAM_RECOVERED'
        $r.Stable | Should Be 3
    }
    It 'reports the observed deficit separately from engine shutdown' {
        function Get-FreeVRAM { 12537 }
        $failed=$false
        try { Wait-VramRecovery 13690 0 $r } catch { $failed=$true }
        $failed | Should Be $true
        $r.Vram | Should Be 'VRAM_RECOVERY_TIMEOUT'
        $r.AfterMiB | Should Be 12537
        $r.Stable | Should Be 0
    }
    It 'keeps a failed measurement distinct from a timeout' {
        function Get-FreeVRAM { throw 'Synthetic failure' }
        try { Complete-EngineShutdown $r $fake $group } catch {}
        $r.Engine | Should Be 'ENGINE_STOPPED'
        $r.Vram | Should Be 'VRAM_READ_FAILED'
    }
    It 'retains a shutdown timeout even after the job and ports are clear' {
        function Wait-VramRecovery($Baseline,$Report) {
            $Report.AfterMiB=12537
            $Report.Vram='VRAM_RECOVERY_TIMEOUT'
            throw 'Synthetic timeout'
        }
        $failed=$false
        try { Complete-EngineShutdown $r $fake $group } catch { $failed=$true }
        $failed | Should Be $true
        $r.Engine | Should Be 'ENGINE_STOPPED'
        $r.Job | Should Be 'JOB_EMPTY'
        $r.Ports | Should Be 'PORTS_FREE'
        $r.Vram | Should Be 'VRAM_RECOVERY_TIMEOUT'
    }
    It 'does not report an unexpected engine exit as a controlled stop' {
        $fake.HasExited=$true
        $failed=$false
        try { Complete-EngineShutdown $r $fake $group } catch { $failed=$true }
        $failed | Should Be $true
        $r.Engine | Should Be 'ENGINE_EXITED_UNEXPECTEDLY'
    }
    It 'detects a busy port independently of the job' {
        function Get-PanelSockets { 1 }
        try { Complete-EngineShutdown $r $fake $group } catch {}
        $r.Job | Should Be 'JOB_EMPTY'
        $r.Ports | Should Be 'PORT_CHECK_FAILED'
        $r.Vram | Should Be 'VRAM_NOT_CHECKED'
    }
    It 'keeps only the latest bounded report in an isolated folder' {
        $token='SYNTHETIC-CANARY'
        Save-SessionReport $r $TestDrive | Should Be $true
        $r.AfterMiB=12537
        Save-SessionReport $r $TestDrive | Should Be $true
        $file=Get-Item "$TestDrive/PrivateAI-dev2-last.json"
        ($file.Length -le 16384) | Should Be $true
        $text=Get-Content $file.FullName -Raw
        $text.Contains($token) | Should Be $false
        ($text | ConvertFrom-Json).AfterMiB | Should Be 12537
    }
    It 'does not replace a report with oversized telemetry' {
        $r.AfterGpu='x'*17000
        Save-SessionReport $r $TestDrive | Should Be $false
    }
}
