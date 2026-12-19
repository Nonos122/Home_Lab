#!/usr/bin/env bash
# Run on the bastion, after copying the files in and re-checking their checksums.
# Uploads node_exporter tarballs to Artifactory as <product>/<version>/<file>
# and prints the SHA-256 Artifactory stored, next to the local one.
# Usage: ./upload-to-artifactory.sh 1.12.1 1.13.1
set -euo pipefail

ART_URL="${ART_URL:-http://10.50.0.40:8082/artifactory}"
REPO="upgrades-generic-local"
PRODUCT="node_exporter"
ART_USER="${ART_USER:-deployer}"

if [ "$#" -eq 0 ]; then
  echo "Usage: $0 <version> [version...]" >&2
  exit 1
fi

# Read the token without echoing it or saving it in shell history
if [ -z "${ART_TOKEN:-}" ]; then
  read -rsp "Artifactory token for $ART_USER: " ART_TOKEN
  echo
fi

for v in "$@"; do
  file="$PRODUCT-$v.linux-amd64.tar.gz"
  sha256sum -c --ignore-missing "sha256sums-$v.txt"
  stored=$(curl -sf -u "$ART_USER:$ART_TOKEN" -T "$file" \
    "$ART_URL/$REPO/$PRODUCT/$v/$file" \
    | python3 -c 'import sys,json; print(json.load(sys.stdin)["checksums"]["sha256"])')
  local_sum=$(sha256sum "$file" | cut -d' ' -f1)
  echo "$v local:    $local_sum"
  echo "$v stored:   $stored"
  if [ "$stored" != "$local_sum" ]; then
    echo "CHECKSUM MISMATCH for $v" >&2
    exit 1
  fi
done
echo "All uploads verified."
