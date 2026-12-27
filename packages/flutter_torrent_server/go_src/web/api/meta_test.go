package api

import (
	"net/http/httptest"
	"net/url"
	"sync"
	"testing"
	"time"

	"server/torr"
	"server/web/api/utils"
)

// renaming changes a torrent's title under its lock until stop closes, the
// way the settings and the add do while a player reads.
func renaming(tor *torr.Torrent) (stop func()) {
	done := make(chan struct{})
	var wg sync.WaitGroup
	wg.Add(1)
	go func() {
		defer wg.Done()
		for i := 0; ; i++ {
			select {
			case <-done:
				return
			default:
			}
			name := "film " + string(rune('a'+i%26))
			tor.Update(func(t *torr.Torrent) { t.Title = name })
		}
	}()
	return func() { close(done); wg.Wait() }
}

// Run with -race: the readers below take the torrent's metadata while
// another goroutine renames it.
func TestThePlayersReadsOfATorrentsTitleTakeItsLock(t *testing.T) {
	offlineEngine(t)
	t.Cleanup(torr.SetInfoTimeoutForTest(200 * time.Millisecond))
	link := nobodysMagnet()
	spec, err := utils.ParseLink(link)
	if err != nil {
		t.Fatal(err)
	}
	tor, err := torr.AddTorrent(spec, "film", "", "")
	if err != nil {
		t.Fatal(err)
	}
	stop := renaming(tor)
	defer stop()

	for i := 0; i < 3; i++ {
		req := httptest.NewRequest("GET", "/play?link="+url.QueryEscape(link)+"&index=1&m3u", nil)
		serve(t, "GET", "/play", streamNoAuth, req, 2*time.Second)
		serve(t, "GET", "/playlistall/all.m3u", allPlayList,
			httptest.NewRequest("GET", "/playlistall/all.m3u", nil), 2*time.Second)
	}
}
