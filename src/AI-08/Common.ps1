#requires -Version 7.2
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = 'D:\private-ai-workstation'
$Marker = 'private-ai-workstation/AI-05/v1'
$Folders = 'configs','backups','models','bin','scripts','docs','benchmarks','monitoring','tests','docker'

function Assert-Volume {
    if (!$IsWindows) { throw 'Windows and PowerShell 7.2+ are required.' }
    $drive = [IO.DriveInfo]::new('D')
    if (!$drive.IsReady -or $drive.DriveType -ne 'Fixed' -or $drive.DriveFormat -ne 'NTFS') { throw 'Could not verify a local NTFS volume on D:.' }
    $part = @(Get-Partition -DriveLetter D -ErrorAction Stop)
    if ($part.Count -ne 1 -or $part[0].DiskNumber -ne 1 -or $part[0].PartitionNumber -ne 2) { throw 'Drive D mapping differs from AI-02 or is unavailable.' }
    $disk = Get-Disk -Number 1 -ErrorAction Stop
    if ($disk.BusType -ne 'NVMe' -or $disk.IsReadOnly -or $disk.IsOffline) { throw 'Could not verify a writable NVMe drive.' }
    "D: | NTFS | NVMe | free GiB=$([math]::Round($drive.AvailableFreeSpace / 1GB,2))"
}

function Test-Entry([string]$Path) {
    try { $attr = [IO.File]::GetAttributes($Path) }
    catch [IO.FileNotFoundException] { return $false }
    catch [IO.DirectoryNotFoundException] { return $false }
    if ($attr -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse point or link detected. Aborting.' }
    return $true
}
function Assert-Project {
    foreach ($dir in @($Root,"$Root/configs","$Root/backups")) {
        if (!(Test-Entry $dir) -or ![IO.Directory]::Exists($dir)) { throw 'Incomplete AI-05 folder structure.' }
    }
    $id = "$Root/.paw-id"
    if (!(Test-Entry $id) -or [IO.File]::ReadAllText($id) -cne $Marker) { throw 'Invalid project marker. Do not use this folder.' }
}
function Write-Exclusive([string]$Path,[byte[]]$Data) {
    $stream = [IO.File]::Open($Path,'CreateNew','Write','None')
    try { $stream.Write($Data,0,$Data.Length) } finally { $stream.Dispose() }
}
function Read-SmallFile([string]$Path) {
    if (!(Test-Entry $Path) -or [IO.FileInfo]::new($Path).Length -gt 1MB) { throw 'Missing file or file larger than 1 MiB.' }
    return ,([IO.File]::ReadAllBytes($Path))
}
function Get-Digest([byte[]]$Data) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Data))
}
function Assert-Config([byte[]]$Data) {
    $cfg = [Text.Encoding]::UTF8.GetString($Data) | ConvertFrom-Json -AsHashtable
    if ($cfg -isnot [Collections.IDictionary] -or $cfg.Count -ne 4 -or
        $cfg['bind'] -cne '127.0.0.1' -or $cfg['autostart'] -isnot [bool] -or $cfg['autostart'] -or
        $cfg['parallel'] -ne 1 -or $cfg['context'] -notin 4096,8192,16384,32768,65536) {
        throw 'Unsupported or unsafe AI-05 profile.'
    }
}
function Save-Snapshot([byte[]]$Data) {
    $digest = Get-Digest $Data
    $name = 'cfg-' + [guid]::NewGuid().ToString('N') + '.json'
    $file = "$Root/backups/$name"
    $json = @{sha256=$digest; payload=[Convert]::ToBase64String($Data)} | ConvertTo-Json -Compress
    Write-Exclusive $file ([Text.Encoding]::UTF8.GetBytes($json))
    $check = Read-Snapshot $name
    if ((Get-Digest $check) -cne $digest) { throw 'Write verification failed.' }
    "Backup verified | $name | SHA256=$digest"
}
function Read-Snapshot([string]$Name) {
    if ($Name -cnotmatch '\Acfg-[0-9a-f]{32}\.json\z') { throw 'Enter just the cfg-…json backup file name.' }
    $json = [Text.Encoding]::UTF8.GetString((Read-SmallFile "$Root/backups/$Name")) | ConvertFrom-Json
    $data = [Convert]::FromBase64String($json.payload)
    if ((Get-Digest $data) -cne $json.sha256) { throw 'Backup checksum mismatch.' }
    Assert-Config $data
    return ,$data
}
