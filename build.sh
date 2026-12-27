#!/usr/bin/env bash
# Fetches Tailscale at a pinned commit and builds the lab: current code, the
# same code with the endpoint.go change from tailscale/tailscale#23328, and
# the container image. Needs Docker, git, curl, and Go 1.21 or later.
set -euo pipefail
cd "$(dirname "$0")"
BASE=b3c6c81757947c70eb17104a2c5403dfbf3580a5
FIX=3009a4519be7a8065e1f3b90fe37d9a0ed46ac91
export GOTOOLCHAIN=go1.27.5 CGO_ENABLED=0
mkdir -p bin
if [ ! -d src ]; then
  git init -q src
  git -C src fetch -q --depth 1 https://github.com/tailscale/tailscale "$BASE"
  git -C src checkout -q FETCH_HEAD
fi
(cd src && go build -o ../bin/ ./cmd/tailscale ./cmd/tailscaled ./cmd/derper)
(cd pathwatch && go build -o ../bin/pathwatch .)
curl -sfL "https://github.com/tailscale/tailscale/commit/$FIX.diff" -o fix.diff
git -C src apply --include=wgengine/magicsock/endpoint.go ../fix.diff
trap 'git -C src checkout -q -- wgengine/magicsock/endpoint.go' EXIT
(cd src && go build -o ../bin/tailscaled-pr23328 ./cmd/tailscaled)
./labctl build
echo "ready: ./labctl exp 2a-block-udp"
