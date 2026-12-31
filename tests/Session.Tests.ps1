#requires -Version 7.2
Describe 'Private AI session safety' {
    BeforeEach {
        . "$PSScriptRoot/../src/AI-08/Session.ps1"
        $stop=[Threading.ManualResetEvent]::new($false)
        $ack=[Threading.ManualResetEvent]::new($false)
        $child=@{HasExited=$false}
        $trayParent=@{HasExited=$false}
    }
    AfterEach {
        $stop.Dispose()
        $ack.Dispose()
    }
    It 'does not acknowledge an engine failure as operator stop' {
        $child.HasExited=$true
        $null=$stop.Set()
        { Assert-SessionActive } | Should Throw 'Engine exited'
        $ack.WaitOne(0) | Should Be $false
    }
    It 'treats a lost tray as a failure' {
        $trayParent.HasExited=$true
        { Assert-SessionActive } | Should Throw 'Tray controller lost'
    }
    It 'acknowledges an operator request with a distinct exception' {
        $null=$stop.Set()
        $accepted=$false
        try { Assert-SessionActive }
        catch [OperationCanceledException] { $accepted=$_.Exception.Data['PrivateAIStop'] }
        $accepted | Should Be $true
        $ack.WaitOne(0) | Should Be $true
    }
    It 'resets the stable sample count after a dip' {
        $samples=[Collections.Generic.Queue[int]]::new([int[]](11488,11487,11488,11489,11490))
        function Get-FreeVRAM { $samples.Dequeue() }
        function Start-Sleep([int]$Seconds) {}
        Wait-VramRecovery 12000 | Should Be 11490
    }
    It 'fails closed on a VRAM timeout' {
        function Get-FreeVRAM { 11487 }
        function Start-Sleep([int]$Seconds) {}
        { Wait-VramRecovery 12000 0 } | Should Throw 'VRAM recovery unconfirmed'
    }
    It 'rejects a missing context' {
        { Confirm-Context @{} 32768 } | Should Throw 'Invalid or mismatched'
    }
    It 'rejects an unrelated listener on the panel port' {
        . "$PSScriptRoot/../src/AI-08/WebUI.ps1"
        $ui=@{Id=42;HasExited=$false}
        function Get-PanelSockets { @{OwningProcess=43;LocalAddress='127.0.0.1'} }
        { Assert-PanelOwner } | Should Throw 'Could not verify'
    }
    It 'rejects a wildcard listener even with the expected PID' {
        . "$PSScriptRoot/../src/AI-08/WebUI.ps1"
        $ui=@{Id=42;HasExited=$false}
        function Get-PanelSockets { @{OwningProcess=42;LocalAddress='0.0.0.0'} }
        { Assert-PanelOwner } | Should Throw 'Could not verify'
    }
    It 'accepts the unique expected loopback panel owner' {
        . "$PSScriptRoot/../src/AI-08/WebUI.ps1"
        $ui=@{Id=42;HasExited=$false}
        function Get-PanelSockets { @{OwningProcess=42;LocalAddress='127.0.0.1'} }
        Assert-PanelOwner
    }
    It 'addresses only the specified synthetic console session' {
        $id=[guid]::NewGuid().ToString('N')
        $request=[Threading.EventWaitHandle]::new($false,'ManualReset',"Local\PAW121-$id-stop")
        $receipt=[Threading.EventWaitHandle]::new($true,'ManualReset',"Local\PAW121-$id-ack")
        try {
            $null=& "$PSScriptRoot/../src/AI-08/Stop-PrivateAI.ps1" -SessionId $id
            $request.WaitOne(0) | Should Be $true
            $stop.WaitOne(0) | Should Be $false
        } finally {
            $receipt.Dispose()
            $request.Dispose()
        }
    }
}
