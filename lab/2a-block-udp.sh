#!/usr/bin/env bash
# Predict: does traffic survive when UDP is blocked mid-connection? For how long is it down?
. /lab/lab/lib.sh
ts a ping --c 10 --until-direct b >/dev/null; echo "before: $(path a b)"
probe 24 /tmp/p; sleep 3
say "block all UDP at a's router"; n ra iptables -I FORWARD -p udp -j DROP
wait_path a b DERP 15; sleep 3
say "unblock"; n ra iptables -D FORWARD -p udp -j DROP
wait_path a b direct 60; wait $PROBE; gaps /tmp/p
