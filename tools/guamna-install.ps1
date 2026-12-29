# Installs a .deb on the phone over the USB network (sweetusb=4 + guamna-share.ps1 running): finds the
# phone's address, copies the package with scp and installs it with dpkg (then apt-get -f for missing
# dependencies, and uicache so new apps appear). Asks for the mobile password (alpine) on the way.
#   powershell -ExecutionPolicy Bypass -File guamna-install.ps1 C:\path\to\package.deb
param([Parameter(Mandatory = $true)][string]$Deb)
if (-not (Test-Path $Deb)) { Write-Host "No such file: $Deb"; return }
$ip = $null
foreach ($l in (arp -a)) { if ($l -match '^\s*(192\.168\.137\.\d+)\s+02-00-5e-77-ee-02') { $ip = $Matches[1] } }
if (-not $ip) {
    # (the PC learns the phone's address once they have talked: ping the DHCP range's usual first ones)
    2..10 | ForEach-Object { ping -n 1 -w 200 "192.168.137.$_" > $null }
    foreach ($l in (arp -a)) { if ($l -match '^\s*(192\.168\.137\.\d+)\s+02-00-5e-77-ee-02') { $ip = $Matches[1] } }
}
if (-not $ip) { Write-Host "Phone not found on 192.168.137.x. Is guamna-share.ps1 on and the phone booted with sweetusb=4?"; return }
$name = Split-Path $Deb -Leaf
Write-Host "Phone at $ip. Copying $name (password: alpine)..."
scp -o StrictHostKeyChecking=accept-new "$Deb" "mobile@${ip}:/var/mobile/Documents/$name"
if ($LASTEXITCODE -ne 0) { Write-Host "Copy failed."; return }
Write-Host "Installing (password: alpine, maybe twice)..."
$jb = 'export PATH=/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:/var/jb/sbin:/usr/bin:/bin:/usr/sbin:/sbin'
ssh -t -o StrictHostKeyChecking=accept-new "mobile@$ip" "$jb; sudo dpkg -i '/var/mobile/Documents/$name' || sudo apt-get -f install -y; uicache -a >/dev/null 2>&1 || sudo uicache -a; rm -f '/var/mobile/Documents/$name'; echo done"
