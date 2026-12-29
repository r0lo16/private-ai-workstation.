#requires -Version 7.5
[CmdletBinding(SupportsShouldProcess)]
param([switch]$Apply,[switch]$ResearchIdle)
. "$PSScriptRoot/Common.ps1"
Assert-Volume
Assert-Project
$base="$Root\webui08"
$lock="$PSScriptRoot\requirements.txt"
if ((Get-FileHash -LiteralPath $lock).Hash -ne '8ac9e1087b439db1a6e0b83a04aa5edef60f600451f23bf03e7938fe890ab4f0') { throw 'Package list checksum mismatch.' }
if (Test-Entry $base) {
    if (Test-Path -LiteralPath "$base\installed.txt") { 'Already installed. Continue with Start-PrivateAI.ps1.';return }
    throw 'Folder already exists. Keep a copy under another name and check its contents before retrying.'
}
if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') { throw 'Windows x64 required.' }
if ([IO.DriveInfo]::new('D').AvailableFreeSpace -lt 15GB) { throw 'At least 15 GiB of free space required.' }
if (@(Get-NetTCPConnection -State Listen | Where-Object LocalPort -in 18089,18090).Count) { throw 'Port 18089 or 18090 is in use.' }
"PLAN OK | $base | Open WebUI 0.14.3 | Python 3.12.16 | uv 0.14.0 | downloads from PyPI and GitHub | services stay off"
if (!$Apply) {return}
if (!$ResearchIdle) {throw 'Confirm that NSM research is paused.'}
if (!$PSCmdlet.ShouldProcess($base,'Install Open WebUI locally')) {return}
$acl=[Security.AccessControl.DirectorySecurity]::new()
$acl.SetAccessRuleProtection($true,$false)
$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
$acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
[IO.FileSystemAclExtensions]::Create([IO.DirectoryInfo]::new($base),$acl)
$wheel="$base\uv.zip"
Invoke-WebRequest -Uri 'https://files.pythonhosted.org/packages/bf/58/06a44d31faa6c149eb8ff52b5f8788a1a7ab49a99600d648c49c96d0f53d/uv-0.14.0-py3-none-win_amd64.whl' -OutFile $wheel
if ((Get-FileHash -LiteralPath $wheel).Hash -ne 'bf2aa77b0798ddc74520593c4a89f37deca603761eec08a792587a934f42ecb3') {throw 'uv checksum mismatch.'}
$uv="$base\uv.exe"
$z=[IO.Compression.ZipFile]::OpenRead($wheel)
try { [IO.Compression.ZipFileExtensions]::ExtractToFile($z.GetEntry('uv-0.14.0.data/scripts/uv.exe'),$uv) } finally { $z.Dispose() }
function Invoke-LocalUv([string[]]$Arguments) {
    $info=[Diagnostics.ProcessStartInfo]::new($uv)
    $info.UseShellExecute=$false
    $info.WorkingDirectory=$base
    foreach ($k in @($info.Environment.Keys)) { if ($k -match '^(UV_|PIP_|PYTHON|VIRTUAL_ENV|CONDA_)') { $null=$info.Environment.Remove($k) } }
    $info.Environment['UV_CACHE_DIR']="$base\cache"
    $info.Environment['UV_PYTHON_INSTALL_DIR']="$base\python"
    $info.Environment['UV_PYTHON_BIN_DIR']="$base\tools"
    foreach ($a in (@('--no-config','--no-progress')+$Arguments)) { $info.ArgumentList.Add($a) }
    $p=[Diagnostics.Process]::Start($info)
    try { $p.WaitForExit(); if ($p.ExitCode) {throw "uv exited with code $($p.ExitCode)."} } finally { $p.Dispose() }
}
Invoke-LocalUv -Arguments @('python','install','3.12.16','--no-bin','--no-registry')
$exes=@(Get-ChildItem "$base\python" -Filter python.exe -Recurse -File | Where-Object FullName -Match 'cpython-3\.12\.16-windows-x86_64-none\\(install\\)?python.exe$')
if ($exes.Count -ne 1) {throw 'Could not locate the dedicated Python 3.12.16 installation.'}
$python=$exes[0].FullName
Invoke-LocalUv -Arguments @('pip','install','--python',$python,'--target',"$base\packages",'--default-index','https://pypi.org/simple','--require-hashes','--only-binary',':all:','--link-mode','copy','-r',$lock)
if (!(Test-Entry "$base\packages\open_webui\frontend\index.html")) {throw 'Missing WebUI files.'}
$null=[IO.Directory]::CreateDirectory("$base\data")
Write-Exclusive "$base\installed.txt" ([Text.Encoding]::UTF8.GetBytes($python))
'INSTALL OK | GPU inference and WebUI remain off'
