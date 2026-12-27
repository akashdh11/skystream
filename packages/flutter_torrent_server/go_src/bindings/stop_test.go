package torrServer

import (
	"bytes"
	"crypto/rand"
	"encoding/json"
	"io"
	mrand "math/rand/v2"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"runtime/pprof"
	"strconv"
	"sync"
	"testing"
	"time"

	"github.com/anacrolix/dht/v2"
	"github.com/anacrolix/dht/v2/krpc"
	peer_store "github.com/anacrolix/dht/v2/peer-store"
	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/bencode"
	"github.com/anacrolix/torrent/metainfo"
	"github.com/anacrolix/torrent/storage"

	"server/settings"
	"server/torr"
)

// seeded is a seeder's storage: one file in memory, every piece complete.
type seeded struct{ data []byte }

func (s seeded) OpenTorrent(*metainfo.Info, metainfo.Hash) (storage.TorrentImpl, error) {
	return s, nil
}
func (s seeded) Close() error { return nil }
func (s seeded) Piece(p metainfo.Piece) storage.PieceImpl {
	return seededPiece{s.data[p.Offset() : p.Offset()+p.Length()]}
}

type seededPiece struct{ data []byte }

func (p seededPiece) ReadAt(b []byte, off int64) (int, error) {
	n := copy(b, p.data[min(off, int64(len(p.data))):])
	if n < len(b) {
		return n, io.EOF
	}
	return n, nil
}
func (p seededPiece) WriteAt(b []byte, _ int64) (int, error) { return len(b), nil }
func (p seededPiece) MarkComplete() error                    { return nil }
func (p seededPiece) MarkNotComplete() error                 { return nil }
func (p seededPiece) Completion() storage.Completion {
	return storage.Completion{Complete: true, Ok: true}
}

// onePeer is a DHT node's memory that knows one peer for every film.
type onePeer struct{ addr krpc.NodeAddr }

func (p onePeer) AddPeer(peer_store.InfoHash, krpc.NodeAddr) {}
func (p onePeer) GetPeers(peer_store.InfoHash) []krpc.NodeAddr {
	return []krpc.NodeAddr{p.addr}
}

// film is a torrent one seeder on loopback has, and which only the DHT tells
// of: its magnet names no peer and no tracker.
type film struct {
	bytes  []byte
	magnet string
	hash   string
}

// phone readies dir for a server as a phone's: TCP, uTP and DHT on, all of it
// on loopback, with the DHT node that knows the seeder of a film of size bytes.
func phone(t *testing.T, size int) (dir string, f film) {
	t.Helper()
	dir = offline(t)
	prevAddr := settings.TorAddr
	settings.TorAddr = "127.0.0.1:0"
	t.Cleanup(func() { settings.TorAddr = prevAddr })
	settings.Path = dir
	if err := settings.InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	next := *settings.Sets()
	next.DisableTCP, next.DisableUTP, next.DisableDHT = false, false, false
	settings.SetBTSets(&next)
	settings.CloseDB()

	f.bytes = make([]byte, size)
	_, _ = rand.Read(f.bytes)
	path := filepath.Join(t.TempDir(), "film.bin")
	if err := os.WriteFile(path, f.bytes, 0o600); err != nil {
		t.Fatal(err)
	}
	info := metainfo.Info{PieceLength: 256 << 10}
	if err := info.BuildFromFilePath(path); err != nil {
		t.Fatal(err)
	}
	infoBytes, err := bencode.Marshal(info)
	if err != nil {
		t.Fatal(err)
	}
	mi := &metainfo.MetaInfo{InfoBytes: infoBytes}
	f.hash = mi.HashInfoBytes().HexString()
	f.magnet = "magnet:?xt=urn:btih:" + f.hash

	cfg := torrent.NewDefaultClientConfig()
	cfg.DefaultStorage = seeded{f.bytes}
	cfg.Seed = true
	cfg.NoDHT, cfg.DisableUTP, cfg.DisableIPv6, cfg.NoDefaultPortForwarding = true, true, true, true
	cfg.SetListenAddr("127.0.0.1:0")
	seeder, err := torrent.NewClient(cfg)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(seeder.Close)
	if _, err := seeder.AddTorrent(mi); err != nil {
		t.Fatal(err)
	}

	conn, err := net.ListenPacket("udp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	node, err := dht.NewServer(&dht.ServerConfig{
		Conn:          conn,
		NoSecurity:    true,
		PeerStore:     onePeer{krpc.NodeAddr{IP: net.IPv4(127, 0, 0, 1), Port: seeder.LocalPort()}},
		StartingNodes: func() ([]dht.Addr, error) { return nil, nil },
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(node.Close)
	t.Cleanup(torr.SetDHTNodesForTest(func() ([]dht.Addr, error) {
		return []dht.Addr{dht.NewAddr(conn.LocalAddr())}, nil
	}))
	return dir, f
}

// call asks the server on port, on a connection of its own, and answers the
// whole body.
func call(t *testing.T, method string, port int, path, token, body string) []byte {
	t.Helper()
	req, err := http.NewRequest(method, "http://127.0.0.1:"+strconv.Itoa(port)+path, bytes.NewBufferString(body))
	if err != nil {
		t.Fatal(err)
	}
	req.Close = true
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-TorrServer-Token", token)
	client := http.Client{Timeout: 30 * time.Second, Transport: &http.Transport{DisableKeepAlives: true}}
	r, err := client.Do(req)
	if err != nil {
		t.Fatalf("%s: %v", path, err)
	}
	defer r.Body.Close()
	got, err := io.ReadAll(r.Body)
	if err != nil || r.StatusCode != 200 {
		t.Fatalf("%s: %d, %v", path, r.StatusCode, err)
	}
	return got
}

// plays adds f to the server on port, as the app does, and reads it to its end.
func plays(t *testing.T, port int, token string, f film) {
	t.Helper()
	add, _ := json.Marshal(map[string]any{"action": "add", "link": f.magnet, "save_to_db": false})
	call(t, "POST", port, "/torrents", token, string(add))
	got := call(t, "GET", port, "/stream/film.bin?link="+f.hash+"&index=0&play", token, "")
	if !bytes.Equal(got, f.bytes) {
		t.Fatalf("the server on %d played %d bytes that are not the film's %d", port, len(got), len(f.bytes))
	}
}

// takes says whether anything on host takes a connection to port.
func takes(host string, port int) bool {
	c, err := net.DialTimeout("tcp", net.JoinHostPort(host, strconv.Itoa(port)), time.Second)
	if err != nil {
		return false
	}
	c.Close()
	return true
}

func lanAddress() string {
	addrs, _ := net.InterfaceAddrs()
	for _, a := range addrs {
		if n, ok := a.(*net.IPNet); ok {
			if ip := n.IP.To4(); ip != nil && !ip.IsLoopback() && !ip.IsLinkLocalUnicast() {
				return ip.String()
			}
		}
	}
	return ""
}

// TestAStoppedServerStartsAgainAndPlays: Android and iOS stop the server a
// minute after the last torrent and start it again for the next one, in the
// app's own process. The second server finds the film and plays it as the
// first did, and neither listens on more than loopback.
func TestAStoppedServerStartsAgainAndPlays(t *testing.T) {
	dir, f := phone(t, 4<<20)
	lan := lanAddress()
	for _, token := range []string{"token-one", "token-two", "token-three"} {
		port, err := StartTorrentServer(dir, token)
		if err != nil || !echoes(port) {
			t.Fatalf("%s: StartTorrentServer: %d, %v", token, port, err)
		}
		if lan != "" && takes(lan, port) {
			t.Fatalf("%s: the server answers on %s: anyone on this network reaches it", token, lan)
		}
		plays(t, port, token, f)
		StopTorrentServer()
		if Port() != 0 || takes("127.0.0.1", port) {
			t.Fatalf("%s: after the stop Port() is %d, and the old port is still served: %v",
				token, Port(), takes("127.0.0.1", port))
		}
	}
}

// TestTenStopsLeaveNoMoreGoroutinesThanOne: what a stop leaves behind stays
// for the life of the app.
func TestTenStopsLeaveNoMoreGoroutinesThanOne(t *testing.T) {
	dir, f := phone(t, 4<<20)
	run := func() {
		port, err := StartTorrentServer(dir, "tok")
		if err != nil {
			t.Fatal(err)
		}
		plays(t, port, "tok", f)
		StopTorrentServer()
	}
	run()
	one, since := runtime.NumGoroutine(), time.Now()
	for time.Since(since) < time.Second {
		time.Sleep(20 * time.Millisecond)
		if now := runtime.NumGoroutine(); now != one {
			one, since = now, time.Now()
		}
	}
	for i := 0; i < 9; i++ {
		run()
	}
	for deadline := time.Now().Add(15 * time.Second); runtime.NumGoroutine() > one; time.Sleep(50 * time.Millisecond) {
		if time.Now().After(deadline) {
			var running bytes.Buffer
			_ = pprof.Lookup("goroutine").WriteTo(&running, 1)
			t.Fatalf("%d goroutines after ten stops, %d after one:\n%s", runtime.NumGoroutine(), one, &running)
		}
	}
}

// readsOn reads f from its byte from on until the stream ends, and says how.
// begun closes with the first bytes.
func readsOn(port int, f film, from int, begun *sync.Once, first chan<- struct{}) error {
	req, err := http.NewRequest("GET", "http://127.0.0.1:"+strconv.Itoa(port)+"/stream/film.bin?link="+f.hash+
		"&index=0&play", nil)
	if err != nil {
		return err
	}
	req.Close = true
	req.Header.Set("Range", "bytes="+strconv.Itoa(from)+"-")
	r, err := (&http.Client{Transport: &http.Transport{DisableKeepAlives: true}}).Do(req)
	if err != nil {
		return err
	}
	defer r.Body.Close()
	buf := make([]byte, 64<<10)
	for {
		n, err := r.Body.Read(buf)
		if n > 0 {
			begun.Do(func() { close(first) })
		}
		if err == io.EOF {
			return nil
		}
		if err != nil {
			return err
		}
	}
}

// TestAStopInTheMiddleOfAFilm: two places of it are read at full speed, the
// app asks for the torrent's state all along, and the server stops at any
// moment of that: it comes back at once, both streams end, and the next server
// plays the film.
func TestAStopInTheMiddleOfAFilm(t *testing.T) {
	const size = 96 << 20
	dir, f := phone(t, size)
	add, _ := json.Marshal(map[string]any{"action": "add", "link": f.magnet, "save_to_db": false})
	get, _ := json.Marshal(map[string]any{"action": "get", "hash": f.hash})
	for round := 0; round < 20; round++ {
		port, err := StartTorrentServer(dir, "tok")
		if err != nil {
			t.Fatal(err)
		}
		call(t, "POST", port, "/torrents", "tok", string(add))
		var begun sync.Once
		first, over := make(chan struct{}), make(chan struct{})
		ends := make(chan error, 2)
		for _, from := range []int{0, size / 2} {
			go func() { ends <- readsOn(port, f, from, &begun, first) }()
		}
		var polls sync.WaitGroup
		polls.Add(1)
		go func() {
			defer polls.Done()
			client := http.Client{Timeout: time.Second, Transport: &http.Transport{DisableKeepAlives: true}}
			for {
				select {
				case <-over:
					return
				case <-time.After(3 * time.Millisecond):
				}
				req, _ := http.NewRequest("POST", "http://127.0.0.1:"+strconv.Itoa(port)+"/torrents", bytes.NewReader(get))
				req.Header.Set("X-TorrServer-Token", "tok")
				if r, err := client.Do(req); err == nil {
					_, _ = io.Copy(io.Discard, r.Body)
					r.Body.Close()
				}
			}
		}()
		select {
		case <-first:
		case <-time.After(20 * time.Second):
			t.Fatalf("round %d: no byte came", round)
		}
		time.Sleep(time.Duration(mrand.IntN(100)) * time.Millisecond)
		began := time.Now()
		StopTorrentServer()
		if took := time.Since(began); took > 5*time.Second {
			t.Fatalf("round %d: the stop took %v", round, took)
		}
		cut := 0
		for i := 0; i < 2; i++ {
			select {
			case err := <-ends:
				if err != nil {
					cut++
				}
			case <-time.After(5 * time.Second):
				t.Fatalf("round %d: a stream still waits after the stop", round)
			}
		}
		if cut == 0 {
			t.Fatalf("round %d: both streams were through before the stop: this test shows nothing", round)
		}
		close(over)
		polls.Wait()
	}
}

// TestStartsAndStopsThatMeet: whatever starts and stops come at once, each
// waits for the one before it, and the last one's word holds.
func TestStartsAndStopsThatMeet(t *testing.T) {
	dir := offline(t)
	var all sync.WaitGroup
	for i := 0; i < 4; i++ {
		all.Add(2)
		go func() {
			defer all.Done()
			for round := 0; round < 8; round++ {
				if port, err := StartTorrentServer(dir, "tok"); err != nil || port <= 0 {
					t.Errorf("a start among stops: %d, %v", port, err)
				}
			}
		}()
		go func() {
			defer all.Done()
			for round := 0; round < 8; round++ {
				StopTorrentServer()
			}
		}()
	}
	all.Wait()
	port, err := StartTorrentServer(dir, "last")
	if err != nil || port != Port() || !echoes(port) {
		t.Fatalf("the last start: %d, %v; Port() %d", port, err, Port())
	}
	StopTorrentServer()
	StopTorrentServer()
	if Port() != 0 || takes("127.0.0.1", port) {
		t.Fatalf("after the last stop Port() is %d", Port())
	}
}
