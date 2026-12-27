package api

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"

	sets "server/settings"
	"server/torr"
)

// offlineEngine connects the server's engine with nothing to reach: TCP, uTP,
// DHT, UPnP, PEX and tracker injection off, the public IP given.
func offlineEngine(t *testing.T) {
	t.Helper()
	prevPath, prevIP := sets.Path, sets.PubIPv4
	sets.Path = t.TempDir()
	if err := sets.InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	sets.PubIPv4 = "203.0.113.9" // TEST-NET-3: skips the public-IP lookup
	next := *sets.Sets()
	next.DisableTCP, next.DisableUTP, next.DisableDHT, next.DisableUPNP, next.DisablePEX = true, true, true, true, true
	next.RetrackersMode = 2
	sets.SetBTSets(&next)
	bt := torr.NewBTS()
	if err := bt.Connect(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		bt.Disconnect()
		sets.CloseDB()
		sets.Path, sets.PubIPv4 = prevPath, prevIP
	})
}

// nobodysMagnet is a magnet link for a torrent no peer has.
func nobodysMagnet() string {
	b := make([]byte, 20)
	_, _ = rand.Read(b)
	return "magnet:?xt=urn:btih:" + hex.EncodeToString(b)
}

// serve runs req through route on handler, and reports the status it
// answered and when, or -1 if it had not returned by wait.
func serve(t *testing.T, method, route string, handler gin.HandlerFunc, req *http.Request,
	wait time.Duration) (int, time.Duration) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Handle(method, route, handler)
	w := httptest.NewRecorder()
	began := time.Now()
	done := make(chan struct{})
	go func() { r.ServeHTTP(w, req); close(done) }()
	select {
	case <-done:
		return w.Code, time.Since(began)
	case <-time.After(wait):
		return -1, time.Since(began)
	}
}

func addRequest(ctx context.Context) *http.Request {
	body := `{"action":"add","link":"` + nobodysMagnet() + `"}`
	req := httptest.NewRequest("POST", "/torrents", strings.NewReader(body)).WithContext(ctx)
	req.Header.Set("Content-Type", "application/json")
	return req
}

func TestAnAddWhoseMetadataNeverComesAnswers504(t *testing.T) {
	offlineEngine(t)
	t.Cleanup(torr.SetInfoTimeoutForTest(300 * time.Millisecond))
	code, took := serve(t, "POST", "/torrents", torrents, addRequest(context.Background()), 3*time.Second)
	if code != http.StatusGatewayTimeout {
		t.Fatalf("answered %d after %v, want 504 once the metadata timed out (300 ms)", code, took)
	}
}

func TestAnAddTheCallerGaveUpOnReturns(t *testing.T) {
	offlineEngine(t)
	ctx, cancel := context.WithCancel(context.Background())
	time.AfterFunc(200*time.Millisecond, cancel)
	code, took := serve(t, "POST", "/torrents", torrents, addRequest(ctx), 3*time.Second)
	if code == -1 || took > 1200*time.Millisecond {
		t.Fatalf("the handler ran %v; its caller left at 200 ms", took)
	}
}

func TestAStreamWhoseCallerLeftReturns(t *testing.T) {
	offlineEngine(t)
	ctx, cancel := context.WithCancel(context.Background())
	time.AfterFunc(200*time.Millisecond, cancel)
	req := httptest.NewRequest("GET", "/stream?link="+nobodysMagnet()+"&index=1&play", nil).WithContext(ctx)
	code, took := serve(t, "GET", "/stream", stream, req, 3*time.Second)
	if code == -1 || took > 1200*time.Millisecond {
		t.Fatalf("the stream ran %v; its caller left at 200 ms", took)
	}
}
