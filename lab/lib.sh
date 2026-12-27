# Helpers shared by the experiments. Runs inside the container.
R=/run/lab
n()  { local ns=$1; shift; ip netns exec "$ns" "$@"; }        # run in a machine
ts() { local ns=$1; shift; n "$ns" tailscale --socket=$R/$ns/ts.sock "$@"; }
tsip() { ts "$1" ip -4; }
hs() { headscale -c $R/hs/config.yaml "$@"; }
now() { local t=${EPOCHREALTIME/./}; echo $(( t/1000 )); }   # milliseconds
say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
start_node() { # name [extra tailscaled flags]
  local ns=$1; shift; mkdir -p $R/$ns
  SSL_CERT_FILE=$R/hs/tls.crt TS_NO_LOGS_NO_SUPPORT=true TS_DEBUG_DISCO=${DISCO:-false} \
    nohup ip netns exec $ns ${TAILSCALED:-tailscaled} --statedir=$R/$ns --socket=$R/$ns/ts.sock \
    --port=41641 --verbose=1 "$@" >>$R/$ns/log 2>&1 &
  echo $! >$R/$ns/pid
  for _ in $(seq 50); do [ -S $R/$ns/ts.sock ] && return; sleep .1; done; echo "tailscaled $ns did not start"; return 1
}
stop_node() { kill "$(cat $R/$1/pid)"; while kill -0 "$(cat $R/$1/pid)" 2>/dev/null; do sleep .1; done; rm -f $R/$1/ts.sock; }
join() { ts "$1" up --login-server=https://control.lab.test --authkey="$(cat $R/hs/authkey)" --hostname="$1" --accept-dns=false --timeout=30s; }
start_control() { nohup ip netns exec ctl headscale -c $R/hs/config.yaml serve >>$R/hs/log 2>&1 & echo $! >$R/hs/pid
  for _ in $(seq 100); do n ctl curl -sfk https://203.0.113.10/health >/dev/null && return; sleep .1; done; echo "headscale did not start"; tail $R/hs/log; return 1; }
stop_control() { kill "$(cat $R/hs/pid)"; }
nat() { # nat <ra|rb> <easy|hard>: easy keeps ports stable, hard randomises per destination
  n $1 iptables -t nat -F POSTROUTING
  n $1 iptables -t nat -A POSTROUTING -o wan0 -j MASQUERADE $([ "$2" = hard ] && echo --random-fully)
  n $1 conntrack -F >/dev/null 2>&1 || true
}
path() { ts "$1" status --json | jq -r --arg h "$2" '.Peer[]|select(.HostName==$h)|if .CurAddr!="" then "direct "+.CurAddr elif .PeerRelay!="" then "peer-relay "+.PeerRelay else "DERP "+.Relay end'; }
wait_path() { # from to regex seconds
  local t0=$(now) p; while :; do p=$(path $1 $2); local ms=$(( $(now)-t0 ))
    [[ $p =~ $3 ]] && { echo "$1->$2 is '$p' after ${ms} ms"; return 0; }
    [ $ms -gt $(( $4*1000 )) ] && { echo "$1->$2 still '$p' after $4 s"; return 1; }; sleep .1; done; }
probe() { # probe <secs> <file>: a -> b ping, 10/s, timestamped
  n a ping -D -O -i .1 -W 1 -w "$1" 100.64.0.2 >"$2" 2>&1 & PROBE=$!; }
gaps() { # summarise loss and longest outage in a probe file
  awk '/bytes from/{t=substr($1,2)+0; if(p&&t-p>m)m=t-p; p=t; c++} /packets transmitted/{print; } END{printf "longest gap between replies: %.2f s\n", m}' "$1"; }
