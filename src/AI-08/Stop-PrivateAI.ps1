#requires -Version 7.2
param([Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{32}$')][string]$SessionId)
$ErrorActionPreference='Stop'
if (!$IsWindows) { throw 'Windows required.' }
$channel="Local\PAW121-$($SessionId.ToLowerInvariant())"
$signal=$ack=$null
try {
    $signal=[Threading.EventWaitHandle]::OpenExisting("$channel-stop")
    $ack=[Threading.EventWaitHandle]::OpenExisting("$channel-ack")
    $null=$signal.Set()
    if (!$ack.WaitOne(10000)) { throw 'Request sent but not acknowledged. Check the controller.' }
    'Request acknowledged. Wait for STOP OK in the controller before resuming research.'
} catch [Threading.WaitHandleCannotBeOpenedException] {
    throw 'Console session unavailable. For tray sessions use the owning tray icon.'
} finally {
    if ($signal) { $signal.Dispose() }
    if ($ack) { $ack.Dispose() }
}
