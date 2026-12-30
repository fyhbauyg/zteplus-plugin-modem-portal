#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(awk -F'"' '/"version"/ {print $4; exit}' manifest.json)"
OUT="${1:-modem-portal-${VERSION}.rpkg}"
tar -czf "$OUT" manifest.json bin scripts web defaults
echo "built $OUT"
