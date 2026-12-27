#!/usr/bin/env bash
# Predict: what still works without the coordination server? After a restart?
. /lab/lab/lib.sh
ts a ping --c 10 --until-direct b >/dev/null
say "stop headscale; ping for 10 s"; stop_control; probe 10 /tmp/p; wait $PROBE; gaps /tmp/p
echo "state of a: $(ts a status --json | jq -r .BackendState)"
say "restart tailscaled on a, control still down"; stop_node a; start_node a; sleep 8
echo "state of a: $(ts a status --json | jq -r .BackendState)"; n a ping -c 3 -W 1 100.64.0.2 | tail -2
say "bring headscale back"; start_control; t0=$(date +%s)
until n a ping -c1 -W1 100.64.0.2 >/dev/null 2>&1; do sleep .2; [ $(( $(date +%s)-t0 )) -gt 60 ] && { echo "not recovered after 60 s"; exit 1; }; done; echo "a reaches b again after $(( $(date +%s)-t0 )) s"
