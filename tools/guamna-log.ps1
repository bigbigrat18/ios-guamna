# Saves the phone's kernel log (boot-arg sweetusb=3, a USB serial port 1209:0002) to a file on the
# Desktop and shows it. Leave it running: it waits for the phone and reconnects after every reboot.
#   powershell -ExecutionPolicy Bypass -File guamna-log.ps1
$log = Join-Path ([Environment]::GetFolderPath('Desktop')) ("guamna-log-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".txt")
Write-Host "Saving to $log"
while ($true) {
    $port = $null
    Write-Host "Waiting for the phone's serial port (VID 1209 PID 0002 or 0003)..."
    while (-not $port) {
        foreach ($d in Get-CimInstance Win32_PnPEntity) {
            if ($d.PNPDeviceID -like '*VID_1209&PID_000[23]*' -and $d.Name -match '\((COM\d+)\)') { $port = $Matches[1] }
        }
        if (-not $port) { Start-Sleep -Seconds 1 }
    }
    Write-Host "Phone on $port"
    $s = New-Object System.IO.Ports.SerialPort $port, 115200
    $s.DtrEnable = $true
    $s.ReadTimeout = 500
    try { $s.Open() } catch { Write-Host "Cannot open ${port}: $_"; Start-Sleep -Seconds 2; continue }
    try {
        while ($true) {
            try { $t = $s.ReadExisting() } catch { break }
            if ($t) { [Console]::Write($t); [IO.File]::AppendAllText($log, $t) } else { Start-Sleep -Milliseconds 50 }
        }
    } finally { try { $s.Close() } catch {} }
    Write-Host "`nPhone gone (rebooted?)"
}
