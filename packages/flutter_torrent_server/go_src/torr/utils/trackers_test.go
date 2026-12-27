package utils

import (
	"io"
	"net/http"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

// roundTrip is an http.RoundTripper made of a function.
type roundTrip func(*http.Request) (*http.Response, error)

func (f roundTrip) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

// useSource points the fetch at transport, and puts the default back after.
func useSource(t *testing.T, transport http.RoundTripper) {
	t.Helper()
	prev := trackerSource.Load()
	trackerSource.Store(&source{url: "https://trackers.test/best.txt",
		client: &http.Client{Transport: transport, Timeout: fetchTimeout}})
	t.Cleanup(func() {
		trackerSource.Store(prev)
		setFetched(nil)
	})
}

func TestTheBundledTrackersAreThereBeforeAnyFetch(t *testing.T) {
	// A source that never answers: the list must not wait for it.
	useSource(t, roundTrip(func(r *http.Request) (*http.Response, error) {
		<-r.Context().Done()
		return nil, r.Context().Err()
	}))
	began := time.Now()
	list := GetDefTrackers()
	if took := time.Since(began); took > 100*time.Millisecond {
		t.Fatalf("GetDefTrackers took %v", took)
	}
	if len(list) < 20 {
		t.Fatalf("%d trackers before any fetch, want the 20 bundled", len(list))
	}
	for _, tr := range list {
		if !strings.HasPrefix(tr, "udp://") && !strings.HasPrefix(tr, "http") {
			t.Fatalf("not a tracker: %q", tr)
		}
	}
}

func TestAFailedFetchKeepsTheBundledList(t *testing.T) {
	useSource(t, roundTrip(func(r *http.Request) (*http.Response, error) {
		return &http.Response{StatusCode: 500, Body: io.NopCloser(strings.NewReader("down")), Request: r}, nil
	}))
	if fetchTrackers() {
		t.Fatal("a 500 counted as a fetch")
	}
	if got, want := len(GetDefTrackers()), len(bundledTrackers); got < want {
		t.Fatalf("%d trackers after a failed fetch, want the %d bundled", got, want)
	}
}

// closeWatch is a body that notes its Close.
type closeWatch struct {
	io.Reader
	closed *atomic.Bool
}

func (c closeWatch) Close() error { c.closed.Store(true); return nil }

func TestTheFetchClosesItsBody(t *testing.T) {
	var closed atomic.Bool
	useSource(t, roundTrip(func(r *http.Request) (*http.Response, error) {
		body := "udp://tracker.one.test:1337/announce\n\nudp://tracker.two.test:6969/announce\n" +
			"udp://tracker.one.test:1337/announce\n"
		return &http.Response{StatusCode: 200, Body: closeWatch{strings.NewReader(body), &closed}, Request: r}, nil
	}))
	if !fetchTrackers() {
		t.Fatal("the fetch failed")
	}
	if !closed.Load() {
		t.Fatal("the fetch left its body open")
	}
	got := GetDefTrackers()
	if len(got) != 2 || got[0] != "udp://tracker.one.test:1337/announce" {
		t.Fatalf("the fetched list, deduplicated: %q", got)
	}
}
