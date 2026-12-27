package server

import (
	"bytes"
	"encoding/json"
	"go/ast"
	"go/parser"
	"go/token"
	"io/fs"
	"math"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strconv"
	"strings"
	"testing"
	"time"

	"server/settings"
)

// offline seeds dir with an engine that opens no peer socket and makes no
// network call (as web's withOfflineEngine), so Start needs nothing outside.
func offline(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	prevIP := settings.PubIPv4
	settings.Path = dir
	if err := settings.InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	s := settings.Sets()
	s.DisableTCP, s.DisableUTP, s.DisableDHT, s.DisableUPNP, s.DisablePEX = true, true, true, true, true
	s.RetrackersMode = 2
	settings.SetBTSets(s)
	settings.CloseDB()
	settings.PubIPv4 = "203.0.113.9" // TEST-NET-3: skips the public-IP lookup
	t.Cleanup(func() {
		Stop()
		settings.PubIPv4 = prevIP
	})
	return dir
}

// taken holds a loopback port, as another app's TorrServer holds 8090.
func taken(t *testing.T) string {
	t.Helper()
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { l.Close() })
	return strconv.Itoa(l.Addr().(*net.TCPAddr).Port)
}

func echoes(host string, port int) bool {
	c := http.Client{Timeout: time.Second}
	r, err := c.Get("http://" + net.JoinHostPort(host, strconv.Itoa(port)) + "/echo")
	if err != nil {
		return false
	}
	r.Body.Close()
	return r.StatusCode == 200
}

func settingsRead(port int, token string) int {
	req, _ := http.NewRequest("POST", "http://127.0.0.1:"+strconv.Itoa(port)+"/settings",
		bytes.NewBufferString(`{"action":"get"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-TorrServer-Token", token)
	r, err := (&http.Client{Timeout: 3 * time.Second}).Do(req)
	if err != nil {
		return -1
	}
	r.Body.Close()
	return r.StatusCode
}

func TestStartMovesOffATakenPort(t *testing.T) {
	dir := offline(t)
	busy := taken(t)
	port, err := Start(dir, busy, "tok", false, false, true)
	if err != nil {
		t.Fatalf("Start on a taken port: %v", err)
	}
	if strconv.Itoa(port) == busy || port <= 0 {
		t.Fatalf("Start returned %d with %s taken", port, busy)
	}
	if !echoes("127.0.0.1", port) {
		t.Fatalf("no /echo on the port Start returned (%d)", port)
	}
	if Port() != port {
		t.Fatalf("Port() = %d, want %d", Port(), port)
	}
}

func TestStartWithoutFallbackReportsATakenPort(t *testing.T) {
	dir := offline(t)
	busy := taken(t)
	if port, err := Start(dir, busy, "tok", false, false, false); err == nil {
		t.Fatalf("Start on a taken port without fallback answered %d, want an error", port)
	}
	// Still here: the process was not ended. And the next start can begin.
	port, err := Start(dir, "0", "tok", false, false, false)
	if err != nil || !echoes("127.0.0.1", port) {
		t.Fatalf("a start after the failed one: %d, %v", port, err)
	}
}

func TestASecondStartInTheProcessReturnsTheRunningServer(t *testing.T) {
	dir := offline(t)
	first, err := Start(dir, "0", "token-one", false, false, true)
	if err != nil {
		t.Fatal(err)
	}
	began := time.Now()
	second, err := Start(dir, "", "token-two", false, false, true)
	took := time.Since(began)
	if err != nil || second != first {
		t.Fatalf("second Start: %d, %v; want %d, nil", second, err, first)
	}
	if took > 500*time.Millisecond {
		t.Fatalf("second Start took %v", took)
	}
	if got := settingsRead(first, "token-two"); got != 200 {
		t.Fatalf("the new engine's token: %d, want 200", got)
	}
	if got := settingsRead(first, "token-one"); got != 401 {
		t.Fatalf("the gone engine's token: %d, want 401", got)
	}
}

func TestStartReportsADatabaseItCannotOpen(t *testing.T) {
	offline(t)
	file := filepath.Join(t.TempDir(), "not-a-dir")
	if err := os.WriteFile(file, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	if port, err := Start(filepath.Join(file, "db"), "0", "tok", false, false, true); err == nil {
		t.Fatalf("Start with an unusable database answered %d, want an error", port)
	}
}

// TestStartBindsLoopbackOnly: the server answers on 127.0.0.1 and not on this
// machine's LAN address. The shipped server once bound ":port", which put the
// torrent API on the cafe, hotel or office Wi-Fi for anyone who scanned it.
func TestStartBindsLoopbackOnly(t *testing.T) {
	dir := offline(t)
	port, err := Start(dir, "0", "tok", false, false, true)
	if err != nil {
		t.Fatal(err)
	}
	if !echoes("127.0.0.1", port) {
		t.Fatalf("no /echo on 127.0.0.1:%d", port)
	}
	lan := firstNonLoopbackIPv4()
	if lan == "" {
		t.Skip("host has no non-loopback IPv4 address")
	}
	if c, err := net.DialTimeout("tcp", net.JoinHostPort(lan, strconv.Itoa(port)), time.Second); err == nil {
		c.Close()
		t.Fatalf("the server answered on %s:%d: anyone on this network can reach the torrent API", lan, port)
	}
}

func firstNonLoopbackIPv4() string {
	addrs, err := net.InterfaceAddrs()
	if err != nil {
		return ""
	}
	for _, a := range addrs {
		n, ok := a.(*net.IPNet)
		if !ok {
			continue
		}
		ip := n.IP.To4()
		if ip == nil || ip.IsLoopback() || ip.IsLinkLocalUnicast() {
			continue
		}
		return ip.String()
	}
	return ""
}

// memoryLimit is Go's soft memory limit now, in MiB; none is noLimit.
func memoryLimit() int64 { return debug.SetMemoryLimit(-1) >> 20 }

const noLimit = math.MaxInt64 >> 20

// writeSettings has the server on port write its settings with change made.
func writeSettings(t *testing.T, port int, change func(*settings.BTSets)) {
	t.Helper()
	next := *settings.Sets()
	change(&next)
	body, _ := json.Marshal(map[string]any{"action": "set", "sets": next})
	req, _ := http.NewRequest("POST", "http://127.0.0.1:"+strconv.Itoa(port)+"/settings", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-TorrServer-Token", "tok")
	r, err := (&http.Client{Timeout: 30 * time.Second}).Do(req)
	if err != nil || r.StatusCode != 200 {
		t.Fatalf("the settings write: %v, %v", r, err)
	}
	r.Body.Close()
}

// TestTheServerBoundsTheMemoryOfItsProcess: by its cache's size and 128 MiB,
// from its start to its stop, through every write that changes the size. The
// heap grew to twice what was alive before it was collected: a full cache, once
// more (PF-05).
func TestTheServerBoundsTheMemoryOfItsProcess(t *testing.T) {
	dir := offline(t)
	want := func(when string, mib int64) {
		t.Helper()
		if got := memoryLimit(); got != mib {
			t.Errorf("%s: the limit is %d MiB, want %d", when, got, mib)
		}
	}
	want("before a start", noLimit)
	port, err := Start(dir, "0", "tok", false, false, true)
	if err != nil {
		t.Fatal(err)
	}
	want("after a start", 64+128)
	writeSettings(t, port, func(s *settings.BTSets) { s.CacheSize = 100 << 20 })
	want("after a write of the cache's size", 100+128)
	writeSettings(t, port, func(s *settings.BTSets) { s.CacheSize, s.ConnectionsLimit = 32<<20, s.ConnectionsLimit+1 })
	want("after a write that rebuilds the engine", 32+128)
	Stop()
	want("after a stop", noLimit)

	// The size is the server's own from now on, and so is the limit.
	if _, err := Start(dir, "0", "tok", false, false, true); err != nil {
		t.Fatal(err)
	}
	want("after the next start", 32+128)
}

// TestAStartThatFailsLeavesNoMemoryLimit: nobody would lift it.
func TestAStartThatFailsLeavesNoMemoryLimit(t *testing.T) {
	for name, start := range map[string]func(t *testing.T, dir string) error{
		"a taken port": func(t *testing.T, dir string) error {
			_, err := Start(dir, taken(t), "tok", false, false, false)
			return err
		},
		"no database": func(t *testing.T, dir string) error {
			file := filepath.Join(dir, "a-file")
			if err := os.WriteFile(file, nil, 0o600); err != nil {
				t.Fatal(err)
			}
			_, err := Start(file, "0", "tok", false, false, true)
			return err
		},
		"an engine that can't listen": func(t *testing.T, dir string) error {
			prev := settings.TorAddr
			settings.TorAddr = "127.0.0.1:" + taken(t)
			t.Cleanup(func() { settings.TorAddr = prev })
			settings.Path = dir
			if err := settings.InitSets(false, false); err != nil {
				t.Fatal(err)
			}
			next := *settings.Sets()
			next.DisableTCP = false
			settings.SetBTSets(&next)
			settings.CloseDB()
			_, err := Start(dir, "0", "tok", false, false, true)
			return err
		},
	} {
		t.Run(name, func(t *testing.T) {
			if err := start(t, offline(t)); err == nil {
				t.Fatal("it started")
			}
			if got := memoryLimit(); got != noLimit {
				t.Fatalf("a limit of %d MiB is left", got)
			}
		})
	}
}

// TestAStopHandsTheMemoryBack: what the server freed goes back to the system
// before Stop returns, not with some later collection.
func TestAStopHandsTheMemoryBack(t *testing.T) {
	dir := offline(t)
	if _, err := Start(dir, "0", "tok", false, false, true); err != nil {
		t.Fatal(err)
	}
	garbage := make([]byte, 96<<20)
	for i := range garbage {
		garbage[i] = 1
	}
	garbage = nil
	Stop()
	var m runtime.MemStats
	runtime.ReadMemStats(&m)
	if kept := (m.HeapIdle - m.HeapReleased) >> 20; kept > 8 {
		t.Fatalf("%d MiB of free memory is still the process's", kept)
	}
}

// TestTheModuleNeverEndsTheProcess: on Android and iOS this module runs inside
// the app, so an os.Exit, a log.Fatal or a panic in it ends the app. Only the
// desktop executable's main (cmd/), its own process, may exit.
func TestTheModuleNeverEndsTheProcess(t *testing.T) {
	var found []string
	err := filepath.WalkDir(".", func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			switch path {
			case "vendor", "cmd", "mobile", "zz_harness":
				return filepath.SkipDir
			}
			return nil
		}
		if !strings.HasSuffix(path, ".go") || strings.HasSuffix(path, "_test.go") {
			return nil
		}
		fset := token.NewFileSet()
		file, err := parser.ParseFile(fset, path, nil, 0)
		if err != nil {
			return err
		}
		ast.Inspect(file, func(n ast.Node) bool {
			call, ok := n.(*ast.CallExpr)
			if !ok {
				return true
			}
			switch fn := call.Fun.(type) {
			case *ast.Ident:
				if fn.Name == "panic" {
					found = append(found, fset.Position(call.Pos()).String()+" panic")
				}
			case *ast.SelectorExpr:
				if pkg, ok := fn.X.(*ast.Ident); ok {
					name := pkg.Name + "." + fn.Sel.Name
					if name == "os.Exit" || (pkg.Name == "log" && strings.HasPrefix(fn.Sel.Name, "Fatal")) {
						found = append(found, fset.Position(call.Pos()).String()+" "+name)
					}
				}
			}
			return true
		})
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	if len(found) > 0 {
		t.Fatalf("calls that end the process:\n%s", strings.Join(found, "\n"))
	}
}
