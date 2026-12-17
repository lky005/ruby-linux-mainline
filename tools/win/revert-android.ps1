# PowerShell: revert to Android slot A (safe fallback).
param(
    [string]$Misc = "C:\path\to\images\misc-slot-a.img",
    [string]$Serial = "YOUR_DEVICE_SERIAL"
)
$ErrorActionPreference = "Stop"
$fb = "C:\platform-tools\fastboot.exe"

$devs = & $fb devices 2>&1 | Out-String
Write-Host $devs
if ($devs -notmatch [regex]::Escape($Serial)) {
    throw "serial $Serial not found; aborting"
}
if (-not (Test-Path $Misc)) { throw "misc not found: $Misc" }

Write-Host "== flash misc-slot-a -> reboot to Android A =="
& $fb flash misc ($Misc -replace '\\','/')
if ($LASTEXITCODE -ne 0) { throw "flash misc failed" }
& $fb reboot
Write-Host "reverted to Android slot A"
