#!/usr/bin/env bash
# Builds the VLAN lab with Linux network namespaces. Source it, then call lab_up.
# Needs: iproute2, and root OR an unprivileged user namespace (see run-tests.sh).
set -euo pipefail
NODES="sw rtr pc10 pc20 pc30"

lab_up() {
  for n in $NODES; do ip netns add "$n"; ip -n "$n" link set lo up; done

  # Cables: each host to a switch access port, router to the switch trunk port.
  for h in pc10 pc20 pc30; do
    ip link add "$h-eth0" netns "$h" type veth peer name "sw-$h" netns sw
  done
  ip link add rtr-eth0 netns rtr type veth peer name sw-trunk netns sw

  # Switch: one VLAN-aware bridge (like a Cisco switch with VLANs 10/20/30).
  ip -n sw link add br0 type bridge vlan_filtering 1
  for p in sw-pc10 sw-pc20 sw-pc30 sw-trunk; do
    ip -n sw link set "$p" master br0
    ip -n sw link set "$p" up
    ip -n sw bridge vlan del dev "$p" vid 1 2>/dev/null || true
  done
  ip -n sw link set br0 up
  # Access ports: untagged membership + PVID
  ip netns exec sw bridge vlan add dev sw-pc10 vid 10 pvid untagged
  ip netns exec sw bridge vlan add dev sw-pc20 vid 20 pvid untagged
  ip netns exec sw bridge vlan add dev sw-pc30 vid 30 pvid untagged
  # Trunk port: tagged 10,20,30
  for v in 10 20 30; do ip netns exec sw bridge vlan add dev sw-trunk vid "$v"; done

  # Hosts
  ip -n pc10 addr add 10.10.10.11/24 dev pc10-eth0
  ip -n pc20 addr add 10.10.20.11/24 dev pc20-eth0
  ip -n pc30 addr add 10.10.30.11/24 dev pc30-eth0
  ip -n pc10 link set pc10-eth0 up; ip -n pc20 link set pc20-eth0 up; ip -n pc30 link set pc30-eth0 up
  ip -n pc10 route add default via 10.10.10.1
  ip -n pc20 route add default via 10.10.20.1
  ip -n pc30 route add default via 10.10.30.1

  # Router on a stick: one physical link, one 802.1Q subinterface per VLAN.
  ip -n rtr link set rtr-eth0 up
  for v in 10 20 30; do
    ip -n rtr link add link rtr-eth0 name "rtr-eth0.$v" type vlan id "$v"
    ip -n rtr addr add "10.10.$v.1/24" dev "rtr-eth0.$v"
    ip -n rtr link set "rtr-eth0.$v" up
  done
  ip netns exec rtr sysctl -qw net.ipv4.ip_forward=1
  sleep 1
}

# Policy: guest VLAN 30 may reach the router but not VLAN 10 or 20.
lab_policy_guest_block() {
  ip -n rtr rule add iif rtr-eth0.30 to 10.10.10.0/24 unreachable priority 100
  ip -n rtr rule add iif rtr-eth0.30 to 10.10.20.0/24 unreachable priority 101
}
lab_router_off() { ip netns exec rtr sysctl -qw net.ipv4.ip_forward=0; }
lab_router_on()  { ip netns exec rtr sysctl -qw net.ipv4.ip_forward=1; }
