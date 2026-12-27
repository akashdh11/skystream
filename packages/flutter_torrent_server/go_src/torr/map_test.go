package torr

import (
	"crypto/rand"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/metainfo"

	"server/settings"
)

// offlineBTS is a BTServer whose engine opens no socket to the world: TCP,
// uTP, DHT, UPnP, PEX and tracker injection off, the public IP given. change
// adjusts the settings first (the race smoke turns TCP on, on loopback).
func offlineBTS(t *testing.T, change func(*settings.BTSets)) *BTServer {
	t.Helper()
	prevPath, prevIP := settings.Path, settings.PubIPv4
	settings.Path = t.TempDir()
	if err := settings.InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	settings.PubIPv4 = "203.0.113.9" // TEST-NET-3: skips the public-IP lookup
	next := *settings.Sets()
	next.DisableTCP, next.DisableUTP, next.DisableDHT, next.DisableUPNP, next.DisablePEX = true, true, true, true, true
	next.RetrackersMode = 2
	if change != nil {
		change(&next)
	}
	settings.SetBTSets(&next)
	bt := NewBTS()
	if err := bt.Connect(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		bt.Disconnect()
		settings.CloseDB()
		settings.Path, settings.PubIPv4 = prevPath, prevIP
	})
	return bt
}

func randomSpec() *torrent.TorrentSpec {
	var h metainfo.Hash
	_, _ = rand.Read(h[:])
	return &torrent.TorrentSpec{InfoHash: h}
}

// TestTorrentMapUnderConcurrentUse: the torrent map as the HTTP handlers use
// it (a lookup per /stream, a list per /torrents) while adds write it and
// expiries delete from it. Unguarded, a read during a write is a fatal error
// of the Go runtime, which on Android and iOS ends the app.
func TestTorrentMapUnderConcurrentUse(t *testing.T) {
	bt := offlineBTS(t, nil)
	deadline := time.Now().Add(3 * time.Second)
	stop := make(chan struct{})
	var reads, lists atomic.Int64
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		for {
			select {
			case <-stop:
				return
			default:
				bt.GetTorrent(randomSpec().InfoHash)
				reads.Add(1)
			}
		}
	}()
	go func() {
		defer wg.Done()
		for {
			select {
			case <-stop:
				return
			default:
				_ = bt.ListTorrents()
				lists.Add(1)
			}
		}
	}()
	adds := 0
	for time.Now().Before(deadline) {
		tor, err := NewTorrent(randomSpec(), bt)
		if err != nil {
			close(stop)
			wg.Wait()
			t.Fatal(err)
		}
		tor.Close()
		adds++
	}
	close(stop)
	wg.Wait()
	if adds == 0 || reads.Load() == 0 || lists.Load() == 0 {
		t.Fatalf("adds and closes %d, lookups %d, lists %d: each must have run", adds, reads.Load(), lists.Load())
	}
}
