#requires -Version 7.2
Describe 'Private AI session safety' {
    BeforeEach {
        . "$PSScriptRoot/../src/AI-08/Session.ps1"
        $stop=[Threading.ManualResetEvent]::new($false)
        $ack=[Threading.ManualResetEvent]::new($false)
        $child=@{HasExited=$false}
        $trayParent=@{HasExited=$false}
    }
    It 'accepts all six profiles in the controller and maps them in menu order' {
        $command=Get-Command "$PSScriptRoot/../src/AI-08/Start-PrivateAI.ps1"
        $names=($command.Parameters['Profile'].Attributes | Where-Object { $_ -is [Management.Automation.ValidateSetAttribute] }).ValidValues
        ($names -join ',') | Should Be 'Fast,Standard,Long,Extended,Advanced,Ultra'
        (($names | ForEach-Object { Get-ProfileContext $_ }) -join ',') | Should Be '8192,16384,32768,65536,98304,131072'
    }
    It 'checks memory before and after loading Extended and Advanced' {
        foreach ($size in 65536,98304) {
            Assert-ProfileMemory $size 11264
            Assert-ProfileMemory $size 2048 -Loaded
            { Assert-ProfileMemory $size 11263 } | Should Throw 'Insufficient free VRAM'
            { Assert-ProfileMemory $size 2047 -Loaded } | Should Throw 'Insufficient free VRAM'
        }
    }
    It 'requires 12 GiB free before Ultra launch' {
        Assert-ProfileMemory 131072 12288
        { Assert-ProfileMemory 131072 12287 } | Should Throw 'Insufficient free VRAM'
    }
    It 'requires 2 GiB remaining before Ultra becomes ready' {
        Assert-ProfileMemory 131072 2048 -Loaded
        { Assert-ProfileMemory 131072 2047 -Loaded } | Should Throw 'Insufficient free VRAM'
    }
    It 'keeps Long at its original startup threshold' {
        Assert-ProfileMemory 32768 11264
        { Assert-ProfileMemory 32768 11263 } | Should Throw 'Insufficient free VRAM'
    }
    It 'rejects a silent downgrade of Ultra' {
        { Confirm-Context @{default_generation_settings=@{n_ctx=32768}} 131072 } | Should Throw 'mismatched'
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
