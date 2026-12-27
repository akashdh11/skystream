// The QoE suite's seeder (P2 Part 2, Task 20; from research D's harness): it
// makes a .torrent of a local file in pieces of -piece bytes and serves it to
// one peer address, the TorrServer under test, at -rate MB/s at most (paced
// as its pieces are read: the vendored client's UploadRateLimiter stalls it
// after its first burst). No DHT,
// trackers, PEX, UPnP or uTP: nothing leaves the machine. The seeder dials
// the peer (the fork's magnets carry no peer address): the device's
// TorrServer listens on -peer's port, an emulator's through `adb forward`.
//
// Built in a scratch copy of TorrServer's module, with its vendored torrent
// library: go build -mod=vendor -o seeder ./cmd/qoeseeder (this file copied
// to cmd/qoeseeder/main.go).
package main

import (
	"context"
	"flag"
	"log"
	"net"
	"os"
	"strconv"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/bencode"
	"github.com/anacrolix/torrent/metainfo"
	"github.com/anacrolix/torrent/storage"
	"golang.org/x/time/rate"
)

type seedStorage struct {
	f *os.File
	// pace holds each piece read to the upload rate; nil: none.
	pace *rate.Limiter
}

func (s seedStorage) OpenTorrent(*metainfo.Info, metainfo.Hash) (storage.TorrentImpl, error) {
	return s, nil
}
func (s seedStorage) Close() error { return nil }
func (s seedStorage) Piece(p metainfo.Piece) storage.PieceImpl {
	return seedPiece{s.f, p.Offset(), s.pace}
}

type seedPiece struct {
	f    *os.File
	off  int64
	pace *rate.Limiter
}

func (p seedPiece) ReadAt(b []byte, off int64) (int, error) {
	if p.pace != nil {
		for n := len(b); n > 0; n -= uploadBurst {
			_ = p.pace.WaitN(context.Background(), min(n, uploadBurst))
		}
	}
	return p.f.ReadAt(b, p.off+off)
}

func (p seedPiece) WriteAt(b []byte, off int64) (int, error) { return len(b), nil }
func (p seedPiece) MarkComplete() error                      { return nil }
func (p seedPiece) MarkNotComplete() error                   { return nil }
func (p seedPiece) Completion() storage.Completion {
	return storage.Completion{Complete: true, Ok: true}
}

// uploadBurst is the pace's burst, and the most one wait takes at once.
const uploadBurst = 1 << 20

func main() {
	file := flag.String("file", "", "file to seed")
	out := flag.String("torrent", "", ".torrent to write")
	peer := flag.String("peer", "127.0.0.1:47000", "the server under test's peer address")
	piece := flag.Int64("piece", 1<<20, "piece length")
	mbps := flag.Float64("rate", 0, "upload limit in MB/s (0: none)")
	listen := flag.String("listen", "127.0.0.1:0", "the seeder's own listen address")
	flag.Parse()

	f, err := os.Open(*file)
	if err != nil {
		log.Fatal(err)
	}
	info := metainfo.Info{PieceLength: *piece}
	began := time.Now()
	if err := info.BuildFromFilePath(*file); err != nil {
		log.Fatal(err)
	}
	ib, err := bencode.Marshal(info)
	if err != nil {
		log.Fatal(err)
	}
	mi := metainfo.MetaInfo{InfoBytes: ib}
	w, err := os.Create(*out)
	if err != nil {
		log.Fatal(err)
	}
	if err := mi.Write(w); err != nil {
		log.Fatal(err)
	}
	w.Close()
	log.Printf("seeder: torrent %s, %d pieces of %d, hashed in %v, rate %g MB/s",
		mi.HashInfoBytes().HexString(), info.NumPieces(), info.PieceLength, time.Since(began), *mbps)

	cfg := torrent.NewDefaultClientConfig()
	cfg.Seed = true
	cfg.NoDHT = true
	cfg.DisablePEX = true
	cfg.NoDefaultPortForwarding = true
	cfg.DisableTrackers = true
	cfg.DisableUTP = true
	cfg.DisableIPv6 = true
	cfg.SetListenAddr(*listen)
	store := seedStorage{f: f}
	if *mbps > 0 {
		store.pace = rate.NewLimiter(rate.Limit(*mbps*(1<<20)), uploadBurst)
	}
	cfg.DefaultStorage = store
	cfg.PublicIp4 = net.ParseIP("203.0.113.10")
	cl, err := torrent.NewClient(cfg)
	if err != nil {
		log.Fatal(err)
	}
	t, err := cl.AddTorrent(&mi)
	if err != nil {
		log.Fatal(err)
	}
	<-t.GotInfo()
	host, portStr, _ := net.SplitHostPort(*peer)
	port, _ := strconv.Atoi(portStr)
	for {
		t.AddPeers([]torrent.Peer{{IP: net.ParseIP(host), Port: port}})
		time.Sleep(2 * time.Second)
		st := t.Stats()
		log.Printf("seeder: peers %d, uploaded %d MB", st.ActivePeers, st.BytesWrittenData.Int64()>>20)
	}
}
