# Shares this PC's internet connection with the phone over USB (boot-arg sweetusb=4: the phone shows up
# as a USB network adapter, "UsbNcm Host Device", next to its serial port). Uses Windows' Internet
# Connection Sharing: the phone's adapter becomes 192.168.137.1 and hands the phone an address by DHCP.
# Run in an ADMIN PowerShell once the phone has booted:
#   powershell -ExecutionPolicy Bypass -File guamna-share.ps1
# Undo: guamna-share.ps1 -Off
param([switch]$Off)
$hn = New-Object -ComObject HNetCfg.HNetShare
# (NetConnectionProps and INetSharingConfigurationForINetConnection are COM parameterized properties: .Invoke())
$conns = @(foreach ($c in $hn.EnumEveryConnection) { [pscustomobject]@{ C = $c; P = $hn.NetConnectionProps.Invoke($c) } })
if ($Off) {
    foreach ($x in $conns) { $cfg = $hn.INetSharingConfigurationForINetConnection.Invoke($x.C); if ($cfg.SharingEnabled) { $cfg.DisableSharing(); Write-Host "Sharing off: $($x.P.Name)" } }
    return
}
$phone = Get-NetAdapter -IncludeHidden | Where-Object { $_.PnPDeviceID -like '*VID_1209*' -or $_.InterfaceDescription -like '*NCM*' } | Select-Object -First 1
if (-not $phone) {
    Write-Host "No phone network adapter found. What Windows sees from the phone:"
    Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -like '*VID_1209*' } | Format-Table -AutoSize Status, Class, FriendlyName, InstanceId
    return
}
$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceIndex -ne $phone.ifIndex } | Sort-Object RouteMetric | Select-Object -First 1
if (-not $route) { Write-Host "This PC has no internet connection to share."; return }
$inet = Get-NetAdapter -InterfaceIndex $route.InterfaceIndex
Write-Host "Sharing '$($inet.Name)' with the phone's adapter '$($phone.Name)'"
foreach ($x in $conns) { $cfg = $hn.INetSharingConfigurationForINetConnection.Invoke($x.C); if ($cfg.SharingEnabled) { $cfg.DisableSharing() } }
foreach ($x in $conns) {
    $cfg = $hn.INetSharingConfigurationForINetConnection.Invoke($x.C)
    if ($x.P.Name -eq $inet.Name) { $cfg.EnableSharing(0) }
    elseif ($x.P.Name -eq $phone.Name) { $cfg.EnableSharing(1) }
}
Write-Host "Done. The phone should get a 192.168.137.x address within a minute."
