# Types on the phone from this PC's keyboard over the USB serial port (boot-arg sweetusb=3; the kernel
# presents it to iOS as a hardware keyboard, patch 0114). The phone's log is still saved to a file on the
# Desktop but not shown. Run it instead of guamna-log.ps1 (only one program can open the port):
#   powershell -ExecutionPolicy Bypass -File guamna-type.ps1
# Every key you press in this window goes to the phone. Ctrl+C quits.
$log = Join-Path ([Environment]::GetFolderPath('Desktop')) ("guamna-log-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".txt")
Write-Host "Log saved to $log"
$special = @{
    'Backspace' = 8; 'Tab' = 9; 'Enter' = 13; 'Escape' = 27
    'RightArrow' = 0x1c; 'LeftArrow' = 0x1d; 'DownArrow' = 0x1e; 'UpArrow' = 0x1f
}
while ($true) {
    $port = $null
    Write-Host "Waiting for the phone's serial port (VID 1209 PID 0002 or 0003)..."
    while (-not $port) {
        foreach ($d in Get-CimInstance Win32_PnPEntity) {
            if ($d.PNPDeviceID -like '*VID_1209&PID_000[23]*' -and $d.Name -match '\((COM\d+)\)') { $port = $Matches[1] }
        }
        if (-not $port) { Start-Sleep -Seconds 1 }
    }
    $s = New-Object System.IO.Ports.SerialPort $port, 115200
    $s.DtrEnable = $true
    $s.ReadTimeout = 500
    $s.WriteTimeout = 1000
    try { $s.Open() } catch { Write-Host "Cannot open ${port}: $_"; Start-Sleep -Seconds 2; continue }
    Write-Host "Phone on $port. Type here and it shows up on the phone."
    try {
        while ($true) {
            try { $t = $s.ReadExisting() } catch { break }
            if ($t) { [IO.File]::AppendAllText($log, $t) }
            $sent = $false
            while ([Console]::KeyAvailable) {
                $k = [Console]::ReadKey($true)
                $b = $null
                if ($special.ContainsKey([string]$k.Key)) { $b = $special[[string]$k.Key] }
                elseif ([int]$k.KeyChar -ge 32 -and [int]$k.KeyChar -lt 127) { $b = [int]$k.KeyChar }
                if ($null -ne $b) {
                    try { $s.Write([byte[]]@($b), 0, 1) } catch { break }
                    if ($b -ge 32) { [Console]::Write($k.KeyChar) } elseif ($b -eq 13) { [Console]::WriteLine() } elseif ($b -eq 8) { [Console]::Write("`b `b") }
                    $sent = $true
                }
            }
            if (-not $t -and -not $sent) { Start-Sleep -Milliseconds 20 }
        }
    } finally { try { $s.Close() } catch {} }
    Write-Host "`nPhone gone (rebooted?)"
}
