#!/usr/bin/env bash
set -Eeuo pipefail

dest=${1:?usage: bundle-mihomo.sh openwrt/files}
core_dir="$dest/etc/openclash/core"
mkdir -p "$core_dir"

if ! command -v gh >/dev/null 2>&1; then
  echo 'WARN: gh is unavailable; OpenClash will download its core after first boot.' >&2
  exit 0
fi

url=$(gh api repos/MetaCubeX/mihomo/releases/latest \
  --jq '.assets[] | select(.name | test("mihomo-linux-arm64-compatible.*\\.gz$")) | .browser_download_url' \
  | head -n 1 || true)

if [ -z "$url" ]; then
  echo 'WARN: no arm64-compatible mihomo release asset found; core will be downloaded after first boot.' >&2
  exit 0
fi

tmp=$(mktemp --suffix=.gz)
tmp_core=$(mktemp)
trap 'rm -f "$tmp" "$tmp_core"' EXIT
curl --fail --location --retry 3 --retry-delay 2 --silent --show-error \
  "$url" -o "$tmp"
gunzip -c "$tmp" > "$tmp_core"
chmod 0755 "$tmp_core"
mv -f "$tmp_core" "$core_dir/clash_meta"
printf '%s\n' "$url" > "$core_dir/.bundled-source"
printf 'Bundled OpenClash core: %s\n' "$url"
