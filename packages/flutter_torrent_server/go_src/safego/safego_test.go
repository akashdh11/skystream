package safego

import (
	"bytes"
	"log"
	"os"
	"strings"
	"sync"
	"testing"
	"time"
)

// lockedBuffer is a log output the test can read while goroutines write.
type lockedBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *lockedBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *lockedBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

func TestSafeGoRecoversAPanic(t *testing.T) {
	out := &lockedBuffer{}
	log.SetOutput(out)
	t.Cleanup(func() { log.SetOutput(os.Stderr) })

	done := make(chan struct{})
	Go("reader cleanup", func() {
		defer close(done)
		var m map[string]int
		m["x"] = 1 // a nil map write panics
	})
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("the goroutine never ran")
	}
	// Still here: the process survived. The log names the goroutine and the panic.
	deadline := time.Now().Add(2 * time.Second)
	for !strings.Contains(out.String(), "safego: reader cleanup: assignment to entry in nil map") {
		if time.Now().After(deadline) {
			t.Fatalf("no log line naming the goroutine and its panic; got %q", out.String())
		}
		time.Sleep(10 * time.Millisecond)
	}
	if !strings.Contains(out.String(), "safego_test.go") {
		t.Fatalf("the log line carries no stack: %q", out.String())
	}
}

func TestSafeGoRunsTheFunction(t *testing.T) {
	ran := make(chan string, 1)
	Go("plain", func() { ran <- "yes" })
	select {
	case got := <-ran:
		if got != "yes" {
			t.Fatal(got)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("the goroutine never ran")
	}
}
