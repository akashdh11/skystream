package utils

import (
	_ "embed"
	"encoding/base32"
	"io"
	"math/rand"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"server/log"
	"server/safego"
	"server/settings"

	"golang.org/x/time/rate"
)

// The trackers torrents get (settings' RetrackersMode): the list bundled with
// the server at once, replaced by ngosang's best-by-IP list when a fetch of it
// comes back, fetched in the background with a deadline and again every
// refreshEvery, and the app's own (SetDefTrackers) after either. An add never
// waits for the network: the fetch used to run inside the first add, with no
// deadline.

//go:embed trackers_best_ip.txt
var bundledText string

var bundledTrackers = parseTrackers(bundledText)

const (
	trackersURL  = "https://raw.githubusercontent.com/ngosang/trackerslist/master/trackers_best_ip.txt"
	fetchTimeout = 5 * time.Second
	refreshEvery = 12 * time.Hour
)

// source is where the list is fetched from, and with what.
type source struct {
	url    string
	client *http.Client
}

var trackerSource atomic.Pointer[source]

func init() {
	trackerSource.Store(&source{url: trackersURL, client: &http.Client{Timeout: fetchTimeout}})
}

var (
	trackersMu      sync.RWMutex
	defTrackers     []string
	fetchedTrackers []string
	fetchOnce       sync.Once
)

func SetDefTrackers(trackers []string) {
	trackersMu.Lock()
	defer trackersMu.Unlock()
	defTrackers = trackers
}

func setFetched(list []string) {
	trackersMu.Lock()
	defer trackersMu.Unlock()
	fetchedTrackers = list
}

func GetTrackerFromFile() []string {
	name := filepath.Join(settings.Path, "trackers.txt")
	buf, err := os.ReadFile(name)
	if err == nil {
		list := strings.Split(string(buf), "\n")
		var ret []string
		for _, l := range list {
			if strings.HasPrefix(l, "udp") || strings.HasPrefix(l, "http") {
				ret = append(ret, l)
			}
		}
		return ret
	}
	return nil
}

// GetDefTrackers is the fetched list, or the bundled one until a fetch comes
// back, then the app's own, each tracker once. It starts the fetching.
func GetDefTrackers() []string {
	fetchOnce.Do(func() {
		safego.Go("trackers: fetch", func() {
			for {
				fetchTrackers()
				time.Sleep(refreshEvery)
			}
		})
	})
	trackersMu.RLock()
	defer trackersMu.RUnlock()
	list := fetchedTrackers
	if len(list) == 0 {
		list = bundledTrackers
	}
	return dedup(append(append([]string(nil), list...), defTrackers...))
}

// fetchTrackers fetches the list once and, when it brings trackers, makes it
// the one in force. A failure keeps what is there.
func fetchTrackers() bool {
	src := trackerSource.Load()
	resp, err := src.client.Get(src.url)
	if err != nil {
		log.TLogln("trackers: fetch failed:", err)
		return false
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		log.TLogln("trackers: fetch answered", resp.StatusCode)
		return false
	}
	buf, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		log.TLogln("trackers: fetch failed:", err)
		return false
	}
	list := parseTrackers(string(buf))
	if len(list) == 0 {
		return false
	}
	setFetched(list)
	return true
}

// parseTrackers is text's non-empty lines, each tracker once.
func parseTrackers(text string) []string {
	var ret []string
	for _, s := range strings.Split(text, "\n") {
		if s = strings.TrimSpace(s); s != "" {
			ret = append(ret, s)
		}
	}
	return dedup(ret)
}

// dedup is list with each entry once, in its first place.
func dedup(list []string) []string {
	seen := make(map[string]bool, len(list))
	ret := list[:0:0]
	for _, s := range list {
		if !seen[s] {
			seen[s] = true
			ret = append(ret, s)
		}
	}
	return ret
}

func PeerIDRandom(peer string) string {
	randomBytes := make([]byte, 32)
	// math/rand's Read never returns an error; a peer ID needs no secrecy.
	_, _ = rand.Read(randomBytes)
	return peer + base32.StdEncoding.EncodeToString(randomBytes)[:20-len(peer)]
}

func Limit(i int) *rate.Limiter {
	l := rate.NewLimiter(rate.Inf, 0)
	if i > 0 {
		b := i
		if b < 16*1024 {
			b = 16 * 1024
		}
		l = rate.NewLimiter(rate.Limit(i), b)
	}
	return l
}
