#!/usr/bin/env bash
set -Eeuo pipefail

config=${1:?usage: assert-config.sh openwrt/.config}
[ -r "$config" ] || { echo "missing config: $config" >&2; exit 2; }

required=(
  CONFIG_TARGET_qualcommax=y
  CONFIG_TARGET_qualcommax_ipq807x=y
  CONFIG_TARGET_qualcommax_ipq807x_DEVICE_linksys_homewrk=y
  CONFIG_PACKAGE_kmod-qca-nss-drv=y
  CONFIG_PACKAGE_kmod-qca-nss-ecm=y
  CONFIG_PACKAGE_kmod-qca-nss-drv-pppoe=y
  CONFIG_PACKAGE_kmod-pppoe=y
  CONFIG_PACKAGE_ppp-mod-pppoe=y
  CONFIG_NSS_MEM_PROFILE_HIGH=y
  CONFIG_NSS_DRV_PPPOE_ENABLE=y
  CONFIG_PACKAGE_luci-app-openclash=y
  CONFIG_PACKAGE_kmod-tun=y
  CONFIG_PACKAGE_kmod-nft-tproxy=y
  CONFIG_PACKAGE_kmod-inet-diag=y
  CONFIG_PACKAGE_luci-app-udpxy=y
  CONFIG_PACKAGE_udpxy=y
  CONFIG_PACKAGE_luci-app-ttyd=y
  CONFIG_PACKAGE_iptables-nft=y
)

failed=0
for expected in "${required[@]}"; do
  if grep -Fxq "$expected" "$config"; then
    printf 'PASS  %s\n' "$expected"
  else
    printf 'FAIL  %s\n' "$expected" >&2
    failed=1
  fi
done

# YJIT is written in Rust: it makes ruby's host build depend on rust/host, which
# compiles Rust 1.96 from source and dies fetching ci-llvm (404). Keep it off.
if grep -Fxq 'CONFIG_RUBY_ENABLE_YJIT=y' "$config"; then
  printf 'FAIL  CONFIG_RUBY_ENABLE_YJIT must stay off (pulls rust/host)\n' >&2
  failed=1
else
  printf 'PASS  CONFIG_RUBY_ENABLE_YJIT is off\n'
fi

echo '--- target/NSS/OpenClash/udpxy excerpt ---'
grep -E '^(CONFIG_TARGET_|CONFIG_NSS_|CONFIG_PACKAGE_(kmod-qca-nss|kmod-pppoe|ppp-mod-pppoe|luci-app-openclash|luci-app-udpxy|udpxy|kmod-(tun|nft-tproxy|inet-diag)))' "$config" | sort || true

if [ "$failed" -ne 0 ]; then
  echo 'Configuration assertion failed. Check package names or feed revisions before compiling.' >&2
  exit 1
fi
