#requires -Version 7.2
$ErrorActionPreference='Stop'
$compiler="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (!$IsWindows -or !(Test-Path -LiteralPath $compiler)) { throw 'Windows x64 and .NET Framework compiler required.' }
$src=Join-Path $PSScriptRoot 'src'
$target=Join-Path $PSScriptRoot ("artifacts/PrivateAI-1.3.0-dev4-"+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$target/AI-08"
$files='Check-Context.ps1','Common.ps1','Install-WebUI.ps1','panel.py','README.md','requirements.txt',
    'runtime.json','Diagnostics.ps1','Session.ps1','SessionJob.cs','Start-PrivateAI.ps1','Stop-PrivateAI.ps1','WebUI.ps1'
foreach ($name in $files) { [IO.File]::Copy("$src/AI-08/$name","$target/AI-08/$name") }
foreach ($name in 'PrivateAI.cs','START.txt') { [IO.File]::Copy("$src/$name","$target/$name") }
& $compiler /nologo /target:winexe /codepage:65001 /platform:x64 /optimize+ "/out:$target\PrivateAI.exe" /reference:System.Windows.Forms.dll /reference:System.Drawing.dll "$target\PrivateAI.cs"
if ($LASTEXITCODE -ne 0) { throw 'Tray compilation failed.' }
$hashes=[ordered]@{}
foreach ($file in Get-ChildItem -LiteralPath $target -File -Recurse | Sort-Object FullName) {
    $relative=[IO.Path]::GetRelativePath($target,$file.FullName).Replace('\','/')
    $hashes[$relative]=(Get-FileHash -LiteralPath $file.FullName).Hash
}
$hashes | ConvertTo-Json | Set-Content -LiteralPath "$target/SHA256.json" -Encoding utf8NoBOM
$target
