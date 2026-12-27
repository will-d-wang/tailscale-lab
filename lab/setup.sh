#!/usr/bin/env bash
# Topology ("203.0.113.0/24" plays the internet):
#   a 192.168.1.2 -- ra (NAT) .21 --+-- internet --+-- .22 rb (NAT) -- b 192.168.2.2
#   ctl .10 (headscale)  derp1 .11  derp2 .12  relay .30 (a node with a public IP)
set -euo pipefail; . /lab/lab/lib.sh
mount -o remount,rw /proc/sys
echo "203.0.113.10 control.lab.test" >>/etc/hosts
mkdir -p $R/hs $R/derp1 $R/derp2; ip netns add net; n net ip link add br0 type bridge; n net ip link set br0 up
public() { ip netns add $1; n $1 ip link set lo up; ip -n net link add $1 type veth peer name wan0 netns $1
  ip -n net link set $1 master br0 up; ip -n $1 addr add 203.0.113.$2/24 dev wan0; ip -n $1 link set wan0 up; }
public ctl 10; public derp1 11; public derp2 12; public ra 21; public rb 22; public relay 30
private() { # host router subnet
  ip netns add $1; n $1 ip link set lo up; ip -n $2 link add lan0 type veth peer name eth0 netns $1
  ip -n $2 addr add 192.168.$3.1/24 dev lan0; ip -n $2 link set lan0 up
  ip -n $1 addr add 192.168.$3.2/24 dev eth0; ip -n $1 link set eth0 up; ip -n $1 route add default via 192.168.$3.1
  n $2 sysctl -qw net.ipv4.ip_forward=1
  n $2 iptables -P FORWARD DROP; n $2 iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
  n $2 iptables -A FORWARD -i lan0 -j ACCEPT; n $2 iptables -A INPUT -i wan0 -j DROP; nat $2 easy; }
private a ra 1; private b rb 2

derp_region() { # name id ip : own DERP server with a self-signed cert, pinned by hash in the map
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 30 -subj "/CN=$3" \
    -addext "subjectAltName=IP:$3" -keyout $R/$1/$3.key -out $R/$1/$3.crt 2>/dev/null
  nohup ip netns exec $1 derper -c $R/$1/derper.json -a $3:443 -http-port -1 -hostname $3 -certmode manual -certdir $R/$1 >$R/$1/log 2>&1 & echo $! >$R/$1/pid
  local h=$(openssl x509 -in $R/$1/$3.crt -outform der | sha256sum | cut -d' ' -f1)
  cat <<Y
  $2:
    regionid: $2
    regioncode: $1
    regionname: Lab $1
    nodes:
      - name: ${2}a
        regionid: $2
        hostname: $3
        ipv4: $3
        ipv6: none
        certname: sha256-raw:$h
Y
}
{ echo "regions:"; derp_region derp1 901 203.0.113.11; derp_region derp2 902 203.0.113.12; } >$R/hs/derp.yaml
cat >$R/hs/policy.json <<'P'
{"grants":[{"src":["*"],"dst":["*"],"ip":["*"]}]}
P
cat >$R/hs/config.yaml <<Y
server_url: https://control.lab.test
listen_addr: 203.0.113.10:443
tls_cert_path: $R/hs/tls.crt
tls_key_path: $R/hs/tls.key
metrics_listen_addr: 127.0.0.1:9090
grpc_listen_addr: 127.0.0.1:50443
noise: {private_key_path: $R/hs/noise.key}
prefixes: {v4: 100.64.0.0/10, v6: "fd7a:115c:a1e0::/48", allocation: sequential}
derp: {server: {enabled: false}, urls: [], paths: [$R/hs/derp.yaml], auto_update_enabled: false}
disable_check_updates: true
database: {type: sqlite, sqlite: {path: $R/hs/db.sqlite}}
log: {level: info}
policy: {mode: file, path: $R/hs/policy.json}
dns: {magic_dns: false, base_domain: tailnet.test, override_local_dns: false}
unix_socket: $R/hs/hs.sock
Y
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 30 -subj "/CN=lab control" \
  -addext "subjectAltName=DNS:control.lab.test" -keyout $R/hs/tls.key -out $R/hs/tls.crt 2>/dev/null
start_control
hs users create lab >/dev/null; hs preauthkeys create --user 1 --reusable --expiration 24h 2>/dev/null | tail -1 >$R/hs/authkey
for x in a b relay; do start_node $x; join $x; done
say "lab ready"; ts a status
