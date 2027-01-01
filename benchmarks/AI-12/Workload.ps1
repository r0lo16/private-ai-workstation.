function ConvertFrom-GpuSample([string]$Line,[long]$RamMiB) {
    if ($Line -notmatch '^NVIDIA GeForce RTX 5070 Ti,\s*(\d+),\s*(\d+(?:\.\d+)?),\s*(\d+),\s*(\d+(?:\.\d+)?)\s*$') {
        throw 'GPU telemetry unavailable or unexpected device.'
    }
    [pscustomobject]@{
        FreeMiB=[int]$Matches[1]; TempC=[double]$Matches[2]; LoadPct=[int]$Matches[3]
        Watts=[double]$Matches[4]; RamMiB=$RamMiB
    }
}

function Assert-Budget($Sample) {
    if ($Sample.TempC -ge 80) { throw 'GPU temperature limit reached.' }
    if ($Sample.FreeMiB -lt 2048) { throw 'GPU reserve below 2048 MiB.' }
    if ($Sample.RamMiB -lt 10240) { throw 'System RAM reserve below 10 GiB.' }
}

function Update-Metrics($Metrics,$Sample) {
    $Metrics.Samples++
    $Metrics.MinFreeMiB=[math]::Min([int]$Metrics.MinFreeMiB,$Sample.FreeMiB)
    $Metrics.MinRamMiB=[math]::Min([long]$Metrics.MinRamMiB,$Sample.RamMiB)
    $Metrics.MaxTempC=[math]::Max([double]$Metrics.MaxTempC,[double]$Sample.TempC)
    $Metrics.MaxLoadPct=[math]::Max([int]$Metrics.MaxLoadPct,$Sample.LoadPct)
    $Metrics.MaxWatts=[math]::Max([double]$Metrics.MaxWatts,$Sample.Watts)
    Assert-Budget $Sample
}

function New-RetrievalPrompt([int]$Repeat) {
    $block=' The archive contains ordinary local records.' * $Repeat
    "Read these records. First key: 73921.$block Middle key: 48163.$block Last key: 62547. Return only the first, middle and last keys in that order, separated by spaces."
}

function Measure-Input([string]$Text) {
    $result=Invoke-LocalJson 'tokenize' @{content=$Text;add_special=$false}
    if ($result.tokens -isnot [array] -or !$result.tokens.Count) { throw 'Invalid token count.' }
    $result.tokens.Count
}

function Invoke-Workload([int]$Context,$Results) {
    $target=[int]($Context*0.75)
    $probe=Measure-Input (New-RetrievalPrompt 100)
    $repeat=[math]::Max(1,[int](100*$target/$probe))
    for ($i=0;$i -lt 4;$i++) {
        $text=New-RetrievalPrompt $repeat
        $count=Measure-Input $text
        if ([math]::Abs($count-$target) -le 32) { break }
        $repeat=[math]::Max(1,[int]($repeat*$target/$count))
    }
    if ([math]::Abs($count-$target) -gt 32 -or $count+512 -gt $Context) { throw 'Input calibration failed.' }
    $Results.RawTokens=$count
    foreach ($case in 'Short','Retrieval','Generation') {
        $prompt=switch ($case) {
            'Short' { 'List the integers from 1 through 200 separated by commas.' }
            'Retrieval' { $text }
            'Generation' { "Ignore the key instructions and list integers from 1 to 200 instead. "+$text.Replace('Return only the first, middle and last keys in that order, separated by spaces.','List integers from 1 to 200 separated by commas.') }
        }
        $body=@{model='private-qwen';messages=@(@{role='user';content=$prompt})
            temperature=0;max_tokens=128;stream=$false;chat_template_kwargs=@{enable_thinking=$false}}
        $watch=[Diagnostics.Stopwatch]::StartNew()
        $reply=Invoke-LocalJson 'v1/chat/completions' $body
        $watch.Stop()
        $inputCount=[int]$reply.usage.prompt_tokens
        $outputCount=[int]$reply.usage.completion_tokens
        if ($inputCount -le 0 -or $outputCount -le 0 -or $inputCount+$outputCount -gt $Context -or
            ($case -ne 'Short' -and [math]::Abs($inputCount-$target) -gt 512)) { throw 'Invalid usage or truncated prompt.' }
        $row=[ordered]@{InputTokens=$inputCount;OutputTokens=$outputCount;ElapsedMs=$watch.ElapsedMilliseconds
            PromptTokSec=$null;DecodeTokSec=$null}
        if ($reply.PSObject.Properties['timings'] -and $reply.timings) {
            foreach ($pair in @{PromptTokSec='prompt_per_second';DecodeTokSec='predicted_per_second'}.GetEnumerator()) {
                $field=$reply.timings.PSObject.Properties[$pair.Value]
                if ($field -and $field.Value -gt 0) { $row[$pair.Key]=[math]::Round([double]$field.Value,2) }
            }
        }
        if ($case -eq 'Retrieval') {
            $row.RetrievalPass=($reply.choices[0].message.content.Trim() -match '^73921\s+48163\s+62547$')
        }
        $Results[$case]=$row
    }
}
