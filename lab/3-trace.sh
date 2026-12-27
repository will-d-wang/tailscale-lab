#!/usr/bin/env bash
# Step 3. One connection's life in the daemon's own log: relay, discovery, direct.
export DISCO=true; . /lab/lab/lib.sh
stop_node a; stop_node b; start_node a; start_node b; sleep 4; L=$(wc -l <$R/a/log)
n a ping -c 8 -i .3 100.64.0.2 | tail -2
tail -n +$L $R/a/log | grep -E 'disco|derp route|adding connection|Accept: ICMP|bestAddr|now using|handshake' | grep -v 'disco-looking frame' | cut -c1-230 | head -28
