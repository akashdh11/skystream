package main

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"

	"server/settings"
)

// bin is this command, built once for all the tests.
var bin string

func TestMain(m *testing.M) {
	dir, err := os.MkdirTemp("", "torrserver-cmd")
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	bin = filepath.Join(dir, "TorrServer")
	code := 1
	if out, err := exec.Command("go", "build", "-o", bin, ".").CombinedOutput(); err != nil {
		fmt.Fprintf(os.Stderr, "build: %v\n%s", err, out)
	} else {
		code = m.Run()
	}
	os.RemoveAll(dir)
	os.Exit(code)
}

// lineLimit is how long a test waits for the command's first line: TorrServer
// waits up to 5 s for its database and 3 s for its public address, and the
// machine may be busy.
const lineLimit = time.Minute

// started is this command as a test runs it, with its ends of its pipes and
// what it has logged so far.
type started struct {
	*exec.Cmd
	port           int
	stdin          io.WriteCloser
	stdout, stderr io.ReadCloser
	log            *logText
}

// logText is a log that one goroutine writes while another reads it.
type logText struct {
	mu   sync.Mutex
	text strings.Builder
}

func (l *logText) Write(p []byte) (int, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.text.Write(p)
}

func (l *logText) String() string {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.text.String()
}

// start runs bin, this command, with args and the token "app-token" in its
// environment, and reads the port from its first line, "<word> <port>".
func start(t *testing.T, bin, word string, args ...string) started {
	t.Helper()
	cmd := exec.Command(bin, args...)
	cmd.Env = append(cmd.Environ(), "TORRSERVER_AUTH_TOKEN=app-token")
	stdin, _ := cmd.StdinPipe()
	stdout, _ := cmd.StdoutPipe()
	stderr, _ := cmd.StderrPipe()
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		cmd.Process.Kill()
		cmd.Wait()
	})
	line := make(chan string, 1)
	go func() {
		sc := bufio.NewScanner(stdout)
		sc.Scan()
		line <- sc.Text()
		io.Copy(io.Discard, stdout)
	}()
	s := started{cmd, 0, stdin, stdout, stderr, &logText{}}
	logged := make(chan struct{})
	go func() {
		io.Copy(s.log, stderr)
		close(logged)
	}()
	first := "none in " + lineLimit.String()
	select {
	case first = <-line:
		if m := regexp.MustCompile(`^` + word + ` (\d+)$`).FindStringSubmatch(first); m != nil {
			s.port, _ = strconv.Atoi(m[1])
			return s
		}
	case <-time.After(lineLimit):
	}
	cmd.Process.Kill()
	<-logged
	t.Fatalf("the first line %q, want %s <port>; its log:\n%s", first, word, s.log)
	return s
}

func echoes(port int) bool {
	r, err := (&http.Client{Timeout: time.Second}).Get("http://127.0.0.1:" + strconv.Itoa(port) + "/echo")
	if err != nil {
		return false
	}
	r.Body.Close()
	return r.StatusCode == 200
}

// offline readies a folder whose settings, but for changes, open no peer socket
// and look for no peers, so that a test's TorrServer keeps to itself.
func offline(t *testing.T, changes ...func(*settings.BTSets)) string {
	t.Helper()
	settings.Path = t.TempDir()
	if err := settings.InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	defer settings.CloseDB()
	s := *settings.Sets()
	s.DisableTCP, s.DisableUTP, s.DisableDHT, s.DisableUPNP, s.DisablePEX = true, true, true, true, true
	s.RetrackersMode = 2
	for _, change := range changes {
		change(&s)
	}
	settings.SetBTSets(&s)
	return settings.Path
}

// app starts this command in -app mode in dir.
func app(t *testing.T, dir string) started {
	t.Helper()
	return start(t, bin, "TORRSERVER", "-app", "-d", dir)
}

// endLimit is how long the command may take to end by itself.
const endLimit = 5 * time.Second

// waitEnd waits for s to end by itself and returns what became of it: nil is
// an end of its own, with status 0.
func waitEnd(t *testing.T, s started) error {
	t.Helper()
	done := make(chan error, 1)
	go func() { done <- s.Wait() }()
	select {
	case err := <-done:
		return err
	case <-time.After(endLimit):
		t.Fatalf("it still runs %v later", endLimit)
	}
	return nil
}

func settingsRead(t *testing.T, port int, token string) int {
	t.Helper()
	req, _ := http.NewRequest("POST", "http://127.0.0.1:"+strconv.Itoa(port)+"/settings",
		strings.NewReader(`{"action":"get"}`))
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("X-TorrServer-Token", token)
	}
	resp, err := (&http.Client{Timeout: 30 * time.Second}).Do(req)
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	return resp.StatusCode
}

// TestAppModeAnswersOnThePortItPrints: the first request after the line is
// answered, and only the token from the environment opens what is the app's.
func TestAppModeAnswersOnThePortItPrints(t *testing.T) {
	s := app(t, offline(t))
	resp, err := (&http.Client{Timeout: 30 * time.Second}).Get("http://127.0.0.1:" + strconv.Itoa(s.port) + "/echo")
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("/echo right after the line: %v, %v", resp, err)
	}
	resp.Body.Close()
	for token, want := range map[string]int{"": 401, "another-token": 401, "app-token": 200} {
		if got := settingsRead(t, s.port, token); got != want {
			t.Errorf("/settings with the token %q: %d, want %d", token, got, want)
		}
	}
}

// otherAddresses is every address of this machine but 127.0.0.1.
func otherAddresses(t *testing.T) []string {
	t.Helper()
	ifaces, err := net.Interfaces()
	if err != nil {
		t.Fatal(err)
	}
	var hosts []string
	for _, iface := range ifaces {
		addrs, _ := iface.Addrs()
		for _, a := range addrs {
			n, ok := a.(*net.IPNet)
			if !ok || iface.Flags&net.FlagUp == 0 || n.IP.Equal(net.IPv4(127, 0, 0, 1)) {
				continue
			}
			host := n.IP.String()
			if n.IP.To4() == nil && n.IP.IsLinkLocalUnicast() {
				host += "%" + iface.Name
			}
			hosts = append(hosts, host)
		}
	}
	return hosts
}

// TestAppModeListensOnLoopbackAlone: nothing off this machine, and nothing
// that asks for one of its other addresses, reaches the torrent API.
func TestAppModeListensOnLoopbackAlone(t *testing.T) {
	hosts := otherAddresses(t)
	if len(hosts) == 0 {
		t.Skip("this machine has no address but 127.0.0.1")
	}
	s := app(t, offline(t))
	if !echoes(s.port) {
		t.Fatalf("no /echo on 127.0.0.1:%d", s.port)
	}
	for _, host := range hosts {
		c, err := net.DialTimeout("tcp", net.JoinHostPort(host, strconv.Itoa(s.port)), time.Second)
		if err == nil {
			c.Close()
			t.Errorf("it listens on %s too", host)
		}
	}
}

func TestAppModeEndsWhenStdinCloses(t *testing.T) {
	s := app(t, offline(t))
	s.stdin.Close()
	if err := waitEnd(t, s); err != nil {
		t.Fatalf("it ended with %v", err)
	}
}

// TestAppModeStopsAndEndsOnASignal: on SIGTERM, and on what Ctrl+C sends.
func TestAppModeStopsAndEndsOnASignal(t *testing.T) {
	for _, sig := range []syscall.Signal{syscall.SIGTERM, syscall.SIGINT} {
		t.Run(sig.String(), func(t *testing.T) {
			s := app(t, offline(t))
			if err := s.Process.Signal(sig); err != nil {
				t.Fatal(err)
			}
			// A process the signal itself ended says "signal: ...".
			if err := waitEnd(t, s); err != nil {
				t.Fatalf("it ended with %v", err)
			}
		})
	}
}

// stopsWhenTheAppCrashes: an app that crashes takes all its ends of the pipes
// with it, and a log line into a broken pipe must not end TorrServer, which
// listens on port, before it has stopped.
func stopsWhenTheAppCrashes(t *testing.T, s started, port int, token string) {
	t.Helper()
	s.stdout.Close()
	s.stderr.Close()
	// A line of its log while nobody reads any more: a settings write logs one.
	sets := *settings.Sets() // as offline saved them
	sets.CacheSize *= 2
	body, _ := json.Marshal(map[string]any{"action": "set", "sets": sets})
	req, _ := http.NewRequest("POST", "http://127.0.0.1:"+strconv.Itoa(port)+"/settings", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-TorrServer-Token", token)
	if resp, err := (&http.Client{Timeout: 30 * time.Second}).Do(req); err != nil || resp.StatusCode != 200 {
		t.Fatalf("a settings write with nobody reading its log: %v, %v", resp, err)
	}
	s.stdin.Close()
	if err := waitEnd(t, s); err != nil {
		t.Fatalf("it ended with %v", err)
	}
}

func TestAppModeStopsWhenTheAppCrashes(t *testing.T) {
	s := app(t, offline(t))
	stopsWhenTheAppCrashes(t, s, s.port, "app-token")
}

// TestAppModeEndsWithItsServer: /shutdown stops TorrServer, and nothing is
// left for the process to do.
func TestAppModeEndsWithItsServer(t *testing.T) {
	s := app(t, offline(t))
	req, _ := http.NewRequest("GET", "http://127.0.0.1:"+strconv.Itoa(s.port)+"/shutdown", nil)
	req.Header.Set("X-TorrServer-Token", "app-token")
	if resp, err := (&http.Client{Timeout: 30 * time.Second}).Do(req); err != nil || resp.StatusCode != 200 {
		t.Fatalf("/shutdown: %v, %v", resp, err)
	}
	if err := waitEnd(t, s); err != nil {
		t.Fatalf("it ended with %v", err)
	}
}

// TestAppModeSaysWhyAStartFailed: with a file where its folder should be, it
// prints no port, says why on stderr and exits with 1.
func TestAppModeSaysWhyAStartFailed(t *testing.T) {
	file := filepath.Join(t.TempDir(), "a-file")
	if err := os.WriteFile(file, nil, 0o600); err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(bin, "-app", "-d", file)
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	stdin, _ := cmd.StdinPipe() // held open: the app is there
	defer stdin.Close()
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { cmd.Process.Kill() })
	var exit *exec.ExitError
	if err := waitEnd(t, started{Cmd: cmd}); !errors.As(err, &exit) || exit.ExitCode() != 1 {
		t.Fatalf("it ended with %v, want exit status 1", err)
	}
	if stdout.Len() != 0 {
		t.Errorf("on stdout: %q", stdout.String())
	}
	if !strings.Contains(stderr.String(), "TorrServer did not start: cannot open ") {
		t.Errorf("on stderr: %q", stderr.String())
	}
}

func TestTwoAppModesRunBesideEachOther(t *testing.T) {
	a, b := app(t, offline(t)), app(t, offline(t))
	if a.port == b.port || !echoes(a.port) || !echoes(b.port) {
		t.Fatalf("ports %d and %d, answering %v and %v", a.port, b.port, echoes(a.port), echoes(b.port))
	}
	a.stdin.Close()
	if err := waitEnd(t, a); err != nil {
		t.Fatalf("the first ended with %v", err)
	}
	if !echoes(b.port) {
		t.Fatal("the second went with the first")
	}
}

// router stands in for the home's router: the protocols it maps a port for, and
// every port it was asked to map. A silent one never answers a request to end a
// mapping; from a far one, the answer to a request for one travels a while.
type router struct {
	silent bool
	far    time.Duration
	mu     sync.Mutex
	maps   map[string]bool
	asked  []string
}

func (r *router) ServeHTTP(_ http.ResponseWriter, req *http.Request) {
	body, _ := io.ReadAll(req.Body)
	protocol := regexp.MustCompile(`<NewProtocol>\w+`).FindString(string(body))
	port := regexp.MustCompile(`<NewExternalPort>(\d*)`).FindSubmatch(body)
	ends := strings.Contains(string(body), "DeletePortMapping")
	if ends && r.silent {
		<-req.Context().Done()
		return
	}
	r.mu.Lock()
	if ends {
		delete(r.maps, protocol)
	} else {
		r.maps[protocol] = true
		r.asked = append(r.asked, string(port[1]))
	}
	r.mu.Unlock()
	if !ends {
		time.Sleep(r.far)
	}
}

// mapped is how many protocols the router still maps a port for.
func (r *router) mapped() int {
	r.mu.Lock()
	defer r.mu.Unlock()
	return len(r.maps)
}

// askedForPortZero says whether the router was asked to map port 0, which in
// UPnP stands for every port that has no mapping of its own.
func (r *router) askedForPortZero() bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	return slices.Contains(r.asked, "0")
}

// wasAsked says whether the router was asked to map a port at all.
func (r *router) wasAsked() bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	return len(r.asked) > 0
}

// isFound makes r the router that builtAtHome finds, after a search of that long.
func (r *router) isFound(t *testing.T, search time.Duration) {
	t.Helper()
	r.maps = map[string]bool{}
	srv := httptest.NewServer(r)
	t.Cleanup(srv.Close)
	t.Setenv("ROUTER", srv.URL)
	t.Setenv("ROUTER_SEARCH", search.String())
}

// standIn makes the engine find its router at $ROUTER, never on the network,
// after $ROUTER_SEARCH, and has a request to end a mapping travel for 300 ms.
const standIn = `package upnp

import (
	"net"
	"os"
	"time"

	"github.com/anacrolix/log"
)

type farRouter struct{ IGDService }

func (r *farRouter) DeletePortMapping(protocol Protocol, port int) error {
	time.Sleep(300 * time.Millisecond)
	return r.IGDService.DeletePortMapping(protocol, port)
}

func Discover(_, _ time.Duration, l log.Logger) []Device {
	search, _ := time.ParseDuration(os.Getenv("ROUTER_SEARCH"))
	time.Sleep(search)
	return []Device{&farRouter{IGDService{URL: os.Getenv("ROUTER"), LocalIP: net.IPv4(127, 0, 0, 1), ll: levelLogger{l}}}}
}
`

// atHome is this command, and the phone of testdata, with standIn in the place
// of the engine's own search for a router, and with an engine that listens on
// loopback alone.
type atHome struct{ app, phone string }

// builtAtHome builds them once for all the tests.
var builtAtHome = sync.OnceValues(func() (atHome, error) {
	dir := filepath.Dir(bin)
	upnp, err := filepath.Abs("../../vendor/github.com/anacrolix/upnp")
	if err != nil {
		return atHome{}, err
	}
	source, err := os.ReadFile(filepath.Join(upnp, "upnp.go"))
	if err != nil || bytes.Count(source, []byte("func Discover(")) != 1 {
		return atHome{}, fmt.Errorf("the engine's search for a router is not where it was: %v", err)
	}
	replaced := map[string]string{}
	for name, text := range map[string]string{
		"upnp.go":     strings.Replace(string(source), "func Discover(", "func searchTheNetwork(", 1),
		"stand_in.go": standIn,
	} {
		replaced[filepath.Join(upnp, name)] = filepath.Join(dir, name)
		if err := os.WriteFile(filepath.Join(dir, name), []byte(text), 0o600); err != nil {
			return atHome{}, err
		}
	}
	overlay, _ := json.Marshal(map[string]any{"Replace": replaced})
	if err := os.WriteFile(filepath.Join(dir, "overlay.json"), overlay, 0o600); err != nil {
		return atHome{}, err
	}
	built := atHome{filepath.Join(dir, "TorrServer-at-home"), filepath.Join(dir, "phone-at-home")}
	for path, source := range map[string]string{built.app: ".", built.phone: "./testdata/phone"} {
		out, err := exec.Command("go", "build", "-overlay", filepath.Join(dir, "overlay.json"),
			"-ldflags", "-X server/settings.TorAddr=127.0.0.1:0", "-o", path, source).CombinedOutput()
		if err != nil {
			return atHome{}, fmt.Errorf("build of %s: %v\n%s", source, err, out)
		}
	}
	return built, nil
})

// mapping readies a folder whose engine has a port, and maps it on the router.
func mapping(t *testing.T) string {
	t.Helper()
	return offline(t, func(s *settings.BTSets) { s.DisableTCP, s.DisableUPNP = false, false })
}

// TestAppModeTakesItsPortsOffTheRouter: the engine's port is mapped on the
// home's router with no lease, and TorrServer's stop asks for the end of that
// but doesn't wait for it. A process that ended first would leave its mappings
// there for good.
func TestAppModeTakesItsPortsOffTheRouter(t *testing.T) {
	bins, err := builtAtHome()
	if err != nil {
		t.Fatal(err)
	}
	for name, home := range map[string]*router{
		"a router that answers":              {},
		"a silent router":                    {silent: true},
		"a router that has yet to answer it": {far: 300 * time.Millisecond},
	} {
		t.Run(name, func(t *testing.T) {
			home.isFound(t, 0)
			s := start(t, bins.app, "TORRSERVER", "-app", "-d", mapping(t))
			for deadline := time.Now().Add(lineLimit); home.mapped() < 2; time.Sleep(10 * time.Millisecond) {
				if time.Now().After(deadline) {
					t.Fatalf("no port mapped for TCP and UDP in %v; its log:\n%s", lineLimit, s.log)
				}
			}
			s.stdin.Close()
			if err := waitEnd(t, s); err != nil {
				t.Fatalf("it ended with %v", err)
			}
			if n := home.mapped(); n != 0 && !home.silent {
				t.Errorf("the router still maps its port for %d protocols", n)
			}
		})
	}
}

// phone asks a process of the phone's binary to do something, and answers with
// what it says.
func phone(t *testing.T, bin string) (ask func(what string) string) {
	t.Helper()
	cmd := exec.Command(bin)
	stdin, _ := cmd.StdinPipe()
	stdout, _ := cmd.StdoutPipe()
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		cmd.Process.Kill()
		cmd.Wait()
	})
	said := make(chan string)
	go func() {
		defer close(said)
		for lines := bufio.NewScanner(stdout); lines.Scan(); {
			said <- lines.Text()
		}
	}()
	return func(what string) string {
		t.Helper()
		fmt.Fprintln(stdin, what)
		select {
		case answer := <-said:
			return answer
		case <-time.After(lineLimit):
			t.Fatalf("no answer to %q in %v", what, lineLimit)
			return ""
		}
	}
}

// TestAStopLeavesNothingOnTheRouter: after a stop of TorrServer on a phone the
// app's process lives on. An engine that closed while it still looked for the
// router asked it for port 0, and one that closed before the router's answer
// never took back what it had asked for: both stayed for good.
func TestAStopLeavesNothingOnTheRouter(t *testing.T) {
	bins, err := builtAtHome()
	if err != nil {
		t.Fatal(err)
	}
	for name, when := range map[string]struct{ search, answer time.Duration }{
		"while it is looked for":         {search: time.Second},
		"while its answer is on its way": {answer: time.Second},
		"once it has answered":           {},
	} {
		t.Run(name, func(t *testing.T) {
			home := &router{far: when.answer}
			home.isFound(t, when.search)
			ask := phone(t, bins.phone)
			starts := func() {
				t.Helper()
				answer := ask("start " + mapping(t))
				port, err := strconv.Atoi(strings.TrimPrefix(answer, "port "))
				if err != nil || !echoes(port) {
					t.Fatalf("the start said %q, and nothing answers there", answer)
				}
			}
			starts()
			time.Sleep(300 * time.Millisecond)
			// A router that nobody asks has nothing left on it either.
			for deadline := time.Now().Add(5 * time.Second); when.search == 0 && !home.wasAsked(); time.Sleep(10 * time.Millisecond) {
				if time.Now().After(deadline) {
					t.Fatal("the engine never asked the router for a port")
				}
			}
			if answer := ask("stop"); answer != "ok" {
				t.Fatalf("the stop said %q", answer)
			}
			// Whatever was still to come has come by then.
			time.Sleep(when.search + when.answer)
			for deadline := time.Now().Add(5 * time.Second); home.mapped() > 0; time.Sleep(10 * time.Millisecond) {
				if time.Now().After(deadline) {
					t.Errorf("the router still maps a port for %d protocols", home.mapped())
					break
				}
			}
			if home.askedForPortZero() {
				t.Error("the router was asked for port 0, which is every port nobody else has")
			}
			// And TorrServer starts again.
			starts()
		})
	}
}
