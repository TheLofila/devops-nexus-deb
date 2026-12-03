#!/usr/bin/env bash
set -euo pipefail

mkdir -p dist
go version
GOOS=linux GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -buildvcs=false -o dist/syspulse .
header=$(readelf -hW dist/syspulse)
printf '%s\n' "$header"
grep -Eq 'Class:.*ELF64' <<< "$header"
grep -Eq 'Machine:.*X86-64' <<< "$header"
segments=$(readelf -lW dist/syspulse)
dynamic=$(readelf -dW dist/syspulse)
if grep -Eq 'INTERP|DYNAMIC' <<< "$segments" || grep -q '(NEEDED)' <<< "$dynamic"; then
  echo 'Unexpected dynamic linking' >&2
  exit 1
fi
printf '%s\n' "$dynamic"
dist/syspulse --version
