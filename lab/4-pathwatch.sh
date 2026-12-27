#!/usr/bin/env bash
# Step 4. Run the tsnet exporter as its own node and scrape it over the tailnet.
. /lab/lab/lib.sh
mkdir -p $R/pw; SSL_CERT_FILE=$R/hs/tls.crt TS_NO_LOGS_NO_SUPPORT=true TS_AUTHKEY=$(cat $R/hs/authkey) nohup ip netns exec relay pathwatch \
  -control https://control.lab.test -dir $R/pw -interval 2s >$R/pw/log 2>&1 &
IP=; for _ in $(seq 150); do IP=$(ts a status --json | jq -r '.Peer[]|select(.HostName=="pathwatch")|.TailscaleIPs[0]'); [ -n "$IP" ] && break; sleep .1; done
sleep 7; say "easy NATs"; n a curl -s -m 5 http://$IP/metrics | grep -v '^#'
say "block UDP at a's router"; n ra iptables -I FORWARD -p udp -j DROP; sleep 14; n a curl -s -m 5 http://$IP/metrics | grep -v '^#'
grep served $R/pw/log | tail -1
