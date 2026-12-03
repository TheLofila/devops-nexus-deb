#!/usr/bin/env bash
set -euo pipefail

version=$1
sha256=$2
url=http://nexus:8081/repository/syspulse
source=/etc/apt/sources.list.d/syspulse.list
install -m 644 /opt/practice/syspulse-archive.gpg /usr/share/keyrings/syspulse-archive.gpg
printf 'deb [arch=amd64 signed-by=/usr/share/keyrings/syspulse-archive.gpg] %s stable main\n' "$url" > "$source"
umask 077
printf 'machine %s login %s password %s\n' "$url" "$NEXUS_USER" "$NEXUS_PASSWORD" > /etc/apt/auth.conf.d/syspulse.conf
unset NEXUS_USER NEXUS_PASSWORD
apt_options=(-o "Dir::Etc::sourcelist=$source" -o 'Dir::Etc::sourceparts=-')
! dpkg-query -W syspulse 2>/dev/null
apt-get "${apt_options[@]}" -o Acquire::Retries=3 -o APT::Update::Error-Mode=any update

shopt -s nullglob
signed=(/var/lib/apt/lists/nexus*InRelease)
if (( ${#signed[@]} == 1 )); then
  gpgv --keyring /usr/share/keyrings/syspulse-archive.gpg "${signed[0]}"
else
  release=(/var/lib/apt/lists/nexus*Release)
  signature=(/var/lib/apt/lists/nexus*Release.gpg)
  [[ ${#release[@]} == 1 && ${#signature[@]} == 1 ]]
  gpgv --keyring /usr/share/keyrings/syspulse-archive.gpg "${signature[0]}" "${release[0]}"
fi

policy=$(apt-cache "${apt_options[@]}" policy syspulse)
printf '%s\n' "$policy"
[[ "$policy" == *"Candidate: $version"* && "$policy" == *"$url stable/main amd64 Packages"* ]]
apt-get "${apt_options[@]}" install -y --no-install-recommends "syspulse=$version"
dpkg -s syspulse
[[ $(command -v syspulse) == /usr/bin/syspulse ]]
[[ $(dpkg-query -W -f '${Version} ${Architecture}' syspulse) == "$version amd64" ]]
installed=$(syspulse --version)
printf '%s\n' "$installed"
[[ "$installed" == "syspulse $version" ]]
pkg_hash=$(apt-cache "${apt_options[@]}" show "syspulse=$version" | awk '/^SHA256:/ {print $2}')
[[ "$pkg_hash" == "$sha256" ]]
echo "APT package SHA-256: $pkg_hash"

snapshot=$(syspulse)
for field in go cpus goroutines uptime loadavg meminfo; do
  grep -Eq "^${field}: +[^ ]" <<< "$snapshot"
  if grep -Eq "^${field}: +n/a$" <<< "$snapshot"; then
    exit 1
  fi
done
# Record the snapshot and a readable portion of /proc/meminfo.
sed -n '1,14p' <<< "$snapshot"
