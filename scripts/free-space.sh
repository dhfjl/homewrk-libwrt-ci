#!/usr/bin/env bash
set -Eeuo pipefail

# A stock public runner has only about 25–29 GiB free on /. These paths are
# disposable on a hosted runner; do not copy this block to a personal machine.
if swapon --show=NAME --noheadings | grep -q .; then
  sudo swapoff -a || true
fi
sudo rm -f /mnt/swapfile /mnt/swap.img 2>/dev/null || true
sudo rm -rf \
  /usr/share/dotnet \
  /usr/local/lib/android \
  /opt/ghc \
  /opt/hostedtoolcache/CodeQL \
  /usr/local/share/vcpkg \
  /usr/local/share/boost \
  /usr/local/.ghcup \
  /usr/share/swift \
  /usr/share/miniconda \
  /usr/local/lib/node_modules 2>/dev/null || true
sudo docker image prune --all --force >/dev/null 2>&1 || true
sudo apt-get clean

df -h /
free_kb=$(df -Pk / | awk 'NR==2 { print $4 }')
free_gib=$((free_kb / 1024 / 1024))
if [ "$free_kb" -lt 18000000 ]; then
  echo "ERROR: only ${free_gib} GiB free on /, a qualcommax build cannot finish" >&2
  exit 1
fi
if [ "$free_kb" -lt 30000000 ]; then
  echo "WARN: only ${free_gib} GiB free on /; expect to be tight, watch for ENOSPC" >&2
else
  echo "OK: ${free_gib} GiB free on /"
fi
