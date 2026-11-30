#!/usr/bin/env nix-shell
#!nix-shell -i bash -p curl jq nix nix-update
#
# 默认的 nix-update 只改 noop 自己的 version 和 src hash，但 nsh 这条构建工具链
# 是上游按版本钉死的：release.yml 里的 NSH_REF。两者不锁步发布，pin 落后就会像
# 0.2.0 那样，`nsh package` 读到新的 nsh.json 字段直接报错。这里把两步串起来。

set -euo pipefail

pkg=${1:-noop}
if [[ $pkg != noop ]]; then
  echo "update.sh: $pkg 不是这个目录的包" >&2
  exit 1
fi

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$dir/../../../.." && pwd)
toolchain=$dir/nsh-toolchain.nix
feed=https://raw.githubusercontent.com/huacnlee/noop
api_url=https://api.github.com/repos/longbridge/nsh
cd "$root"

# 匿名 60 次/小时不够 hourly CI 用，带上 token（CI 里是 GH_TOKEN）。
auth=()
token=${GH_TOKEN:-${GITHUB_TOKEN:-}}
if [[ -n $token ]]; then
  auth=(-H "Authorization: Bearer $token")
fi
api() {
  curl -fsSL "${auth[@]}" "$@"
}

nix-update --file "$root" noop

version=$(nix-instantiate --eval --raw -A noop.version)
if ! release_yml=$(curl -fsSL "$feed/v$version/.github/workflows/release.yml"); then
  echo "update.sh: 取不到 v$version 的 release.yml" >&2
  exit 1
fi
ref=$(sed -n 's/^ *NSH_REF: *\([0-9a-f]\{40\}\)$/\1/p' <<< "$release_yml" | head -1)
if [[ -z $ref ]]; then
  echo "update.sh: v$version 的 release.yml 里没有 NSH_REF" >&2
  exit 1
fi

pinned=$(sed -n 's/^ *rev = "\([0-9a-f]\{40\}\)";$/\1/p' "$toolchain" | head -1)
if [[ $ref == "$pinned" ]]; then
  echo "nsh: already at $pinned (v$version)"
  exit 0
fi

# version 要点在 ref 之前最近的那个 tag，符合 pkgs/README.md 的 -unstable-<date>。
base=0
while read -r tag; do
  status=$(api "$api_url/compare/$tag...$ref" | jq -r .status)
  if [[ $status == ahead || $status == identical ]]; then
    base=${tag#v}
    break
  fi
done < <(api "$api_url/tags?per_page=100" | jq -r '.[].name')
date=$(api "$api_url/commits/$ref" | jq -r '.commit.committer.date' | cut -dT -f1)

src_hash=$(nix-prefetch-url --unpack --type sha256 \
  "https://github.com/longbridge/nsh/archive/$ref.tar.gz")
src_hash=$(nix hash convert --to sri --hash-algo sha256 "$src_hash")

sed -i \
  -e "s|^  version = .*;|  version = \"$base-unstable-$date\";|" \
  -e "s|^    rev = \"[0-9a-f]*\";|    rev = \"$ref\";|" \
  -e "s|^    hash = .*;|    hash = \"$src_hash\";|" \
  -e "s|^  cargoHash = .*;|  cargoHash = \"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=\";|" \
  "$toolchain"

# cargoHash 没有 prefetch 工具，用假 hash 跑一次只抓不编的 vendor。
cargo_hash=$(
  {
    nix-build --no-out-link -E \
      "let pkgs = import $root {}; in (pkgs.callPackage $toolchain {}).cargoDeps" 2>&1 || true
  } | sed -n 's/^ *got: *\(sha256-[A-Za-z0-9+/=]*\)$/\1/p' | tail -1
)
if [[ -z $cargo_hash ]]; then
  echo "update.sh: 没能从 cargoDeps 里读出 cargoHash" >&2
  exit 1
fi
sed -i "s|^  cargoHash = .*;|  cargoHash = \"$cargo_hash\";|" "$toolchain"

echo "nsh: $pinned -> $ref ($base-unstable-$date)"
