#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(awk -F'"' '/"version"/ {print $4; exit}' manifest.json)"
OUT="${1:-modem-portal-${VERSION}.rpkg}"

# Build the arm64 helper used by the "读取光猫超管密码" action.
(
  cd helper
  GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o ../bin/modem-superpass .
)
chmod 755 bin/modem-superpass

tar --mode=755 -czf "$OUT" manifest.json bin scripts web defaults
echo "built $OUT"
