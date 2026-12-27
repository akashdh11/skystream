package torr

import (
	"bytes"
	"errors"
	"net"
	"runtime"
	"runtime/pprof"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/anacrolix/dht/v2"
	"github.com/anacrolix/torrent"

	"server/settings"
)

// onLoopback makes the engines a test starts listen on 127.0.0.1 alone.
func onLoopback(t *testing.T) {
	t.Helper()
	prev := settings.TorAddr
	settings.TorAddr = "127.0.0.1:0"
	t.Cleanup(func() { settings.TorAddr = prev })
}

// asOnAPhone is an engine with everything a phone's has: TCP, uTP and DHT.
func asOnAPhone(s *settings.BTSets) {
	s.DisableTCP, s.DisableUTP, s.DisableDHT = false, false, false
}

// steadyGoroutines is how many goroutines run once their number has stood
// still for a second.
func steadyGoroutines() int {
	n, since := runtime.NumGoroutine(), time.Now()
	for time.Since(since) < time.Second {
		time.Sleep(20 * time.Millisecond)
		if now := runtime.NumGoroutine(); now != n {
			n, since = now, time.Now()
		}
	}
	return n
}

// noMoreGoroutinesThan waits up to 15 s, a slow query's end and more, for the
// goroutines to come down to most, and fails with what runs when they don't.
func noMoreGoroutinesThan(t *testing.T, most int) {
	t.Helper()
	for deadline := time.Now().Add(15 * time.Second); runtime.NumGoroutine() > most; time.Sleep(50 * time.Millisecond) {
		if time.Now().After(deadline) {
			var running bytes.Buffer
			_ = pprof.Lookup("goroutine").WriteTo(&running, 1)
			t.Fatalf("%d goroutines, want at most %d:\n%s", runtime.NumGoroutine(), most, &running)
		}
	}
}

// announced lets the torrents just added begin their search in the DHT: the
// engine reads its own port there without a lock, which the race detector
// would hold against a stop in the same instant.
func announced() { time.Sleep(50 * time.Millisecond) }

// TestTenEngineStopsLeaveWhatOneLeaves: with the DHT on, an engine's end left
// the reader of its connection waiting for ever, 64 KB each; and a DHT that
// found no node to begin with (no network, a resolver that blocks them) left
// its first search waiting, and with it the whole engine.
func TestTenEngineStopsLeaveWhatOneLeaves(t *testing.T) {
	silent, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer silent.Close()
	for name, nodes := range map[string]func() ([]dht.Addr, error){
		"no node resolved":          func() ([]dht.Addr, error) { return nil, errors.New("nothing resolved") },
		"no node at all":            func() ([]dht.Addr, error) { return nil, nil },
		"a node that never answers": func() ([]dht.Addr, error) { return []dht.Addr{dht.NewAddr(silent.LocalAddr())}, nil },
	} {
		t.Run(name, func(t *testing.T) {
			onLoopback(t)
			defer SetDHTNodesForTest(nodes)()
			bt := offlineBTS(t, asOnAPhone)
			if client, _ := bt.engine(); len(client.DhtServers()) == 0 {
				t.Fatal("no DHT server: this test shows nothing")
			}
			loadThree(t, bt)
			announced()
			bt.Stop()
			one := steadyGoroutines()
			for i := 0; i < 9; i++ {
				if err := bt.Connect(); err != nil {
					t.Fatal(err)
				}
				loadThree(t, bt)
				announced()
				bt.Stop()
			}
			noMoreGoroutinesThan(t, one)
		})
	}
}

// startsCounted counts the engines started from now on.
func startsCounted(t *testing.T) func() int {
	t.Helper()
	var mu sync.Mutex
	starts := 0
	prev := newClient
	newClient = func(cfg *torrent.ClientConfig) (*torrent.Client, error) {
		mu.Lock()
		starts++
		mu.Unlock()
		return prev(cfg)
	}
	t.Cleanup(func() { newClient = prev })
	return func() int {
		mu.Lock()
		defer mu.Unlock()
		return starts
	}
}

// writeUnderWay begins a settings write that rebuilds the engine, and returns
// once it has dropped the torrents: it now waits a second before it ends the
// engine. The channel closes when the write is through.
func writeUnderWay(t *testing.T, bt *BTServer) <-chan struct{} {
	t.Helper()
	loadThree(t, bt)
	var held []*Torrent
	for _, tor := range bt.ListTorrents() {
		held = append(held, tor)
	}
	done := make(chan struct{})
	go func() {
		defer close(done)
		write(func(s *settings.BTSets) { s.ConnectionsLimit++ })
	}()
	for _, tor := range held {
		select {
		case <-tor.closed:
		case <-time.After(5 * time.Second):
			t.Fatal("the write dropped no torrent")
		}
	}
	return done
}

func through(t *testing.T, done <-chan struct{}) {
	t.Helper()
	select {
	case <-done:
	case <-time.After(20 * time.Second):
		t.Fatal("the settings write never ended")
	}
}

// TestAStopDuringASettingsWriteStartsNoEngine: a write that rebuilds the
// engine takes two seconds and more. One the server's stop overtakes started
// an engine that nobody would ever stop.
func TestAStopDuringASettingsWriteStartsNoEngine(t *testing.T) {
	bt := offlineBTS(t, nil)
	done := writeUnderWay(t, bt)
	starts := startsCounted(t)
	bt.Stop()
	through(t, done)
	if client, _ := bt.engine(); client != nil || starts() != 0 {
		t.Fatalf("the write started %d engines after the stop", starts())
	}
}

// TestASettingsWriteAfterTheStopStartsNoEngine: nor may one that only begins
// once the server has stopped, which waited for the stop's lock.
func TestASettingsWriteAfterTheStopStartsNoEngine(t *testing.T) {
	bt := offlineBTS(t, nil)
	starts := startsCounted(t)
	bt.Stop()
	write(func(s *settings.BTSets) { s.ConnectionsLimit++ })
	if client, _ := bt.engine(); client != nil || starts() != 0 {
		t.Fatalf("the write started %d engines after the stop", starts())
	}
	// The next server's writes rebuild its engine again.
	if err := bt.Connect(); err != nil {
		t.Fatal(err)
	}
	write(func(s *settings.BTSets) { s.ConnectionsLimit++ })
	if client, _ := bt.engine(); client == nil || starts() != 2 {
		t.Fatalf("a write after the next start: %d starts, want 2", starts())
	}
}

// TestAStartEndsTheEngineThatStillRuns: two settings writes at once may both
// have ended the engine before the first starts its own. That one ran on for
// good after the second's start, its port with it.
func TestAStartEndsTheEngineThatStillRuns(t *testing.T) {
	bt := offlineBTS(t, nil)
	first, _ := bt.engine()
	if err := bt.inLife(bt.life(), bt.connect); err != nil {
		t.Fatal(err)
	}
	select {
	case <-first.Closed():
	default:
		t.Fatal("the engine before it still runs")
	}
}

// TestAnOldSettingsWriteLeavesTheNextServersEngineAlone: the same write, with
// the server started again before it is through.
func TestAnOldSettingsWriteLeavesTheNextServersEngineAlone(t *testing.T) {
	bt := offlineBTS(t, nil)
	done := writeUnderWay(t, bt)
	bt.Stop()
	if err := bt.Connect(); err != nil {
		t.Fatal(err)
	}
	next, _ := bt.engine()
	loadThree(t, bt)
	through(t, done)
	if now, _ := bt.engine(); now != next {
		t.Fatal("the old write replaced the next server's engine")
	}
	if kept := len(bt.ListTorrents()); kept != 3 {
		t.Fatalf("the old write left %d of the next server's 3 torrents", kept)
	}
}

// TestAnAddThatMeetsAStopLeavesNoDeadTorrent: an add takes the engine, and
// puts its torrent into the server's list once the engine has it. When a stop
// and a start came in between, the next server listed a torrent of the ended
// engine: the same film's next add got it, and no metadata ever came.
func TestAnAddThatMeetsAStopLeavesNoDeadTorrent(t *testing.T) {
	bt := offlineBTS(t, nil)
	for round := 0; round < 60; round++ {
		stop := make(chan struct{})
		var adds sync.WaitGroup
		for i := 0; i < 8; i++ {
			adds.Add(1)
			go func() {
				defer adds.Done()
				for {
					select {
					case <-stop:
						return
					default:
						_, _ = NewTorrent(randomSpec(), bt)
					}
				}
			}()
		}
		time.Sleep(2 * time.Millisecond)
		bt.Stop()
		if err := bt.Connect(); err != nil {
			t.Fatal(err)
		}
		close(stop)
		adds.Wait()
		client, _ := bt.engine()
		for hash, tor := range bt.ListTorrents() {
			if held, ok := client.Torrent(hash); !ok || held != tor.Torrent {
				t.Fatalf("round %d: the next server lists a torrent of the ended engine", round)
			}
		}
	}
}

// TestAStoppedEngineIsLetGo: the settings, the storage and the torrents of an
// ended engine stay in nobody's hands, so that its memory comes back.
func TestAStoppedEngineIsLetGo(t *testing.T) {
	bt := offlineBTS(t, nil)
	loadThree(t, bt)
	bt.Stop()
	client, stor := bt.engine()
	if client != nil || stor != nil || bt.config != nil || len(bt.ListTorrents()) != 0 {
		t.Fatalf("after a stop: engine %v, storage %v, config %v, %d torrents",
			client != nil, stor != nil, bt.config != nil, len(bt.ListTorrents()))
	}
	if _, err := NewTorrent(randomSpec(), bt); err == nil || !strings.Contains(err.Error(), "not connected") {
		t.Fatalf("an add after a stop: %v", err)
	}
}
