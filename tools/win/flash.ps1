# PowerShell: flash a boot image to slot B and switch slot, with serial guard.
# Usage: .\flash.ps1 -Image C:\path\to\images\boot-b.img [-Misc C:\path\to\images\misc-slot-b.img]
param(
    [Parameter(Mandatory=$true)][string]$Image,
    [string]$Misc = "C:\path\to\images\misc-slot-b.img",
    [string]$Serial = "YOUR_DEVICE_SERIAL"
)
$ErrorActionPreference = "Stop"
$fb = "C:\platform-tools\fastboot.exe"

Write-Host "== fastboot devices (must contain $Serial) =="
$devs = & $fb devices 2>&1 | Out-String
Write-Host $devs
if ($devs -notmatch [regex]::Escape($Serial)) {
    throw "serial $Serial not found; aborting. (empty output rc=0 is a false pass)"
}

if (-not (Test-Path $Image)) { throw "image not found: $Image" }
if ($Misc -and -not (Test-Path $Misc)) { throw "misc not found: $Misc" }

if ($Misc) {
    Write-Host "== flash misc (slot switch) =="
    & $fb flash misc ($Misc -replace '\\','/')
    if ($LASTEXITCODE -ne 0) { throw "flash misc failed" }
}

Write-Host "== flash boot_b =="
& $fb flash boot_b ($Image -replace '\\','/')
if ($LASTEXITCODE -ne 0) { throw "flash boot_b failed" }

Write-Host "== reboot =="
& $fb reboot
Write-Host "done. wait ~5s then attach USB (enx) and ping 192.168.7.2"
