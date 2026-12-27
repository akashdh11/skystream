package torrServer

import (
	"bytes"
	"log"
	"net/http"
	"strconv"
	"sync"
	"testing"
	"time"

	enginelog "github.com/anacrolix/log"

	"server/settings"
)

// offline readies dir with an engine that reaches nothing outside: no TCP,
// uTP, DHT, UPnP, PEX or tracker injection, the public IP given.
func offline(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	prevIP := settings.PubIPv4
	settings.Path = dir
	if err := settings.InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	next := *settings.Sets()
	next.DisableTCP, next.DisableUTP, next.DisableDHT, next.DisableUPNP, next.DisablePEX = true, true, true, true, true
	next.RetrackersMode = 2
	settings.SetBTSets(&next)
	settings.CloseDB()
	settings.PubIPv4 = "203.0.113.9"
	t.Cleanup(func() {
		StopTorrentServer()
		settings.PubIPv4 = prevIP
	})
	return dir
}

func echoes(port int) bool {
	r, err := (&http.Client{Timeout: time.Second}).Get("http://127.0.0.1:" + strconv.Itoa(port) + "/echo")
	if err != nil {
		return false
	}
	r.Body.Close()
	return r.StatusCode == 200
}

func TestStartTorrentServerReturnsItsPort(t *testing.T) {
	dir := offline(t)
	port, err := StartTorrentServer(dir, "tok")
	if err != nil || port <= 0 || !echoes(port) {
		t.Fatalf("StartTorrentServer: %d, %v", port, err)
	}
	if Port() != port {
		t.Fatalf("Port() = %d, want %d", Port(), port)
	}
}

// What somebody watches must not stand in the system's log.
func TestNothingIsLoggedFromTheStartOn(t *testing.T) {
	dir := offline(t)
	var said bytes.Buffer
	log.SetOutput(&said)
	enginelog.Default.SetHandlers(enginelog.StreamHandler{W: &said, Fmt: enginelog.LineFormatter})
	// As in a new process, whose first start this is.
	quiet = sync.Once{}
	if _, err := StartTorrentServer(dir, "tok"); err != nil {
		t.Fatal(err)
	}
	log.Println("add torrent magnet:?xt=urn:btih:0")
	enginelog.Default.WithNames("client").Levelf(enginelog.Error, "a torrent's name")
	StopTorrentServer()
	if said.Len() > 0 {
		t.Fatalf("logged: %s", said.String())
	}
}

func TestASecondStartTorrentServerReturnsTheRunningPort(t *testing.T) {
	dir := offline(t)
	first, err := StartTorrentServer(dir, "tok-1")
	if err != nil {
		t.Fatal(err)
	}
	second, err := StartTorrentServer(dir, "tok-2")
	if err != nil || second != first {
		t.Fatalf("a second start: %d, %v; want %d", second, err, first)
	}
}

// TestAShutdownEndsTheServerAlone: /shutdown on its port stops TorrServer, not
// the process, and the next start begins a new one.
func TestAShutdownEndsTheServerAlone(t *testing.T) {
	dir := offline(t)
	first, err := StartTorrentServer(dir, "tok-1")
	if err != nil {
		t.Fatal(err)
	}
	call(t, "GET", first, "/shutdown", "tok-1", "")
	for deadline := time.Now().Add(5 * time.Second); Port() != 0 || echoes(first); time.Sleep(20 * time.Millisecond) {
		if time.Now().After(deadline) {
			t.Fatalf("5 s after /shutdown Port() is %d, and the old port answers: %v", Port(), echoes(first))
		}
	}
	again, err := StartTorrentServer(dir, "tok-2")
	if err != nil || again <= 0 || !echoes(again) {
		t.Fatalf("the start after /shutdown: %d, %v", again, err)
	}
}
