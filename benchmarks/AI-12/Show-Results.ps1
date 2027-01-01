#requires -Version 7.5
$ErrorActionPreference='Stop'
$folder=Join-Path $PSScriptRoot '../../artifacts/AI-12'
if (!(Test-Path -LiteralPath $folder)) { Write-Warning 'No AI-12 reports yet.'; return }
foreach ($file in Get-ChildItem -LiteralPath $folder -File -Filter '*.json' | Sort-Object LastWriteTime) {
    $data=Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
    $s=$data.Shutdown
    $verified=($data.Context -eq $data.Verified -and $data.Phase -eq 'Complete' -and
        $s.Engine -eq 'ENGINE_STOPPED' -and $s.Job -eq 'JOB_EMPTY' -and
        $s.Ports -eq 'PORTS_FREE' -and $s.Vram -eq 'VRAM_RECOVERED')
    [pscustomobject]@{
        Context=$data.Context;Phase=$data.Phase;RunAndCleanupOK=$verified
        Retrieval=$data.Cases.Retrieval.RetrievalPass
        MinFreeMiB=$data.Metrics.MinFreeMiB;MaxTempC=$data.Metrics.MaxTempC
        MinRamMiB=$data.Metrics.MinRamMiB;MaxWatts=$data.Metrics.MaxWatts
        ShortTokSec=$data.Cases.Short.DecodeTokSec;LongTokSec=$data.Cases.Generation.DecodeTokSec
        LongPromptTokSec=$data.Cases.Generation.PromptTokSec;Recovery=$s.Vram;File=$file.Name
    }
}
