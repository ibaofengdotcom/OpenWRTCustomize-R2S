#!/usr/bin/env bash
set -euo pipefail
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
src=$(realpath -- "${OPENWRT_DIR:-$HOME/openwrt}")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
fixture="$tmp/test home/openwrt"
base=package/base-files/files/bin/config_generate
vpn=applications/luci-app-openvpn-server/root/etc/uci-defaults/openvpn
upnp=applications/luci-app-upnp/Makefile
pkg=package/local/luci-app-nft-qos
fan_pkg=package/local/r2s-fan

setup() {
  mkdir -p "$fixture/include" "$fixture/scripts" "$(dirname "$fixture/$base")" \
    "$(dirname "$fixture/feeds/luci/$vpn")" "$(dirname "$fixture/feeds/luci/$upnp")"
  touch "$fixture/include/toplevel.mk" "$fixture/scripts/diffconfig.sh" "$fixture/feeds/luci/luci.mk"
  git -C "$src" show "HEAD:$base" > "$fixture/$base"
  chmod 755 "$fixture/$base"
  git -C "$src/feeds/luci" show "HEAD:$vpn" > "$fixture/feeds/luci/$vpn"
  git -C "$src/feeds/luci" show "HEAD:$upnp" > "$fixture/feeds/luci/$upnp"
  printf '%s\n' 'CONFIG_SENTINEL=y' > "$fixture/.config"
}
run() { (cd / && OPENWRT_DIR="$fixture" "$repo/customize.sh" "$@"); }
assert_pristine() {
  git -C "$src" show "HEAD:$base" | cmp - "$fixture/$base"
  test ! -e "$fixture/$pkg"
  test ! -e "$fixture/$fan_pkg"
}
setup
(cd / && env -u OPENWRT_DIR HOME="$tmp/test home" "$repo/customize.sh") | grep -F '预检通过'
assert_pristine
git -C "$src/feeds/luci" show "HEAD:$vpn" | cmp - "$fixture/feeds/luci/$vpn"
git -C "$src/feeds/luci" show "HEAD:$upnp" | cmp - "$fixture/feeds/luci/$upnp"
echo 'PASS default path, dry run, and arbitrary cwd'

run --apply | grep -F '应用完成'
grep -Fq '10.9.52.1' "$fixture/$base"
test -x "$fixture/$base"
grep -Fxq "$(
  printf "\t\tset openvpn.myvpn.duplicate_cn='1'"
)" "$fixture/feeds/luci/$vpn"
grep -Fq "push='route 10.9.52.0 255.255.255.0'" "$fixture/feeds/luci/$vpn"
grep -Fq "push='dhcp-option DNS 10.9.52.1'" "$fixture/feeds/luci/$vpn"
if [[ -n ${UCI_BIN:-} ]]; then
  sh "$repo/tests/openvpn-defaults.sh" "$tmp/uci" "$fixture/feeds/luci/$vpn"
fi
grep -Fxq 'PKG_CONFIG_DEPENDS += CONFIG_PACKAGE_firewall4' "$fixture/feeds/luci/$upnp"
diff -qr "$repo/packages/luci-app-nft-qos" "$fixture/$pkg"
diff -qr "$repo/services/r2s-fan" "$fixture/$fan_pkg"
test -x "$fixture/$fan_pkg/etc/init.d/r2s-fan"
test -x "$fixture/$fan_pkg/usr/sbin/r2s-fan"
sh -n "$fixture/$fan_pkg/etc/init.d/r2s-fan"
sh -n "$fixture/$fan_pkg/usr/sbin/r2s-fan"
sh -n "$fixture/$base"
sh -n "$fixture/feeds/luci/$vpn"
stamp=$(stat -c '%Y:%i' "$fixture/$base" "$fixture/feeds/luci/$vpn" "$fixture/feeds/luci/$upnp" "$fixture/$pkg" "$fixture/$fan_pkg")
run --apply | grep -F '无需修改'
test "$stamp" = "$(stat -c '%Y:%i' "$fixture/$base" "$fixture/feeds/luci/$vpn" "$fixture/feeds/luci/$upnp" "$fixture/$pkg" "$fixture/$fan_pkg")"
printf '%s\n' 'CONFIG_SENTINEL=y' | cmp - "$fixture/.config"
echo 'PASS explicit path, apply, syntax, idempotence, and .config preservation'

cp "$fixture/feeds/luci/$vpn" "$tmp/expected-vpn"
fixture="$tmp/v1 source"
setup
(cd "$fixture/feeds/luci" && git apply "$repo/patches/0002-openvpn-duplicate-cn.patch")
run --apply | grep -F '应用完成'
cmp "$tmp/expected-vpn" "$fixture/feeds/luci/$vpn"
echo 'PASS upgrading the previous patch produces the same defaults'

fixture="$tmp/changed source"
setup
printf '\n# Simulated upstream evolution\n' >> "$fixture/feeds/luci/$vpn"
if run --apply > "$tmp/errors" 2>&1; then echo 'Expected source conflict' >&2; exit 1; fi
grep -Fq '文件与已验证的上游版本不同' "$tmp/errors"
assert_pristine
echo 'PASS upstream conflict changes nothing'

fixture="$tmp/local package collision"
setup
mkdir -p "$fixture/$pkg"
touch "$fixture/$pkg/user-edit"
if run --apply > "$tmp/errors" 2>&1; then echo 'Expected package conflict' >&2; exit 1; fi
grep -Fq '已有包内容不同' "$tmp/errors"
git -C "$src" show "HEAD:$base" | cmp - "$fixture/$base"
test -f "$fixture/$pkg/user-edit"
echo 'PASS existing package is not overwritten'

fixture="$tmp/feeds package collision"
setup
mkdir -p "$fixture/feeds/luci/applications/luci-app-nft-qos"
if run --apply > "$tmp/errors" 2>&1; then echo 'Expected feed duplication conflict' >&2; exit 1; fi
grep -Fq 'feeds 已提供同名包' "$tmp/errors"
assert_pristine
echo 'PASS duplicate feed package guard'

fixture="$tmp/fan package collision"
setup
mkdir -p "$fixture/$fan_pkg"
touch "$fixture/$fan_pkg/user-edit"
if run --apply > "$tmp/errors" 2>&1; then echo 'Expected fan package conflict' >&2; exit 1; fi
grep -Fq '已有包内容不同，不覆盖: package/local/r2s-fan' "$tmp/errors"
git -C "$src" show "HEAD:$base" | cmp - "$fixture/$base"
test ! -e "$fixture/$pkg"
test -f "$fixture/$fan_pkg/user-edit"
echo 'PASS fan package conflict stops all changes'
