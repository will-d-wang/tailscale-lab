#!/usr/bin/env bash
# tailscale/tailscale#21947: a peer's CallMeMaybe stream can starve our own.
# b's public IP changes while traffic flows. The coordination server is stopped
# first, so CallMeMaybe over DERP is the only way a can learn b's new address.
. /lab/lab/lib.sh
if [ -n "$1" ]; then export TAILSCALED=$1; stop_node a; stop_node b; start_node a; start_node b; sleep 3; fi
ts a ping --c 10 --until-direct b >/dev/null; stop_control
n a ping -q -i .05 100.64.0.2 >/dev/null 2>&1 & P1=$!
sleep 12; echo "before: $(path a b)"
c() { ts $1 debug metrics | awk '/^magicsock_disco_sent_callmemaybe /{print $2}'; }
a0=$(c a); b0=$(c b)
ip -n rb addr add 203.0.113.99/24 dev wan0; ip -n rb addr del 203.0.113.22/24 dev wan0
ip -n rb addr show wan0 | grep -q 203.0.113.99 || ip -n rb addr add 203.0.113.99/24 dev wan0
n rb conntrack -F >/dev/null 2>&1
wait_path a b DERP 15; wait_path a b '^direct' 60
echo "CallMeMaybe sent since the change: a=$(( $(c a)-a0 )) b=$(( $(c b)-b0 ))"; kill $P1
