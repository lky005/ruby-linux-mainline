# PowerShell: check USB enumeration state (fastboot vs NCM vs missing).
param([string]$Serial = "YOUR_DEVICE_SERIAL")
$fb = "C:\platform-tools\fastboot.exe"

Write-Host "== fastboot =="
& $fb devices 2>&1

Write-Host "== NCM network adapters =="
Get-NetAdapter | Where-Object { $_.InterfaceDescription -match "NCM|RNDIS|Remote NDIS" } |
    Select-Object Name, InterfaceDescription, Status | Format-Table -AutoSize

Write-Host "== USB devices (VID_1D6B / ruby) =="
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match "VID_1D6B|RUBY" } |
    Select-Object FriendlyName, Status, InstanceId | Format-Table -AutoSize

Write-Host "== ping 192.168.7.2 =="
Test-Connection -ComputerName 192.168.7.2 -Count 3 -Quiet
