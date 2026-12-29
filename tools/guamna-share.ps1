# Shares this PC's internet connection with the phone over USB (boot-arg sweetusb=4: the phone shows up
# as a USB network adapter, "UsbNcm Host Device", next to its serial port). Uses Windows' Internet
# Connection Sharing: the phone's adapter becomes 192.168.137.1 and hands the phone an address by DHCP.
# Run in an ADMIN PowerShell once the phone has booted:
#   powershell -ExecutionPolicy Bypass -File guamna-share.ps1
# Undo: guamna-share.ps1 -Off
param([switch]$Off)
$hn = New-Object -ComObject HNetCfg.HNetShare
$conns = @($hn.EnumEveryConnection | ForEach-Object { [pscustomobject]@{ C = $_; P = $hn.NetConnectionProps($_) } })
if ($Off) {
    foreach ($x in $conns) { $cfg = $hn.INetSharingConfigurationForINetConnection($x.C); if ($cfg.SharingEnabled) { $cfg.DisableSharing(); Write-Host "Sharing off: $($x.P.Name)" } }
    return
}
$phone = Get-NetAdapter | Where-Object { $_.InterfaceDescription -like '*NCM*' } | Select-Object -First 1
if (-not $phone) { Write-Host "No phone network adapter (UsbNcm) found. Is the phone booted with sweetusb=4 and plugged in?"; return }
$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceIndex -ne $phone.ifIndex } | Sort-Object RouteMetric | Select-Object -First 1
if (-not $route) { Write-Host "This PC has no internet connection to share."; return }
$inet = Get-NetAdapter -InterfaceIndex $route.InterfaceIndex
Write-Host "Sharing '$($inet.Name)' with the phone's adapter '$($phone.Name)'"
foreach ($x in $conns) { $cfg = $hn.INetSharingConfigurationForINetConnection($x.C); if ($cfg.SharingEnabled) { $cfg.DisableSharing() } }
foreach ($x in $conns) {
    $cfg = $hn.INetSharingConfigurationForINetConnection($x.C)
    if ($x.P.Name -eq $inet.Name) { $cfg.EnableSharing(0) }
    elseif ($x.P.Name -eq $phone.Name) { $cfg.EnableSharing(1) }
}
Write-Host "Done. The phone should get a 192.168.137.x address within a minute."
