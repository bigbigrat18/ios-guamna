#!/bin/bash
# Rootless jailbreak userland for the iOS root image (run as root with the image mounted, from iosroot.yml):
#   guamna-jailbreak.sh ROOT WORKDIR
#
#   - Procursus bootstrap (rootless, iphoneos-arm64, CoreFoundation 1900 = iOS 16, with OpenSSH) into /var/jb.
#     Its prep_bootstrap.sh is left in place: gpu/tests/guamna-run.c runs it on the phone at the first boot
#     (the firmware package, postinsts, user database, shells) and sets the password "alpine".
#   - Sileo (rootless) unpacked into /var/jb and entered in dpkg's database, as dpkg -i would.
#     Its app bundle is moved to /Applications/Sileo.app (a symlink stays at /var/jb/Applications/Sileo.app,
#     so dpkg's upgrades land in it): the root image has no LaunchServices database yet, so lsd registers
#     everything in /Applications at the first boot and no uicache is needed.
#
# Both downloads are checked against pinned SHA-256s. They are third-party packages fetched in CI and are
# never committed. The kernel's code signing (patches 0035/0036) takes their ad-hoc signatures and
# entitlements as they are.
set -euo pipefail

ROOT=$1
W=$2

BOOTSTRAP_URL=https://apt.procurs.us/bootstraps/1900/bootstrap-ssh-iphoneos-arm64.tar.zst
BOOTSTRAP_SHA=2c639b83423e4365a3a849e2bc7c56671cdcc8da534d424b6b1779a27c0c7c08
SILEO_URL=https://repo.getsileo.app/pool/org.coolstar.sileo_2.5.1_iphoneos-arm64.deb
SILEO_SHA=8e3c90e5a7d32f4ca207a0ac30d3cfa8a13dca86a2b4e11cb3f9e5c68d7bc97a

VAR="$ROOT/private/var"
JB="$VAR/jb"
[ -d "$VAR" ] || { echo "no $VAR: not an iOS root?"; exit 1; }
[ ! -e "$JB" ] || { echo "$JB exists already"; exit 1; }

mkdir -p "$W"
curl -fsSL --retry 3 -o "$W/bootstrap.tar.zst" "$BOOTSTRAP_URL"
curl -fsSL --retry 3 -o "$W/sileo.deb" "$SILEO_URL"
echo "$BOOTSTRAP_SHA  $W/bootstrap.tar.zst" | sha256sum -c -
echo "$SILEO_SHA  $W/sileo.deb" | sha256sum -c -

# The bootstrap's paths are ./var/jb/...: into ROOT/private/var as jb/... (iOS's /var is private/var).
zstd -dc "$W/bootstrap.tar.zst" | tar -x -p --numeric-owner --strip-components=2 -C "$VAR"
[ -x "$JB/bin/sh" ] && [ -f "$JB/prep_bootstrap.sh" ] && [ -f "$JB/Library/dpkg/status" ]
echo "bootstrap: $(find "$JB" | wc -l) entries, $(du -sh "$JB" | cut -f1)"

# Sileo, as dpkg -i would leave it.
D="$W/sileo"
rm -rf "$D" && mkdir -p "$D/control"
(cd "$D" && ar x "$W/sileo.deb")
tar -xf "$D"/control.tar.* -C "$D/control"
tar -x -p --numeric-owner --strip-components=2 -C "$VAR" -f "$D"/data.tar.*
PKG=$(sed -n 's/^Package: //p' "$D/control/control")
INFO="$JB/Library/dpkg/info"
# the .list: every path of the package, from "/." on, without "./" or a trailing "/"
tar -tf "$D"/data.tar.* | sed -e 's|^\./$|/.|' -e 's|^\./|/|' -e 's|/$||' > "$INFO/$PKG.list"
for f in postinst prerm postrm preinst triggers conffiles; do
	if [ -f "$D/control/$f" ]; then
		install -m 0755 -o 0 -g 0 "$D/control/$f" "$INFO/$PKG.$f"
	fi
done
# (a blank line between entries, always: an extra one is harmless, a missing one glued Sileo's entry to the
# one before, "duplicate value for 'Package' field", and broke dpkg and every install from Sileo)
STATUS="$JB/Library/dpkg/status"
printf '\n' >> "$STATUS"
awk -v status="Status: install ok installed" '{ print } /^Package:/ { print status }' "$D/control/control" | sed '/^$/d' >> "$STATUS"

# The app where LaunchServices looks at the first boot.
mv "$JB/Applications/Sileo.app" "$ROOT/Applications/Sileo.app"
ln -s /Applications/Sileo.app "$JB/Applications/Sileo.app"

echo "Sileo $(sed -n 's/^Version: //p' "$D/control/control") ($PKG): /Applications/Sileo.app"
ls -l "$ROOT/Applications/Sileo.app/Sileo" "$JB/usr/bin/sudo" "$JB/Applications/Sileo.app"
grep -c "^Package:" "$JB/Library/dpkg/status" | sed 's/^/dpkg status: packages /'
