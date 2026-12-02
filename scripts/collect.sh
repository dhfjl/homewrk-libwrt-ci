#!/usr/bin/env bash
set -Eeuo pipefail

# Collects every HomeWRK image plus the metadata needed to audit a build:
#   out/<images>  SHA256SUMS  manifest  buildinfo  build.config  BUILD-INFO.txt
# A missing image is reported here; the workflow's final gate decides pass/fail.

src=${1:?usage: collect.sh <openwrt-source-dir> <out-dir>}
out=${2:?usage: collect.sh <openwrt-source-dir> <out-dir>}
bin="$src/bin/targets/qualcommax/ipq807x"
mkdir -p "$out"

shopt -s nullglob
images=(
  "$bin"/*linksys_homewrk*sysupgrade.bin
  "$bin"/*linksys_homewrk*squashfs-factory.ubi
  "$bin"/*linksys_homewrk*initramfs-uImage.itb
)

if [ ${#images[@]} -eq 0 ]; then
  echo "No HomeWRK images under $bin" >&2
  ls -l "$bin" >&2 2>/dev/null || true
  exit 0
fi

cp -v "${images[@]}" "$out/"
cp -v "$bin"/*.manifest "$out/" 2>/dev/null || true
cp -v "$bin"/*.buildinfo "$out/" 2>/dev/null || true
cp -v "$src/.config" "$out/build.config" 2>/dev/null || true

(
  cd "$out"
  sha256sum -- "${images[@]##*/}" > SHA256SUMS
  cat SHA256SUMS
)

{
  echo "built_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "upstream_commit=$(git -C "$src" rev-parse HEAD 2>/dev/null || echo unknown)"
  echo "upstream_describe=$(git -C "$src" describe --always --tags 2>/dev/null || echo unknown)"
  echo "run_number=${GITHUB_RUN_NUMBER:-local}"
  echo "run_id=${GITHUB_RUN_ID:-local}"
  echo "images:"
  for f in "$out"/*.bin "$out"/*.ubi "$out"/*.itb; do
    [ -f "$f" ] || continue
    printf '  %s %s bytes\n' "$(basename "$f")" "$(wc -c < "$f")"
  done
  echo "feeds:"
  for repo in "$src"/feeds/*/; do
    [ -d "$repo" ] || continue
    name=$(basename "$repo")
    rev=$(git -C "$repo" rev-parse HEAD 2>/dev/null || echo unknown)
    echo "  $name=$rev"
  done
  echo
  echo "# Paste into configs/feeds.lock to pin this exact build:"
  for repo in "$src"/feeds/*/; do
    [ -d "$repo" ] || continue
    name=$(basename "$repo")
    url=$(git -C "$repo" remote get-url origin 2>/dev/null || echo unknown)
    rev=$(git -C "$repo" rev-parse HEAD 2>/dev/null || echo unknown)
    echo "src-git $name ${url}^${rev}"
  done
} > "$out/BUILD-INFO.txt"

cat "$out/BUILD-INFO.txt"
