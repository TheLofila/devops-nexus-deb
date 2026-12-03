#!/usr/bin/env bash
set -euo pipefail

version=$(sed -nE 's/^const Version = "([0-9]+\.[0-9]+\.[0-9]+)"$/\1/p' main.go)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ $(dist/syspulse --version) == "syspulse $version" ]]
root="build/syspulse_${version}"
deb="syspulse_${version}_amd64.deb"

# Use native Linux storage for archive permissions and timestamps.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
install -d "$root/DEBIAN" "$root/usr/bin"
install -m 755 /src/dist/syspulse "$root/usr/bin/syspulse"
cat > "$root/DEBIAN/control" <<EOF
Package: syspulse
Version: $version
Section: utils
Priority: optional
Architecture: amd64
Maintainer: Romanov DevOps Lab <devops@example.invalid>
Description: Lightweight CLI tool for a system health snapshot
 Reads /proc and reports uptime, load average and memory information.
Depends: libc6 (>= 2.17)
EOF
chmod 644 "$root/DEBIAN/control"
export SOURCE_DATE_EPOCH=$(date -u -d '2026-01-01' +%s)
dpkg-deb --build --root-owner-group -Zxz -z6 --threads-max=1 "$root" "/src/dist/$deb"
cd /src/dist
dpkg-deb -I "$deb"
listing=$(dpkg-deb -c "$deb")
printf '%s\n' "$listing"
grep -Eq '^-rwxr-xr-x .* \./usr/bin/syspulse$' <<< "$listing"
[[ $(dpkg-deb -f "$deb" Package) == syspulse ]]
[[ $(dpkg-deb -f "$deb" Version) == "$version" ]]
[[ $(dpkg-deb -f "$deb" Architecture) == amd64 ]]
cp "$work/$root/DEBIAN/control" control
sha256sum "$deb" | tee SHA256SUMS
printf '%s\n' "$version" > version.txt
