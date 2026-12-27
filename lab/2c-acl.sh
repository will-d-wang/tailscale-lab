#!/usr/bin/env bash
# Predict: which machine drops a packet the policy forbids?
. /lab/lab/lib.sh
B=$(tsip b); drops() { ts $1 metrics print | grep -E 'dropped_packets_total.*acl' || echo "  (no acl drops)"; }
n b sh -c 'while :; do echo hi | nc -l -p 8001 >/dev/null; done' & S1=$!
n b sh -c 'while :; do echo hi | nc -l -p 8002 >/dev/null; done' & S2=$!
policy() { echo "$1" >$R/hs/policy.json; kill -HUP "$(cat $R/hs/pid)"; sleep 2; }
try() { n a timeout 2 nc -z -w 1 $B $1 && echo "port $1 open" || echo "port $1 blocked"; }
say "allow everything"; try 8001; try 8002
say "allow only 8001"; policy '{"grants":[{"src":["*"],"dst":["*"],"ip":["tcp:8001"]}]}'; try 8001; try 8002
echo "sender a:";   drops a; echo "receiver b:"; drops b
say "restore"; policy '{"grants":[{"src":["*"],"dst":["*"],"ip":["*"]}]}'; try 8002
kill $S1 $S2; pkill -x nc; true
