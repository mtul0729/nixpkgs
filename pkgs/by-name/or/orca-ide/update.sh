#!/usr/bin/env nix-shell
#!nix-shell -i bash -I nixpkgs=. --keep GITHUB_TOKEN -p bash curl jq nix

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hashes_file="$script_dir/hashes.json"

version=$(
  curl -fsSL ${GITHUB_TOKEN:+--user ":$GITHUB_TOKEN"} \
    https://api.github.com/repos/stablyai/orca/releases/latest |
    jq -er '.tag_name | sub("^v"; "")'
)
current=$(jq -er '.version' "$hashes_file")
if [[ "$version" == "$current" ]]; then
  exit 0
fi

sri() {
  nix store prefetch-file --json --hash-type sha256 \
    "https://github.com/stablyai/orca/releases/download/v${version}/orca-ide_${version}$1" |
    jq -er .hash
}

x86_64=$(sri _amd64.deb)
aarch64=$(sri _arm64.deb)

cat > "$hashes_file" <<EOF
{
  "version": "$version",
  "hashes": {
    "x86_64-linux": "$x86_64",
    "aarch64-linux": "$aarch64"
  }
}
EOF

nix-update orca-ide --file . --version "$version"
