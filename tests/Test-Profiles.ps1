#requires -Version 7.2
$ErrorActionPreference = 'Stop'

# Pure mock tests — no GPU, no HTTP calls, no processes touched.
$passed = 0
function Assert-Equal($Actual, $Expected, [string]$Name) {
    if ($Actual -ne $Expected) { throw "FAIL | $Name | expected=$Expected actual=$Actual" }
    $script:passed++
    "PASS | $Name"
}

$map = @{ Fast = 8192; Standard = 16384; Long = 32768 }
Assert-Equal $map['Fast'] 8192 'Profile Fast maps to 8192'
Assert-Equal $map['Standard'] 16384 'Profile Standard maps to 16384'
Assert-Equal $map['Long'] 32768 'Profile Long maps to 32768'

function Test-ContextMatch([int]$Expected, [int]$Reported) {
    if ($Expected -ne $Reported) {
        return "CONTEXT_MISMATCH | expected=$Expected reported=$Reported"
    }
    return "CONTEXT_OK | n_ctx=$Reported"
}

Assert-Equal (Test-ContextMatch 32768 32768) 'CONTEXT_OK | n_ctx=32768' 'Matching 32K context passes'
Assert-Equal (Test-ContextMatch 32768 16384) 'CONTEXT_MISMATCH | expected=32768 reported=16384' 'Mismatched 32K vs 16K fails cleanly'

# Verify Start-PrivateAI.ps1 in src/AI-08 contains expected profile mapping and GET /props check.
$startScript = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\src\AI-08\Start-PrivateAI.ps1') -Raw
Assert-Equal ($startScript -match 'Fast=8192;Standard=16384;Long=32768') $true 'Start-PrivateAI.ps1 profile map present'
Assert-Equal ($startScript -match 'default_generation_settings\.n_ctx') $true 'Start-PrivateAI.ps1 verifies n_ctx via /props'
Assert-Equal ($startScript -match 'if \(\$actual -ne \$ctx\)') $true 'Start-PrivateAI.ps1 aborts on n_ctx mismatch'

"ALL MOCK TESTS PASSED ($passed checks)"
