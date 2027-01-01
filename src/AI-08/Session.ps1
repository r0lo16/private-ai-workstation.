function Get-ProfileContext([ValidateSet('Fast','Standard','Long','Extended','Advanced','Ultra')][string]$Name) {
    return @{Fast=8192;Standard=16384;Long=32768;Extended=65536;Advanced=98304;Ultra=131072}[$Name]
}

function Confirm-Context($Props, [int]$Expected) {
    $value = $Props.default_generation_settings.n_ctx
    if (($value -isnot [long] -and $value -isnot [int]) -or $value -le 0 -or $value -ne $Expected) {
        throw "Invalid or mismatched server context. Expected $Expected tokens."
    }
    return [int]$value
}

function Assert-SessionActive {
    if ($trayParent -and $trayParent.HasExited) { throw 'Tray controller lost.' }
    if ($child -and $child.HasExited) { throw 'Engine exited unexpectedly.' }
    if ($stop.WaitOne(0)) {
        if ($ack) { $null=$ack.Set() }
        $cancel=[OperationCanceledException]::new('Operator requested shutdown.')
        $cancel.Data['PrivateAIStop']=$true
        throw $cancel
    }
}

function Wait-VramRecovery([int]$Baseline, [int]$TimeoutSeconds=58, $Report=$null) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $stable=0
    do {
        if ($Report) { $Report.Vram='VRAM_READ_FAILED' }
        $available=Get-FreeVRAM
        if ($available -ge ($Baseline-512)) { $stable++ } else { $stable=0 }
        if ($Report) {
            $Report.AfterMiB=$available
            $Report.Samples++
            $Report.Stable=$stable
            $Report.Vram=if ($stable -ge 3) { 'VRAM_RECOVERED' } else { 'VRAM_RECOVERY_TIMEOUT' }
        }
        if ($stable -ge 3) { return $available }
        Start-Sleep -Seconds 1
    } while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds)
    throw 'VRAM recovery unconfirmed. Keep research paused.'
}

function Assert-ProfileMemory([int]$Context,[int]$FreeMiB,[switch]$Loaded) {
    if ($Loaded -and $Context -lt 65536) { return }
    $minimum=if ($Loaded) { 2048 } elseif ($Context -eq 131072) { 12288 } else { 11264 }
    if ($FreeMiB -lt $minimum) {
        throw "Insufficient free VRAM ($FreeMiB MiB). At least $minimum MiB required."
    }
}
