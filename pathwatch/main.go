// Pathwatch joins a tailnet as its own node and reports, in Prometheus format,
// how it reaches each online peer: directly, through a peer relay, or by DERP.
package main

import (
	"context"
	"flag"
	"fmt"
	"log"
	"net/http"
	"slices"
	"strings"
	"sync"
	"time"

	"tailscale.com/client/local"
	"tailscale.com/ipn/ipnstate"
	"tailscale.com/tailcfg"
	"tailscale.com/tsnet"
)

var (
	control  = flag.String("control", "", "coordination server URL; empty means Tailscale's")
	dir      = flag.String("dir", "", "state directory")
	interval = flag.Duration("interval", 30*time.Second, "time between probe rounds")
)

type result struct {
	path    string // direct, peer_relay, derp, or unreachable
	latency float64
}

type watcher struct {
	lc *local.Client
	mu sync.Mutex
	// peers is replaced as a whole after each round, so departed peers vanish.
	peers map[string]result
}

func classify(pr *ipnstate.PingResult, err error) result {
	if err != nil || pr.Err != "" {
		return result{path: "unreachable"}
	}
	r := result{path: "direct", latency: pr.LatencySeconds}
	switch {
	case pr.PeerRelay != "":
		r.path = "peer_relay"
	case pr.DERPRegionID != 0:
		r.path = "derp"
	}
	return r
}

func (w *watcher) probe(ctx context.Context) error {
	st, err := w.lc.Status(ctx)
	if err != nil {
		return err
	}
	var (
		wg   sync.WaitGroup
		mu   sync.Mutex
		next = map[string]result{}
		sem  = make(chan struct{}, 16) // bound concurrent probes on large tailnets
	)
	for _, p := range st.Peer {
		if !p.Online || len(p.TailscaleIPs) == 0 {
			continue
		}
		wg.Go(func() {
			sem <- struct{}{}
			defer func() { <-sem }()
			ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
			defer cancel()
			r := classify(w.lc.Ping(ctx, p.TailscaleIPs[0], tailcfg.PingDisco))
			mu.Lock()
			defer mu.Unlock()
			next[p.HostName] = r
		})
	}
	wg.Wait()
	w.mu.Lock()
	defer w.mu.Unlock()
	w.peers = next
	return nil
}

func (w *watcher) ServeHTTP(rw http.ResponseWriter, r *http.Request) {
	// The connection itself is authenticated, so there is no token to check.
	who, err := w.lc.WhoIs(r.Context(), r.RemoteAddr)
	if err != nil {
		http.Error(rw, "unknown caller", http.StatusForbidden)
		return
	}
	log.Printf("served %s (%s)", who.Node.ComputedName, who.UserProfile.LoginName)
	w.mu.Lock()
	defer w.mu.Unlock()
	names := make([]string, 0, len(w.peers))
	for n := range w.peers {
		names = append(names, n)
	}
	slices.Sort(names)
	var b strings.Builder
	b.WriteString("# HELP pathwatch_peer_path Current path to the peer (always 1).\n# TYPE pathwatch_peer_path gauge\n")
	for _, n := range names {
		fmt.Fprintf(&b, "pathwatch_peer_path{peer=%q,path=%q} 1\n", n, w.peers[n].path)
	}
	b.WriteString("# HELP pathwatch_peer_latency_seconds Disco ping round trip.\n# TYPE pathwatch_peer_latency_seconds gauge\n")
	for _, n := range names {
		if w.peers[n].path != "unreachable" {
			fmt.Fprintf(&b, "pathwatch_peer_latency_seconds{peer=%q} %g\n", n, w.peers[n].latency)
		}
	}
	rw.Header().Set("Content-Type", "text/plain; version=0.0.4")
	fmt.Fprint(rw, b.String())
}

func main() {
	flag.Parse()
	s := &tsnet.Server{Hostname: "pathwatch", Dir: *dir, ControlURL: *control}
	defer s.Close()
	ln, err := s.Listen("tcp", ":80")
	if err != nil {
		log.Fatal(err)
	}
	lc, err := s.LocalClient()
	if err != nil {
		log.Fatal(err)
	}
	w := &watcher{lc: lc}
	go func() {
		for ; ; time.Sleep(*interval) {
			if err := w.probe(context.Background()); err != nil {
				log.Printf("probe: %v", err)
			}
		}
	}()
	http.Handle("/metrics", w)
	log.Fatal(http.Serve(ln, nil))
}
