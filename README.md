# tailscale-lab

A small simulated internet for testing how Tailscale behaves when things break.
It runs in one Linux container: a coordination server
([Headscale](https://github.com/juanfont/headscale)), two DERP relay regions, two
NAT routers, and three nodes. Tailscale is built from source at a pinned commit.

    a 192.168.1.2 -- ra (NAT) .21 --+-- 203.0.113.0/24 --+-- .22 rb (NAT) -- b 192.168.2.2
                 ctl .10   derp1 .11   derp2 .12   relay .30

This is an independent project, not affiliated with Tailscale. The write-up is
[When Tailscale Gets Stuck on a Relay](https://wangwill.ca/blog/tailscale-architecture/relay-case-study).

## Run it

Needs Linux on amd64, Docker, git, curl, and Go 1.21 or later (it downloads Go 1.27.5).

    ./build.sh
    ./labctl exp 2a-block-udp     # fresh lab, one experiment, then clean up

The container runs with `--network none`, so the lab cannot reach the internet, your
machine's network, or a real tailnet. It does need `NET_ADMIN`, `SYS_ADMIN`, and
`/dev/net/tun`, and runs without AppArmor confinement, to create network namespaces.

| Experiment | Question |
| --- | --- |
| `1-watch` | How does a new connection find its path? |
| `2a-block-udp` | How long is the outage when UDP is blocked mid-connection? |
| `2b-control-down` | What works without the coordination server? |
| `2c-acl` | Which side drops a packet the policy forbids? |
| `2d-derp-region-down` | What happens when the relay region in use dies? |
| `2e-hard-nat-relay` | What does a peer relay change when both NATs randomize ports? |
| `3-trace` | What does the client log while a path is found? |
| `4-pathwatch` | Does the `pathwatch` exporter notice a path change? |
| `4-issue-21947` | Can a peer's CallMeMaybe messages starve our own? |

`./labctl up` starts a lab that stays up, `./labctl sh a` opens a shell in a node, and
`./labctl down` removes it. Raw output from my runs is in `results/`.

## Reproduce tailscale/tailscale#21947

    ./labctl exp 4-issue-21947                        # current code
    ./labctl exp 4-issue-21947 tailscaled-pr23328     # with the change from PR #23328

| Build | Direct again within 60 s |
| --- | --- |
| `b3c6c81` | 1 of 10 runs |
| `b3c6c81` with `endpoint.go` from #23328 | 7 of 7 runs |

Set `TAG` to run copies in parallel: `TAG=-1 ./labctl exp 4-issue-21947 &`.

Latency in the lab is close to zero, so timings show protocol timers, not real-world speed.

## pathwatch

A small [`tsnet`](https://pkg.go.dev/tailscale.com/tsnet) service that joins a tailnet and
exports each peer's path (direct, peer relay, or DERP) as Prometheus metrics.
