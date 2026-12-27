#!/usr/bin/env bash
# Predict: both NATs randomise ports. Can the pair go direct? What does a peer relay change?
. /lab/lab/lib.sh
nat ra hard; nat rb hard; stop_node a; stop_node b; start_node a; start_node b; sleep 5
ts a netcheck 2>&1 | grep Mapping
ts a ping --c 8 --until-direct b; echo "path: $(path a b)"
say "turn node 'relay' (public IP) into a peer relay, with a policy grant"
ts relay set --relay-server-port=40000
echo '{"grants":[{"src":["*"],"dst":["*"],"ip":["*"]},{"src":["*"],"dst":["*"],"app":{"tailscale.com/cap/relay":[{}]}}]}' >$R/hs/policy.json
kill -HUP "$(cat $R/hs/pid)"; sleep 3; tail -2 $R/hs/log | cut -c1-200
ts a debug peer-relay-servers
probe 40 /tmp/p; wait_path a b '^(peer-relay|direct)' 38; wait $PROBE; gaps /tmp/p; ts a ping --c 3 b
