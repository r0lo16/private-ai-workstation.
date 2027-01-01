Describe 'AI-12 offline benchmark checks' {
    BeforeEach {
        . "$PSScriptRoot/Workload.ps1"
        $sample=ConvertFrom-GpuSample 'NVIDIA GeForce RTX 5070 Ti, 2048, 79.99, 97, 256.75' 10240
    }
    It 'requires research confirmation before any device check' {
        { & "$PSScriptRoot/Invoke-ContextBenchmark.ps1" -Apply } | Should Throw 'Confirm that research is idle'
    }
    It 'accepts exact memory thresholds' {
        Assert-Budget $sample
        $sample.TempC | Should Be 79.99
        $sample.Watts | Should Be 256.75
    }
    It 'rejects incomplete sensor readings' {
        { ConvertFrom-GpuSample 'NVIDIA GeForce RTX 5070 Ti, 12000, N/A, 0, 15' 50000 } | Should Throw 'GPU telemetry'
    }
    It 'rejects low free VRAM' {
        $sample.FreeMiB=2047
        { Assert-Budget $sample } | Should Throw 'GPU reserve'
    }
    It 'rejects low system RAM' {
        $sample.RamMiB=10239
        { Assert-Budget $sample } | Should Throw 'System RAM'
    }
    It 'retains the last unsafe sample' {
        $metrics=@{Samples=0;MinFreeMiB=16384;MinRamMiB=65536;MaxTempC=0;MaxLoadPct=0;MaxWatts=0.0}
        $sample.TempC=80
        try { Update-Metrics $metrics $sample } catch {}
        $metrics.MaxTempC | Should Be 80
        { Assert-Budget $sample } | Should Throw 'temperature limit'
    }
    It 'calibrates every profile and grades the three keys without a server' {
        function Invoke-LocalJson($Route,$Body) {
            if ($Route -eq 'tokenize') {
                $size=([regex]::Matches($Body.content,'ordinary').Count*7)+30
                return [pscustomobject]@{tokens=[int[]]::new($size)}
            }
            $length=if ($Body.messages[0].content.Length -lt 100) { 40 } else { $sizeTarget }
            [pscustomobject]@{usage=@{prompt_tokens=$length;completion_tokens=12}
                choices=@(@{message=@{content='73921 48163 62547'}})
                timings=[pscustomobject]@{prompt_per_second=200;predicted_per_second=100}}
        }
        foreach ($ctx in 32768,65536,98304,131072) {
            $sizeTarget=[int]($ctx*0.75)
            $cases=[ordered]@{}
            Invoke-Workload $ctx $cases
            $cases.Retrieval.RetrievalPass | Should Be $true
            $cases.Generation.DecodeTokSec | Should Be 100
            ([math]::Abs($cases.RawTokens-$sizeTarget) -le 32) | Should Be $true
        }
    }
    It 'rejects truncated long input' {
        function Measure-Input($Text) { 24576 }
        function Invoke-LocalJson($Route,$Body) {
            [pscustomobject]@{usage=@{prompt_tokens=100;completion_tokens=5}}
        }
        { Invoke-Workload 32768 @{} } | Should Throw 'truncated prompt'
    }
}
