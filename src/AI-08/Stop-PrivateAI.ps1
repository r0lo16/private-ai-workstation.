#requires -Version 7.2
if (!$IsWindows) { throw 'Windows required.' }
try { $signal = [Threading.EventWaitHandle]::OpenExisting('Local\PrivateAI-18089-Stop-v1') }
catch [Threading.WaitHandleCannotBeOpenedException] { 'No active controller in this session. No action taken.'; return }
try {
    $null = $signal.Set()
    'Stop signal sent. Check the startup window for STOP OK.'
} finally { $signal.Dispose() }
