package torr

import (
	"crypto/rand"
	"io"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/bencode"
	"github.com/anacrolix/torrent/metainfo"
	"github.com/anacrolix/torrent/storage"

	"server/settings"
)

// seeded is a seeder's storage holding one file in memory, every piece
// complete: the engine vendored here carries no file storage.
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
	if off >= int64(len(p.data)) {
		return 0, io.EOF
	}
	n := copy(b, p.data[off:])
	if n < len(b) {
		return n, io.EOF
	}
	return n, nil
}
func (p seededPiece) WriteAt(b []byte, off int64) (int, error) { return len(b), nil }
func (p seededPiece) MarkComplete() error                      { return nil }
func (p seededPiece) MarkNotComplete() error                   { return nil }
func (p seededPiece) Completion() storage.Completion {
	return storage.Completion{Complete: true, Ok: true}
}

// TestARaceSmokeOfStreamingStatusAndASettingsWrite streams a torrent from a
// seeder on loopback (in this process) through the server's cache and reader,
// seeking back and forth, while other goroutines read its status and its
// cache state as the HTTP handlers do, and a settings write lands in the
// middle. Run with -race: the race detector fails the test on any data race.
func TestARaceSmokeOfStreamingStatusAndASettingsWrite(t *testing.T) {
	// The film: 8 MiB of random bytes in 256 KiB pieces.
	dir := t.TempDir()
	film := make([]byte, 8<<20)
	_, _ = rand.Read(film)
	if err := os.WriteFile(filepath.Join(dir, "film.bin"), film, 0o600); err != nil {
		t.Fatal(err)
	}
	info := metainfo.Info{PieceLength: 256 << 10}
	if err := info.BuildFromFilePath(filepath.Join(dir, "film.bin")); err != nil {
		t.Fatal(err)
	}
	infoBytes, err := bencode.Marshal(info)
	if err != nil {
		t.Fatal(err)
	}
	mi := &metainfo.MetaInfo{InfoBytes: infoBytes}

	// The seeder, on loopback only.
	cfg := torrent.NewDefaultClientConfig()
	cfg.DefaultStorage = seeded{film}
	cfg.Seed = true
	cfg.NoDHT, cfg.DisableUTP, cfg.DisableIPv6, cfg.NoDefaultPortForwarding = true, true, true, true
	cfg.SetListenAddr("127.0.0.1:0")
	seeder, err := torrent.NewClient(cfg)
	if err != nil {
		t.Fatal(err)
	}
	defer seeder.Close()
	if _, err := seeder.AddTorrent(mi); err != nil {
		t.Fatal(err)
	}

	// The server's engine, TCP on loopback.
	prevAddr := settings.TorAddr
	settings.TorAddr = "127.0.0.1:0"
	t.Cleanup(func() { settings.TorAddr = prevAddr })
	bt := offlineBTS(t, func(s *settings.BTSets) { s.DisableTCP = false })
	tor, err := NewTorrent(torrent.TorrentSpecFromMetaInfo(mi), bt)
	if err != nil {
		t.Fatal(err)
	}
	tor.Torrent.AddClientPeer(seeder)
	if !tor.GotInfo() {
		t.Fatal("no info")
	}
	hash := tor.Hash().HexString()

	stop := make(chan struct{})
	var wg sync.WaitGroup
	// The status and cache reads the HTTP handlers make.
	for i := 0; i < 2; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for {
				select {
				case <-stop:
					return
				default:
					if got := GetTorrent(hash); got != nil {
						_ = got.Status()
						_ = got.CacheState()
					}
					_ = ListTorrent()
					time.Sleep(time.Millisecond)
				}
			}
		}()
	}

	reader := tor.NewReader(tor.Files()[0])
	reader.SetReadahead(1 << 20)
	buf := make([]byte, 64<<10)
	streamed := 0
	read := func(until int) {
		for streamed < until {
			n, err := reader.Read(buf)
			streamed += n
			if err != nil {
				return
			}
		}
	}
	read(len(film) / 2)
	if _, err := reader.Seek(int64(len(film))*3/4, io.SeekStart); err != nil {
		t.Fatal(err)
	}
	read(len(film)/2 + 512<<10)
	if _, err := reader.Seek(int64(len(film))/8, io.SeekStart); err != nil {
		t.Fatal(err)
	}
	// A settings write lands while the stream runs.
	wg.Add(1)
	go func() {
		defer wg.Done()
		next := *settings.Sets()
		next.CacheSize = 128 << 20
		SetSettings(&next)
	}()
	read(len(film)/2 + 1<<20)
	close(stop)
	wg.Wait()
	if streamed < len(film)/2 {
		t.Fatalf("streamed %d bytes of %d before the write", streamed, len(film))
	}
}
