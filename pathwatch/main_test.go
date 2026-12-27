package main

import (
	"errors"
	"testing"

	"tailscale.com/ipn/ipnstate"
)

func TestClassify(t *testing.T) {
	for _, tt := range []struct {
		want string
		pr   *ipnstate.PingResult
		err  error
	}{
		{"direct", &ipnstate.PingResult{Endpoint: "203.0.113.22:41641"}, nil},
		{"peer_relay", &ipnstate.PingResult{PeerRelay: "203.0.113.30:40000:vni:1"}, nil},
		{"derp", &ipnstate.PingResult{DERPRegionID: 901}, nil},
		{"unreachable", &ipnstate.PingResult{Err: "timeout"}, nil},
		{"unreachable", nil, errors.New("deadline exceeded")},
	} {
		if got := classify(tt.pr, tt.err).path; got != tt.want {
			t.Errorf("classify(%+v, %v) = %q, want %q", tt.pr, tt.err, got, tt.want)
		}
	}
}
