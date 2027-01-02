#!/usr/bin/env nix-shell
#!nix-shell -i bash -p curl common-updater-scripts

set -euo pipefail

version=$(curl -fsSL https://ntn.dev/latest.txt | sed 's/^v//')

cd "$(dirname "${BASH_SOURCE[0]}")/../../../.."

for system in \
  x86_64-linux \
  aarch64-linux \
  aarch64-darwin \
  x86_64-darwin
do
  update-source-version ntn "$version" \
    --source-key="sources.$system" \
    --ignore-same-version \
    --ignore-same-hash
done
