package torr

import (
	"context"
	"net"
	"testing"
	"time"

	"server/settings"
)

// TestThePublicIPLookupGivesUpAfter3s: with no public IP set, the engine asks
// a resolver; one that never answers must not hold the engine's start (and
// with it every add and every settings write) for ever.
func TestThePublicIPLookupGivesUpAfter3s(t *testing.T) {
	offlineBTS(t, nil)
	prevIP, prev4 := settings.PubIPv4, getPublicIP4
	settings.PubIPv4 = ""
	getPublicIP4 = func(ctx context.Context) (net.IP, error) {
		<-ctx.Done()
		return nil, ctx.Err()
	}
	t.Cleanup(func() { settings.PubIPv4, getPublicIP4 = prevIP, prev4 })
	bt := NewBTS()
	began := time.Now()
	bt.configure(context.Background())
	if took := time.Since(began); took > 4*time.Second {
		t.Fatalf("configure took %v with a resolver that never answers", took)
	}
}
