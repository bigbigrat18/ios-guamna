# Installs a .deb on the phone over the USB network (sweetusb=4 + guamna-share.ps1 running): finds the
# phone's address, copies the package with scp and installs it with dpkg as root (and uicache so new
# apps appear). Asks for the mobile password (alpine) on the way.
#   powershell -ExecutionPolicy Bypass -File guamna-install.ps1 C:\path\to\package.deb
# Before installing it repairs dpkg's database if needed: roots built before 2026-12-29 have Sileo's
# entry glued to the one before it (no blank line between), which dpkg rejects ("duplicate value for
# 'Package' field") and which also broke every install from Sileo. A backup is kept as status.guamna-bak.
param([Parameter(Mandatory = $true)][string]$Deb)
if (-not (Test-Path $Deb)) { Write-Host "No such file: $Deb"; return }
$ip = $null
foreach ($l in (arp -a)) { if ($l -match '^\s*(192\.168\.137\.\d+)\s+02-00-5e-77-ee-02') { $ip = $Matches[1] } }
if (-not $ip) {
    2..10 | ForEach-Object { ping -n 1 -w 200 "192.168.137.$_" > $null }
    foreach ($l in (arp -a)) { if ($l -match '^\s*(192\.168\.137\.\d+)\s+02-00-5e-77-ee-02') { $ip = $Matches[1] } }
}
if (-not $ip) { Write-Host "Phone not found on 192.168.137.x. Is guamna-share.ps1 on and the phone booted with sweetusb=4?"; return }
$name = Split-Path $Deb -Leaf
$fix = @'
#!/var/jb/bin/sh
export PATH=/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:/var/jb/sbin:/usr/bin:/bin:/usr/sbin:/sbin
S=/var/jb/Library/dpkg/status
# a "Package:" line right after a non-blank line starts a new entry: put the blank line back
# (plain sh: the bootstrap has no awk)
fixed=0
prev=
: > "$S.new"
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in Package:*) if [ -n "$prev" ]; then printf '\n' >> "$S.new"; fixed=1; fi ;; esac
    printf '%s\n' "$line" >> "$S.new"
    prev=$line
done < "$S"
if [ "$fixed" = 1 ]; then
    cp "$S" "$S.guamna-bak" && mv "$S.new" "$S"
    echo "dpkg database repaired (backup: $S.guamna-bak)"
else
    rm -f "$S.new"
fi
dpkg -i "/var/mobile/Documents/$1" && echo "installed $1" || echo "dpkg failed (see above): nothing was removed"
uicache -a >/dev/null 2>&1
rm -f "/var/mobile/Documents/$1" /var/mobile/Documents/guamna-install.sh
'@
$tmp = Join-Path $env:TEMP 'guamna-install.sh'
[IO.File]::WriteAllText($tmp, ($fix -replace "`r`n", "`n"))
Write-Host "Phone at $ip. Copying $name (password: alpine)..."
scp -o StrictHostKeyChecking=accept-new "$Deb" "$tmp" "mobile@${ip}:/var/mobile/Documents/"
if ($LASTEXITCODE -ne 0) { Write-Host "Copy failed."; return }
Write-Host "Installing (password: alpine, twice: ssh, then sudo)..."
ssh -t -o StrictHostKeyChecking=accept-new "mobile@$ip" "/var/jb/usr/bin/sudo /var/jb/bin/sh /var/mobile/Documents/guamna-install.sh '$name'"
