#requires -Version 7.2
$ErrorActionPreference = 'Stop'

# Pure mock tests — no GPU, no HTTP calls, no processes touched.
$passed = 0
function Assert-Equal($Actual, $Expected, [string]$Name) {
    if ($Actual -ne $Expected) { throw "FAIL | $Name | expected=$Expected actual=$Actual" }
    $script:passed++
    "PASS | $Name"
}

. "$PSScriptRoot/../src/AI-08/Session.ps1"
foreach ($case in @{Fast=8192;Standard=16384;Long=32768;Extended=65536;Advanced=98304;Ultra=131072}.GetEnumerator()) {
    $ctx=Get-ProfileContext $case.Key
    Assert-Equal $ctx $case.Value "Profile $($case.Key)"
    $props=@{default_generation_settings=@{n_ctx=[long]$ctx}}
    Assert-Equal (Confirm-Context $props $ctx) $case.Value "Server match $ctx"
}
foreach ($invalid in 16384,0,-1,'32768',32767.9,$null,2147483648) {
    $failed=$false
    try { $null=Confirm-Context @{default_generation_settings=@{n_ctx=$invalid}} 32768 }
    catch { $failed=$_.Exception.Message -like 'Invalid or mismatched*' }
    Assert-Equal $failed $true "Reject invalid context [$invalid]"
}
"ALL MOCK TESTS PASSED ($passed checks)"
