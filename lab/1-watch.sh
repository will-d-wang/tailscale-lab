#!/usr/bin/env bash
# Step 1. Watch a connection start on DERP and move to direct UDP.
. /lab/lab/lib.sh
say "netcheck on a"; ts a netcheck 2>&1 | grep -v '^$'
say "restart a and b so no path is known, then ping"
stop_node a; stop_node b; start_node a; start_node b
until ts a status >/dev/null 2>&1 && ts b status >/dev/null 2>&1; do sleep .1; done
ts a ping --c 10 --until-direct b
say "why: path events recorded by a's magicsock"
ts a debug peer-endpoint-changes "$(tsip b)" | jq -c '.[]|{What,From:(.From|tostring|.[0:70]),To:(.To|tostring|.[0:70])}' 2>/dev/null | head -12
say "what the coordination server told a about b"
ts a debug netmap | jq '.Peers[]|select(.ComputedName=="b" or .Name=="b.lab.test.")|{Name,Key,DiscoKey,Endpoints,HomeDERP,AllowedIPs}'
