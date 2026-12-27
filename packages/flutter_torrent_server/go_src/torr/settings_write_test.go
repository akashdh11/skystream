package torr

import (
	"errors"
	"math"
	"runtime/debug"
	"testing"
	"time"

	"github.com/anacrolix/torrent"

	sets "server/settings"
	"server/torr/utils"
)

func loadThree(t *testing.T, bt *BTServer) {
	t.Helper()
	for i := 0; i < 3; i++ {
		if _, err := NewTorrent(randomSpec(), bt); err != nil {
			t.Fatal(err)
		}
	}
}

// write applies change to a copy of the settings in force, and says how long
// the write took.
func write(change func(*sets.BTSets)) time.Duration {
	next := *sets.Sets()
	change(&next)
	began := time.Now()
	SetSettings(&next)
	return time.Since(began)
}

// TestACacheOnlyWriteKeepsTheTorrents: the cache's size and read-ahead go to
// the running engine; every other write drops every torrent and rebuilds it,
// which is why the app writes them once, before its first add.
func TestACacheOnlyWriteKeepsTheTorrents(t *testing.T) {
	bt := offlineBTS(t, nil)
	loadThree(t, bt)
	client, _ := bt.engine()
	took := write(func(s *sets.BTSets) {
		s.CacheSize = 256 << 20
		s.ReaderReadAHead = 75
		s.PreloadCache = 40
	})
	if kept := len(bt.ListTorrents()); kept != 3 {
		t.Fatalf("a cache-only write kept %d torrents of 3 (%v)", kept, took)
	}
	if took >= 50*time.Millisecond {
		t.Fatalf("a cache-only write took %v", took)
	}
	if now, _ := bt.engine(); now != client {
		t.Fatal("a cache-only write rebuilt the engine")
	}
	if _, stor := bt.engine(); stor.Capacity() != 256<<20 {
		t.Fatalf("the running storage's capacity is %d, want 256 MB", stor.Capacity())
	}
}

func TestAnyOtherWriteRebuildsAndKeepsAClient(t *testing.T) {
	bt := offlineBTS(t, nil)
	loadThree(t, bt)
	t.Cleanup(setConnectGapForTest(10 * time.Millisecond))
	// The first Connect after the write fails, as a port still held by the
	// old engine would make it: the write tries again.
	calls := 0
	prev := newClient
	newClient = func(cfg *torrent.ClientConfig) (*torrent.Client, error) {
		calls++
		if calls == 1 {
			return nil, errors.New("listen: address already in use")
		}
		return prev(cfg)
	}
	t.Cleanup(func() { newClient = prev })
	write(func(s *sets.BTSets) { s.ConnectionsLimit = 40 })
	if client, _ := bt.engine(); client == nil {
		t.Fatal("no engine after the write")
	}
	if calls != 2 {
		t.Fatalf("Connect ran %d times, want 2 (one failure, one retry)", calls)
	}
}

// TestAWriteThatMeetsTheStopSetsNoMemoryLimit: it has the storage in its hands
// when the server stops, which takes the limit away, and gives it the new size
// after that. Nobody would lift that limit.
func TestAWriteThatMeetsTheStopSetsNoMemoryLimit(t *testing.T) {
	bt := offlineBTS(t, nil)
	_, stor := bt.engine()
	bt.Stop()
	utils.LiftMemoryLimit()
	stor.SetCapacity(256 << 20)
	if got := debug.SetMemoryLimit(-1); got != math.MaxInt64 {
		t.Fatalf("a limit of %d MiB is left", got>>20)
	}
}
