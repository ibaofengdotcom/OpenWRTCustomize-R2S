#!/bin/sh
# Called by smoke.sh with a private directory and the patched defaults script.
set -eu
sandbox=$1
defaults=$2
mkdir -p "$sandbox/config" "$sandbox/delta"
touch "$sandbox/config/network" "$sandbox/config/firewall" "$sandbox/config/openvpn"
uci() { "$UCI_BIN" -c "$sandbox/config" -P "$sandbox/delta" "$@"; }

run_defaults() (
    # Redirect the two non-UCI filesystem operations to the test directory.
    mkdir() { [ "$*" = '-p /etc/openvpn/pki' ] || exit 1; command mkdir -p "$sandbox/pki"; }
    rm() { [ "$*" = '-f /tmp/luci-indexcache' ] || exit 1; command rm -f "$sandbox/luci-indexcache"; }
    . "$defaults"
)

run_defaults
test "$(uci get openvpn.myvpn.duplicate_cn)" = 1
test "$(uci get openvpn.myvpn.enabled)" = 0
uci export openvpn | sed -n 's/^[[:space:]]*list push //p' > "$sandbox/push"
grep -Fxq "'route 10.9.52.0 255.255.255.0'" "$sandbox/push"
grep -Fxq "'dhcp-option DNS 10.9.52.1'" "$sandbox/push"
if grep -Fq '192.168.1.' "$sandbox/push"; then exit 1; fi
echo 'PASS fresh OpenVPN route, DNS, and duplicate_cn'

uci batch <<'UCI'
delete openvpn.myvpn.duplicate_cn
delete openvpn.myvpn.push
add_list openvpn.myvpn.push='route 10.77.0.0 255.255.0.0'
add_list openvpn.myvpn.push='dhcp-option DNS 10.77.0.53'
set openvpn.myvpn.port='61194'
set openvpn.myvpn.enabled='1'
commit openvpn
UCI
uci export openvpn > "$sandbox/before"
run_defaults
test "$(uci get openvpn.myvpn.duplicate_cn)" = 1
uci export openvpn | sed '/^[[:space:]]*option duplicate_cn /d' | cmp - "$sandbox/before"
for value in 0 1; do
    uci set "openvpn.myvpn.duplicate_cn=$value"
    uci commit openvpn
    uci export openvpn > "$sandbox/before"
    run_defaults
    uci export openvpn | cmp - "$sandbox/before"
done
echo 'PASS retained OpenVPN configuration with duplicate_cn missing, zero, or one'
