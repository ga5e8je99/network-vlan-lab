# VLAN and inter-VLAN routing lab

A small, reproducible lab: one switch with three VLANs, one router doing router-on-a-stick (802.1Q subinterfaces), and a guest-isolation policy. It runs on any Linux box with `iproute2` using network namespaces, no VMs and no root needed.

```
 pc10 (VLAN10 STAFF   10.10.10.0/24) --\
 pc20 (VLAN20 SERVERS 10.10.20.0/24) ---[ sw: VLAN-aware bridge ]==trunk 10/20/30==[ rtr ]
 pc30 (VLAN30 GUEST   10.10.30.0/24) --/
```

## Run it
```
./lab/run-tests.sh
```
It creates a private user and network namespace, builds the topology (`lab/lab.sh`), runs the checks, and everything disappears when it exits.

## What was tested (really run)
On Linux with iproute2 5.15 as an unprivileged user, 14 checks, all passing:
- Each host reaches its own gateway.
- Inter-VLAN routing works in all directions through the router.
- The switch table shows access ports untagged per VLAN and a tagged trunk (10, 20, 30).
- A host given an address in another VLAN still cannot reach hosts there (layer 2 isolation).
- With router forwarding off, inter-VLAN traffic fails but gateways still answer.
- Guest policy: guest cannot reach STAFF or SERVERS, still reaches its gateway.

## Limits, said plainly
- The guest rule is a stateless `ip rule`, so replies from guest to staff are also dropped. The test sandbox had no nftables. A stateful firewall would allow staff-to-guest.
- `cisco/sw1.cfg` and `cisco/r1.cfg` are hand-written equivalents for Cisco IOS. They have **not** been run on real devices or Packet Tracer. No `.pkt` file is included; I did not generate one.
- No DHCP, STP, DTP or native VLAN handling in this lab.
