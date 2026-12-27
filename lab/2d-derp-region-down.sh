#!/usr/bin/env bash
# Predict: a pair is relayed through one region and that region dies. What happens?
. /lab/lab/lib.sh
nat ra hard; nat rb hard; stop_node a; stop_node b; start_node a; start_node b; sleep 6
ts a ping --c 3 b; H=$(ts b status --json | jq -r .Self.Relay); echo "path: $(path a b), b's home: $H"
probe 60 /tmp/p; sleep 3
say "kill $H"; kill "$(cat $R/$H/pid)"; t0=$(date +%s)
until [ "$(ts b status --json | jq -r .Self.Relay)" != "$H" ] || [ $(( $(date +%s)-t0 )) -gt 55 ]; do sleep .5; done
echo "b's home is now $(ts b status --json | jq -r .Self.Relay) after $(( $(date +%s)-t0 )) s"
wait $PROBE; gaps /tmp/p
