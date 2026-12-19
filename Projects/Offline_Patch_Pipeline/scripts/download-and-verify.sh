#!/usr/bin/env bash
# Run on an internet-connected computer.
# Downloads node_exporter releases plus their published checksums, and verifies them.
# Usage: ./download-and-verify.sh 1.12.1 1.13.1
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "Usage: $0 <version> [version...]" >&2
  exit 1
fi

for v in "$@"; do
  base="https://github.com/prometheus/node_exporter/releases/download/v$v"
  curl -fLO "$base/node_exporter-$v.linux-amd64.tar.gz"
  curl -fL -o "sha256sums-$v.txt" "$base/sha256sums.txt"
  sha256sum -c --ignore-missing "sha256sums-$v.txt"
done
