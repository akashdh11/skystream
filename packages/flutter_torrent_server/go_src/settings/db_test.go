package settings

import (
	"runtime/debug"
	"strings"
	"testing"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/metainfo"
)

// opened opens a database of the test's own, as a server's start does.
func opened(t *testing.T) {
	t.Helper()
	prev := Path
	Path = t.TempDir()
	if err := InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		CloseDB()
		Path = prev
	})
}

// TestWhatComesAfterTheCloseHarmsNothing: a request can still be at work when
// the server stops, and on a phone the next server runs in the same process. A
// change that came after the close panicked with the list of torrents locked,
// and every status and stream after that waited for good.
func TestWhatComesAfterTheCloseHarmsNothing(t *testing.T) {
	opened(t)
	film := &TorrentDB{TorrentSpec: &torrent.TorrentSpec{InfoHash: metainfo.Hash{1}}, Title: "film"}
	AddTorrent(film)
	CloseDB()
	for name, late := range map[string]func(){
		"a torrent saved":   func() { AddTorrent(film) },
		"a torrent removed": func() { RemTorrent(film.InfoHash) },
		"a file viewed":     func() { SetViewed(&Viewed{Hash: film.InfoHash.HexString(), FileIndex: 1}) },
		"the settings set":  func() { next := *Sets(); SetBTSets(&next) },
		"a second close":    CloseDB,
	} {
		func() {
			defer func() {
				if r := recover(); r != nil {
					t.Errorf("%s: %v", name, r)
				}
			}()
			late()
		}()
	}

	if err := InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	listed := make(chan int, 1)
	go func() { listed <- len(ListTorrent()) }()
	select {
	case n := <-listed:
		if n != 1 {
			t.Fatalf("the next server lists %d torrents, want the one saved before the stop", n)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("the next server's list of torrents is locked for good")
	}
}

// TestWhatWasReadOutlivesTheDatabase: a value was the database's own memory,
// which goes as it closes. Whoever still read it then, a stream that notes its
// file as viewed, ended the process: on a phone that is the app.
func TestWhatWasReadOutlivesTheDatabase(t *testing.T) {
	opened(t)
	// A list this long has pages of its own; a short one is copied by chance.
	want := `{"1":{}}` + strings.Repeat(" ", 64<<10)
	tdb.Set("Viewed", "film", []byte(want))
	value := tdb.Get("Viewed", "film")
	CloseDB()
	// For the test's sake a panic, which it can report.
	defer debug.SetPanicOnFault(debug.SetPanicOnFault(true))
	defer func() {
		if r := recover(); r != nil {
			t.Fatal("the value went with the database: ", r)
		}
	}()
	if string(value) != want {
		t.Fatalf("%d bytes were read, not the %d written", len(value), len(want))
	}
}
