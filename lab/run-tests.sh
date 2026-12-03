#!/usr/bin/env bash
# Runs the whole lab and its checks. Works as root or as a normal user
# (it re-executes itself in a private user + network + mount namespace).
set -uo pipefail
SELF="$(readlink -f "$0")"; cd "$(dirname "$SELF")"
if [ "${LAB_INNER:-}" != 1 ]; then
  if [ "$(id -u)" = 0 ]; then exec env LAB_INNER=1 unshare -nm "$SELF" "$@"; fi
  exec env LAB_INNER=1 unshare -Urnm "$SELF" "$@"
fi
mount -t tmpfs tmpfs /run 2>/dev/null && mkdir -p /run/netns
source ./lab.sh
pass=0; fail=0
check() { # check "name" expect(ok|fail) cmd...
  local name=$1 expect=$2; shift 2
  if "$@" >/dev/null 2>&1; then got=ok; else got=fail; fi
  if [ "$got" = "$expect" ]; then echo "PASS  $name"; pass=$((pass+1)); else echo "FAIL  $name (expected $expect)"; fail=$((fail+1)); fi
}
P() { ip netns exec "$1" ping -c1 -W1 "$2"; }

lab_up
echo "--- switch VLAN table"; ip netns exec sw bridge vlan show
echo "--- tests"
check "pc10 reaches its gateway 10.10.10.1"          ok   P pc10 10.10.10.1
check "pc20 reaches its gateway 10.10.20.1"          ok   P pc20 10.10.20.1
check "pc30 reaches its gateway 10.10.30.1"          ok   P pc30 10.10.30.1
check "pc10 -> pc20 via router (inter-VLAN)"         ok   P pc10 10.10.20.11
check "pc20 -> pc30 via router (inter-VLAN)"         ok   P pc20 10.10.30.11
check "pc30 -> pc10 via router (inter-VLAN)"         ok   P pc30 10.10.10.11
# VLAN isolation: a host cannot talk to another VLAN's subnet at layer 2
ip -n pc10 addr add 10.10.20.99/24 dev pc10-eth0
check "pc10 with a VLAN20 address cannot ARP pc20 (L2 isolation)" fail ip netns exec pc10 ping -c1 -W1 -I 10.10.20.99 10.10.20.11 
ip -n pc10 addr del 10.10.20.99/24 dev pc10-eth0
lab_router_off
check "router forwarding off: pc10 -> pc20 fails"    fail P pc10 10.10.20.11
check "router forwarding off: gateway still answers" ok   P pc10 10.10.10.1
lab_router_on
check "router forwarding back on: pc10 -> pc20 ok"   ok   P pc10 10.10.20.11
lab_policy_guest_block
check "guest policy: pc30 -> pc10 blocked"           fail P pc30 10.10.10.11
check "guest policy: pc30 -> pc20 blocked"           fail P pc30 10.10.20.11
check "guest policy: pc30 still reaches its gateway" ok   P pc30 10.10.30.1
# The Linux rule is stateless (no nftables in the test sandbox), so replies from
# guest to staff are dropped too. A stateful firewall or Cisco "established" ACL would allow this.
check "guest policy (stateless): pc10 -> pc30 echo reply is dropped" fail P pc10 10.10.30.11
echo "--- $pass passed, $fail failed"
[ "$fail" = 0 ]
