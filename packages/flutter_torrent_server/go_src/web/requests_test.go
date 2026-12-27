package web

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

// TestAStopWaitsForTheRequestsThatRun: what a request reads may be written as
// soon as its server has stopped (the race detector looks on).
func TestAStopWaitsForTheRequestsThatRun(t *testing.T) {
	setting, read := "old", ""
	begun := make(chan struct{})
	all := &requests{Handler: http.HandlerFunc(func(http.ResponseWriter, *http.Request) {
		close(begun)
		time.Sleep(50 * time.Millisecond)
		read = setting
	})}
	srv := httptest.NewUnstartedServer(all)
	srv.Start()
	go func() {
		if r, err := http.Get(srv.URL); err == nil {
			r.Body.Close()
		}
	}()
	<-begun
	httpServer, running = srv.Config, all
	Stop()
	setting = "new"
	if read != "old" {
		t.Fatalf("the request read %q", read)
	}

	late := httptest.NewRecorder()
	all.ServeHTTP(late, httptest.NewRequest("GET", "/", nil))
	if late.Code != http.StatusServiceUnavailable {
		t.Fatalf("a request that came late got %d", late.Code)
	}
}

// TestTheEndGivesUpOnARequestThatStays: a stop never hangs on one.
func TestTheEndGivesUpOnARequestThatStays(t *testing.T) {
	begun, leave := make(chan struct{}), make(chan struct{})
	all := &requests{Handler: http.HandlerFunc(func(http.ResponseWriter, *http.Request) {
		close(begun)
		<-leave
	})}
	go all.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest("GET", "/", nil))
	<-begun
	began := time.Now()
	if all.end(30 * time.Millisecond) {
		t.Fatal("it says that no request runs")
	}
	if took := time.Since(began); took > 5*time.Second {
		t.Fatalf("it took %v", took)
	}
	close(leave)
}
