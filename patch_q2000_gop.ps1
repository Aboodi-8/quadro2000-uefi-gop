param(
    [Parameter(Mandatory = $true)]
    [string]$StockRom,

    [Parameter(Mandatory = $true)]
    [string]$DonorRom,

    [string]$OutRom = ".\Q2000_17.ROM",

    [int]$EepromLimitBytes = 131072
)

$ErrorActionPreference = 'Stop'

function Get-SumMod256([byte[]]$Data) {
    $sum = 0
    foreach ($b in $Data) { $sum = ($sum + $b) -band 0xFF }
    return $sum
}

function Set-RomChecksum([byte[]]$Data) {
    $sum = 0
    for ($i = 0; $i -lt ($Data.Length - 1); $i++) {
        $sum = ($sum + $Data[$i]) -band 0xFF
    }
    $Data[$Data.Length - 1] = (256 - $sum) -band 0xFF
}

if (-not (Test-Path -LiteralPath $StockRom)) { throw "Stock ROM not found: $StockRom" }
if (-not (Test-Path -LiteralPath $DonorRom)) { throw "Donor ROM not found: $DonorRom" }

$legacy = [byte[]][System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $StockRom)).Clone()
$donor  = [byte[]][System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $DonorRom))

# 1. Validate stock Quadro 2000 legacy ROM
if ($legacy.Length -lt 512 -or $legacy[0] -ne 0x55 -or $legacy[1] -ne 0xAA) {
    throw "Stock ROM does not start with 0x55 0xAA."
}
$pcirOff = [BitConverter]::ToUInt16($legacy, 0x18)
if ($pcirOff + 0x24 -gt $legacy.Length) { throw "Stock ROM PCIR offset out of range." }
if ([System.Text.Encoding]::ASCII.GetString($legacy, $pcirOff, 4) -ne 'PCIR') {
    throw "Stock ROM PCIR signature not found at 0x$($pcirOff.ToString('X'))."
}
$sVid = [BitConverter]::ToUInt16($legacy, $pcirOff + 4)
$sDid = [BitConverter]::ToUInt16($legacy, $pcirOff + 6)
$sLen = [BitConverter]::ToUInt16($legacy, $pcirOff + 0x10) * 512
$sCt  = $legacy[$pcirOff + 0x14]
$sInd = $legacy[$pcirOff + 0x15]
if ($sVid -ne 0x10DE -or $sDid -ne 0x0DD8) {
    throw ("Stock ROM is {0:X4}:{1:X4}, expected 10DE:0DD8 (NVIDIA Quadro 2000)." -f $sVid, $sDid)
}
if ($sCt -ne 0x00) { throw "Stock ROM first image is not x86 legacy (CodeType=0x$($sCt.ToString('X2')))." }
if (($sInd -band 0x80) -eq 0) { throw "Stock ROM already has another image after Image[0]." }
if ([System.Text.Encoding]::ASCII.GetString($legacy, $pcirOff + 0x20, 4) -eq 'NPDE') {
    throw "Stock ROM has an unexpected NPDE header; aborting."
}
if ($sLen -ne $legacy.Length) {
    Write-Host "Note: Stock file is $($legacy.Length) bytes; trimming to actual image length $sLen bytes." -ForegroundColor Yellow
    $trimmed = New-Object byte[] $sLen
    [Array]::Copy($legacy, 0, $trimmed, 0, $sLen)
    $legacy = $trimmed
}
if ((Get-SumMod256 $legacy) -ne 0) {
    throw "Stock ROM checksum check failed (expected 0x00)."
}

# 2. Extract CodeType=0x03 EFI GOP image from donor ROM
$efi = $null
$off = 0
while ($off -ge 0 -and ($off + 0x20) -le $donor.Length) {
    if ([BitConverter]::ToUInt16($donor, $off) -ne 0xAA55) { break }
    $dPcir = $off + [BitConverter]::ToUInt16($donor, $off + 0x18)
    if ($dPcir + 0x16 -gt $donor.Length) { break }
    if ([System.Text.Encoding]::ASCII.GetString($donor, $dPcir, 4) -ne 'PCIR') { break }
    $dLen = [BitConverter]::ToUInt16($donor, $dPcir + 0x10) * 512
    $dCt  = $donor[$dPcir + 0x14]
    $dInd = $donor[$dPcir + 0x15]
    if ($dCt -eq 0x03) {
        $efi = New-Object byte[] $dLen
        [Array]::Copy($donor, $off, $efi, 0, $dLen)
        break
    }
    if (($dInd -band 0x80) -ne 0 -or $dLen -eq 0) { break }
    $off += $dLen
}
if ($null -eq $efi) { throw "No EFI GOP image (CodeType=0x03) found in donor ROM." }

# Validate extracted EFI image header (expect standard PCI 3.0 EFI ROM with no NPDE)
$ePcirOff = [BitConverter]::ToUInt16($efi, 0x18)
$eImgOff  = [BitConverter]::ToUInt16($efi, 0x16)
$eVid     = [BitConverter]::ToUInt16($efi, $ePcirOff + 4)
$eDid     = [BitConverter]::ToUInt16($efi, $ePcirOff + 6)
if ($eVid -ne 0x10DE) { throw "Donor EFI image vendor is not 10DE." }
if ($ePcirOff -ne 0x1C -or $eImgOff -ne 0x38) {
    Write-Host ("Warning: Donor EFI layout (PCIR=0x{0:X}, imgOff=0x{1:X}) differs from tested 0x10017 (0x1C / 0x38)." -f $ePcirOff, $eImgOff) -ForegroundColor Yellow
}
if ((Get-SumMod256 $efi) -ne 0) { throw "Donor EFI image checksum check failed." }

# Show SHA-256 of extracted donor EFI block
$sha256 = [System.Security.Cryptography.SHA256]::Create()
$efiHash = ([BitConverter]::ToString($sha256.ComputeHash($efi))).Replace('-', '')
Write-Host ("Extracted donor EFI: {0} bytes | VID:DID={1:X4}:{2:X4} | SHA256={3}" -f $efi.Length, $eVid, $eDid, $efiHash)
$known = @(
    '623DD528EBA56DD16950164B39D23612B725F3BCB34490C814DD4261E4BB9DD2', # MSI GT 730 0x10017
    'C26376595694AE616643504B23B665A0FA2A640AE41DB2635AC186CE794A68D8'  # Gigabyte GT 630 0x10017
)
if ($known -notcontains $efiHash) {
    Write-Host "Note: Donor EFI SHA-256 is not one of the tested GT 730/GT 630 0x10017 hashes. Double-check before flashing." -ForegroundColor Yellow
}

# 3. Size check against physical EEPROM limit
$totalLen = $legacy.Length + $efi.Length
if ($totalLen -gt $EepromLimitBytes) {
    throw "ABORT: Combined ROM ($totalLen bytes) exceeds EEPROM limit ($EepromLimitBytes bytes)!"
}

# 4. Patch legacy ROM (clear last-image bit 0x80 -> 0x00 and fix checksum)
$legacy[$pcirOff + 0x15] = $legacy[$pcirOff + 0x15] -band 0x7F
Set-RomChecksum $legacy

# 5. Patch EFI ROM (copy VID:DID and class code from Quadro 2000, keep last-image bit 0x80, fix checksum)
for ($i = 0; $i -lt 4; $i++) { $efi[$ePcirOff + 4 + $i] = $legacy[$pcirOff + 4 + $i] }
for ($i = 0; $i -lt 3; $i++) { $efi[$ePcirOff + 0x0D + $i] = $legacy[$pcirOff + 0x0D + $i] }
$efi[$ePcirOff + 0x15] = $efi[$ePcirOff + 0x15] -bor 0x80
if ([System.Text.Encoding]::ASCII.GetString($efi, 0x40, 4) -eq 'NPDE') {
    $efi[0x4A] = $efi[0x4A] -bor 0x80
}
Set-RomChecksum $efi

if ((Get-SumMod256 $legacy) -ne 0 -or (Get-SumMod256 $efi) -ne 0) {
    throw "Post-patch checksum verification failed!"
}

# 6. Combine and write
$combined = New-Object byte[] $totalLen
[Array]::Copy($legacy, 0, $combined, 0, $legacy.Length)
[Array]::Copy($efi, 0, $combined, $legacy.Length, $efi.Length)
$outFull = [System.IO.Path]::GetFullPath($OutRom)
$outDir = Split-Path -Parent $outFull
if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
[System.IO.File]::WriteAllBytes($outFull, $combined)

$outHash = ([BitConverter]::ToString($sha256.ComputeHash($combined))).Replace('-', '')
Write-Host ("Done! Wrote: {0}" -f $outFull) -ForegroundColor Green
Write-Host ("Size: {0} bytes ({1} bytes free under {2}-byte limit)" -f $totalLen, ($EepromLimitBytes - $totalLen), $EepromLimitBytes)
Write-Host ("SHA256: {0}" -f $outHash)
