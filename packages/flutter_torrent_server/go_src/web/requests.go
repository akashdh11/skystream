package web

import (
	"net/http"
	"sync"
	"time"
)

// requests is the HTTP API's handler, and knows whether a request still runs in
// it. http.Server.Close cuts the connections and waits for nobody: a request
// went on beside the next server's start, and read the settings that it wrote.
type requests struct {
	http.Handler
	running sync.RWMutex // held for reading by each request
	over    bool
}

func (r *requests) ServeHTTP(w http.ResponseWriter, req *http.Request) {
	r.running.RLock()
	defer r.running.RUnlock()
	if r.over { // read before the server was closed, begun after
		w.WriteHeader(http.StatusServiceUnavailable)
		return
	}
	r.Handler.ServeHTTP(w, req)
}

// end lets no request begin any more and waits for those that run, for as long
// as limit: the engine is stopped, so few have a reason to go on.
func (r *requests) end(limit time.Duration) bool {
	for until := time.Now().Add(limit); !r.running.TryLock(); time.Sleep(time.Millisecond) {
		if time.Now().After(until) {
			return false
		}
	}
	defer r.running.Unlock()
	r.over = true
	return true
}
