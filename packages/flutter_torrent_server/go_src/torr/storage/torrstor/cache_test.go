package torrstor

import (
	"crypto/rand"
	"io"
	"os"
	"path/filepath"
	"runtime/pprof"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/bencode"
	"github.com/anacrolix/torrent/metainfo"
	"github.com/anacrolix/torrent/storage"

	"server/settings"
)

// The cache's bound (P2 Part 2, Task 20; rule R8 crossed: a 64 MB cache held
// 1.38-1.67 x its capacity at 20 MB/s on the phone, the TV and iOS, and its
// pieces' buffers up to 2.5 x with 8 MiB pieces).

// testSets opens the settings in a folder of the test's own, memory pieces.
func testSets(t *testing.T) {
	t.Helper()
	prev := settings.Path
	settings.Path = t.TempDir()
	if err := settings.InitSets(false, false); err != nil {
		t.Fatal(err)
	}
	next := *settings.Sets()
	next.UseDisk = false
	settings.SetBTSets(&next)
	t.Cleanup(func() {
		settings.CloseDB()
		settings.Path = prev
	})
}

// newTestCache is a cache of capacity bytes for a file of length bytes in
// pieces of pieceLength, with no torrent behind it.
func newTestCache(capacity, pieceLength, length int64) *Cache {
	info := metainfo.Info{Name: "film.bin", PieceLength: pieceLength, Length: length,
		Pieces: make([]byte, 20*((length+pieceLength-1)/pieceLength))}
	c := NewCache(capacity, NewStorage(capacity))
	c.Init(&info, metainfo.Hash{1})
	return c
}

// held is what the cache's pieces hold in memory: each piece whose buffer
// exists, at its whole length.
func held(c *Cache) int64 {
	var n int64
	for _, p := range c.pieces {
		p.mPiece.mu.RLock()
		if p.mPiece.buffer != nil {
			n += c.pieceLength
		}
		p.mPiece.mu.RUnlock()
	}
	return n
}

// A piece's buffer is whole from its first write: the cache counts it so,
// not by the bytes written so far (8 MiB pieces held up to 2.5 x the
// capacity while Filled said 1.6 x).
func TestAPieceCountsItsWholeLengthFromItsFirstWrite(t *testing.T) {
	testSets(t)
	c := newTestCache(64<<20, 1<<20, 8<<20)
	if _, err := c.pieces[3].WriteAt(make([]byte, 1024), 0); err != nil {
		t.Fatal(err)
	}
	if got := c.GetState().Filled; got != 1<<20 {
		t.Fatalf("a piece written 1 KiB counts %d bytes in the cache, want its whole 1 MiB", got)
	}
}

// A buffer a removed piece let go of is the next piece's: no new allocation
// for the garbage collector, which returned memory to the OS only at the
// cleaner's forced collections.
func TestReleasedBuffersAreReused(t *testing.T) {
	testSets(t)
	c := newTestCache(64<<20, 1<<20, 8<<20)
	if _, err := c.pieces[1].WriteAt([]byte{1}, 0); err != nil {
		t.Fatal(err)
	}
	c.pieces[1].mPiece.mu.RLock()
	was := &c.pieces[1].mPiece.buffer[0]
	c.pieces[1].mPiece.mu.RUnlock()
	c.removePiece(c.pieces[1])
	if _, err := c.pieces[2].WriteAt([]byte{2}, 0); err != nil {
		t.Fatal(err)
	}
	c.pieces[2].mPiece.mu.RLock()
	defer c.pieces[2].mPiece.mu.RUnlock()
	if &c.pieces[2].mPiece.buffer[0] != was {
		t.Fatal("the next piece got a new buffer, not the one the removed piece let go of")
	}
}

// A full cache's first write takes a whole piece's buffer, never a part
// piece's: the engine never asks again for chunks it holds, so their bytes
// would be lost and the piece's hash fail (upstream's note); with no whole
// piece to take, it makes one past the capacity.
func TestAFirstWriteTakesNoPartPiece(t *testing.T) {
	testSets(t)
	c := newTestCache(2<<20, 1<<20, 8<<20)
	// The first writes alone: past the capacity, the cleaner takes part
	// pieces too, last, as it always did (abandoned downloads would hold
	// their buffers for good).
	c.isRemove.Store(true)
	defer c.isRemove.Store(false)
	for _, id := range []int{1, 2, 3} {
		if _, err := c.pieces[id].WriteAt([]byte{1}, 0); err != nil {
			t.Fatal(err)
		}
	}
	if got := held(c); got != 3<<20 {
		t.Fatalf("with two part pieces in a 2-piece cache, a third held %d MiB in all, want 3", got>>20)
	}
	if err := c.pieces[2].MarkComplete(); err != nil {
		t.Fatal(err)
	}
	c.pieces[2].Completion() // the engine reads it, after its hash
	if _, err := c.pieces[4].WriteAt([]byte{1}, 0); err != nil {
		t.Fatal(err)
	}
	c.pieces[1].mPiece.mu.RLock()
	kept := c.pieces[1].mPiece.buffer != nil
	c.pieces[1].mPiece.mu.RUnlock()
	c.pieces[2].mPiece.mu.RLock()
	taken := c.pieces[2].mPiece.buffer == nil
	c.pieces[2].mPiece.mu.RUnlock()
	if !kept || !taken || held(c) != 3<<20 {
		t.Fatalf("piece 4 took the whole piece's buffer: %v, the part piece kept its own: %v, held %d MiB, want 3",
			taken, kept, held(c)>>20)
	}
}

// A piece marked whole is not taken until the engine has read it so: in
// between, the engine holds every chunk and has not yet counted the piece
// whole, so with its buffer gone it would never ask for the piece again.
func TestAFirstWriteTakesNoPieceTheEngineHasNotCountedWhole(t *testing.T) {
	testSets(t)
	c := newTestCache(2<<20, 1<<20, 8<<20)
	c.isRemove.Store(true)
	defer c.isRemove.Store(false)
	for _, id := range []int{1, 2} {
		if _, err := c.pieces[id].WriteAt([]byte{1}, 0); err != nil {
			t.Fatal(err)
		}
	}
	if err := c.pieces[1].MarkComplete(); err != nil {
		t.Fatal(err)
	}
	if _, err := c.pieces[3].WriteAt([]byte{1}, 0); err != nil {
		t.Fatal(err)
	}
	if got := held(c); got != 3<<20 {
		t.Fatalf("a piece marked whole and not yet read so went: %d MiB held, want 3", got>>20)
	}
	c.pieces[1].Completion()
	if _, err := c.pieces[4].WriteAt([]byte{1}, 0); err != nil {
		t.Fatal(err)
	}
	if got := held(c); got != 3<<20 {
		t.Fatalf("once read whole, piece 1 was not taken: %d MiB held, want 3", got>>20)
	}
}

// Past 1.25 x its capacity with nothing whole to take, the cache starts no
// new piece above the reader's own read-ahead: the engine stops filling.
func TestPastAQuarterOverItsCapacityTheCacheStartsNoNewPiece(t *testing.T) {
	testSets(t)
	const capacity, pieceLength = 4 << 20, 1 << 20
	c, tor, _ := seededCache(t, capacity, pieceLength, 64<<20)
	reader := c.NewReader(tor.Files()[0])
	if _, err := reader.Seek(16<<20, io.SeekStart); err != nil {
		t.Fatal(err)
	}
	reader.SetReadahead(1 << 20)
	// The range is pieces 15-19, the read-ahead's end piece 17: 18 is the
	// first above it.
	ranges, _ := c.spots(false)
	c.setLoadPriority(ranges)
	if got := tor.PieceState(18).Priority; got != torrent.PiecePriorityHigh {
		t.Fatalf("within its capacity, piece 18 reads priority %v, want high", got)
	}
	// The file's first 8 MB, which the cache keeps while a reader is on.
	for id := 0; id < 8; id++ {
		if _, err := c.pieces[id].WriteAt([]byte{1}, 0); err != nil {
			t.Fatal(err)
		}
	}
	c.setLoadPriority(ranges)
	if got := tor.PieceState(18).Priority; got != torrent.PiecePriorityNone {
		t.Fatalf("at %d MiB of %d, piece 18 reads priority %v, want none", held(c)>>20, capacity>>20, got)
	}
	c.CloseReader(reader)
}

// seeded is a seeder's storage holding one file in memory, every piece
// complete.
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

// seededCache is a film of length bytes in pieces of pieceLength, seeded on
// loopback in this process, and the cache of capacity bytes a leeching client
// keeps of it, its torrent set as torr's is. Nothing comes until the test
// adds the seeder as a peer (tor.AddClientPeer).
func seededCache(t *testing.T, capacity, pieceLength, length int64) (*Cache, *torrent.Torrent, *torrent.Client) {
	t.Helper()
	c, tor, seeder, leecher := seededClients(t, capacity, pieceLength, length)
	t.Cleanup(func() { leecher.Close() })
	return c, tor, seeder
}

// seededClients is seededCache with the leeching client, which the test
// closes itself.
func seededClients(t *testing.T, capacity, pieceLength, length int64) (*Cache, *torrent.Torrent, *torrent.Client,
	*torrent.Client) {
	t.Helper()
	dir := t.TempDir()
	film := make([]byte, length)
	_, _ = rand.Read(film)
	if err := os.WriteFile(filepath.Join(dir, "film.bin"), film, 0o600); err != nil {
		t.Fatal(err)
	}
	info := metainfo.Info{PieceLength: pieceLength}
	if err := info.BuildFromFilePath(filepath.Join(dir, "film.bin")); err != nil {
		t.Fatal(err)
	}
	infoBytes, err := bencode.Marshal(info)
	if err != nil {
		t.Fatal(err)
	}
	mi := &metainfo.MetaInfo{InfoBytes: infoBytes}
	config := func(st storage.ClientImpl, seed bool) *torrent.ClientConfig {
		cfg := torrent.NewDefaultClientConfig()
		cfg.DefaultStorage = st
		cfg.Seed = seed
		cfg.NoDHT, cfg.DisablePEX, cfg.DisableTrackers = true, true, true
		cfg.DisableUTP, cfg.DisableIPv6, cfg.NoDefaultPortForwarding = true, true, true
		cfg.SetListenAddr("127.0.0.1:0")
		return cfg
	}
	seeder, err := torrent.NewClient(config(seeded{film}, true))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { seeder.Close() })
	if _, err := seeder.AddTorrent(mi); err != nil {
		t.Fatal(err)
	}
	stor := NewStorage(capacity)
	leecher, err := torrent.NewClient(config(stor, false))
	if err != nil {
		t.Fatal(err)
	}
	tor, err := leecher.AddTorrent(mi)
	if err != nil {
		t.Fatal(err)
	}
	<-tor.GotInfo()
	stor.mu.Lock()
	c := stor.caches[tor.InfoHash()]
	stor.mu.Unlock()
	c.SetTorrent(tor)
	return c, tor, seeder, leecher
}

// skystreamSplit is SkyStream's split for its 64 MB floor: a quarter of the
// cache behind the reader (network_buffer.dart's torrentReadAheadPercent).
func skystreamSplit() {
	split := *settings.Sets()
	split.ReaderReadAHead = 75
	settings.SetBTSets(&split)
}

// mostHeld is the most the cache held while a reader read 24 MiB from 16 MiB
// at full speed, with a read-ahead well inside the part of its range ahead,
// as SkyStream's 16 MiB is of 48. The seeder comes after the seek: a reader
// made at byte 0 wants the file's first piece, which the cache keeps
// whatever its capacity.
func mostHeld(t *testing.T, c *Cache, tor *torrent.Torrent, seeder *torrent.Client) int64 {
	t.Helper()
	var most atomic.Int64
	stop := make(chan struct{})
	sampled := make(chan struct{})
	go func() {
		defer close(sampled)
		for {
			select {
			case <-stop:
				return
			default:
			}
			if n := held(c); n > most.Load() {
				most.Store(n)
			}
			time.Sleep(time.Millisecond)
		}
	}()
	reader := c.NewReader(tor.Files()[0])
	if _, err := reader.Seek(16<<20, io.SeekStart); err != nil {
		t.Fatal(err)
	}
	reader.SetReadahead(4 << 20)
	tor.AddClientPeer(seeder)
	// To 40 MiB: the range's end stays short of the file's last 8 MB.
	buf := make([]byte, 64<<10)
	for read := 0; read < 24<<20; {
		n, err := reader.Read(buf)
		read += n
		if err != nil {
			t.Fatalf("after %d bytes: %v", read, err)
		}
	}
	close(stop)
	<-sampled
	c.CloseReader(reader)
	t.Logf("held %d MiB at most of %d", most.Load()>>20, c.capacity.Load()>>20)
	return most.Load()
}

// Filled at full speed with its reader moving, from past the file's start
// (whose first 8 MB the cache keeps), the cache holds its capacity and one
// piece at most, where the cleaner shed only about once a second, a
// second's inflow late.
func TestTheCacheNeverHoldsMoreThanItsCapacityPlusOnePiece(t *testing.T) {
	testSets(t)
	skystreamSplit()
	const capacity, pieceLength = 16 << 20, 1 << 20
	c, tor, seeder := seededCache(t, capacity, pieceLength, 64<<20)
	if got := mostHeld(t, c, tor, seeder); got > capacity+pieceLength {
		t.Fatalf("the cache held %d MiB at most of a %d MiB capacity, want %d at most", got>>20, capacity>>20,
			(capacity+pieceLength)>>20)
	}
}

// A first write makes room itself: while a cleaning runs (one runs at a
// time; the old one slept a second), the cache still holds its capacity and
// one piece at most.
func TestAFirstWriteMakesRoomWhileACleaningRuns(t *testing.T) {
	testSets(t)
	skystreamSplit()
	const capacity, pieceLength = 16 << 20, 1 << 20
	c, tor, seeder := seededCache(t, capacity, pieceLength, 64<<20)
	c.isRemove.Store(true)
	defer c.isRemove.Store(false)
	if got := mostHeld(t, c, tor, seeder); got > capacity+pieceLength {
		t.Fatalf("with a cleaning running, the cache held %d MiB at most of a %d MiB capacity, want %d at most",
			got>>20, capacity>>20, (capacity+pieceLength)>>20)
	}
}

// A torrent closes while its stream ends, its read-ahead is set and a
// cleaning runs: the engine closes it holding its own lock into
// Cache.Close, which takes the readers' lock, so nothing may hold that lock
// while it waits for the engine's. TorrServer's Stop ends the streams (each
// closes its reader) and then the engine; the status sets every reader's
// read-ahead each second (AdjustRA); a download cleans at every first write
// (getRemPieces: checkReader, clearPriority, setLoadPriority). The stop
// hung on macOS and Windows (P2 Part 1 and 2's matrices: "Close cache" the
// helper's last line).
func TestATorrentClosesWhileItsReaderIsClosedAndWorkedOn(t *testing.T) {
	testSets(t)
	for try := 0; try < 20; try++ {
		c, tor, seeder, leecher := seededClients(t, 16<<20, 1<<20, 32<<20)
		// Past the file's first 8 MB, which setLoadPriority leaves alone, and
		// no peer: its pieces stay to be asked for, so every cleaning sets
		// their priorities.
		reader := c.NewReader(tor.Files()[0])
		if _, err := reader.Seek(16<<20, io.SeekStart); err != nil {
			t.Fatal(err)
		}
		reader.SetReadahead(4 << 20)
		stop := make(chan struct{})
		var working sync.WaitGroup
		work := []func(){
			func() { c.AdjustRA(16 << 20) },
			func() { c.getRemPieces() },
			func() { c.setLoadPriority(nil) },
		}
		for _, work := range work {
			working.Add(1)
			go func() {
				defer working.Done()
				for {
					select {
					case <-stop:
						return
					default:
						work()
					}
				}
			}()
		}
		closed := make(chan struct{})
		go func() {
			defer close(closed)
			go c.CloseReader(reader)
			leecher.Close()
		}()
		select {
		case <-closed:
		case <-time.After(10 * time.Second):
			var stacks strings.Builder
			_ = pprof.Lookup("goroutine").WriteTo(&stacks, 1)
			t.Fatalf("try %d: the torrent's close hung (the readers' lock against the engine's):\n%s", try,
				stacks.String())
		}
		close(stop)
		working.Wait()
		seeder.Close()
	}
}

// A stream that begins as its torrent closes gets no reader. It wrote into
// the closed cache's nil map with the readers' lock taken: gin caught the
// panic, the lock stayed taken, and whoever asked for it next hung.
func TestAClosedCacheGivesNoReaderAndKeepsNoLock(t *testing.T) {
	testSets(t)
	c, tor, _ := seededCache(t, 16<<20, 1<<20, 32<<20)
	if err := c.Close(); err != nil {
		t.Fatal(err)
	}
	if reader := c.NewReader(tor.Files()[0]); reader != nil {
		t.Fatal("a closed cache gave a reader")
	}
	if !c.muReaders.TryLock() {
		t.Fatal("the readers' lock is still taken")
	}
	c.muReaders.Unlock()
}

// A reader that comes while a cleaning runs keeps the priorities its reads
// set: the cleaning no longer sleeps a second before it clears, so the race
// upstream's comment names (bd07eb40) has no window.
func TestAReaderCreatedDuringACleaningKeepsItsPriorities(t *testing.T) {
	testSets(t)
	const capacity, pieceLength = 16 << 20, 1 << 20
	c, tor, seeder := seededCache(t, capacity, pieceLength, 64<<20)
	first := c.NewReader(tor.Files()[0])
	first.SetReadahead(16 << 20)
	tor.AddClientPeer(seeder)
	buf := make([]byte, 64<<10)
	if _, err := first.Read(buf); err != nil {
		t.Fatal(err)
	}
	// No more pieces come (a piece that completes reads priority none),
	// then the reader's close starts a cleaning and the next one comes
	// during it.
	seeder.Close()
	c.CloseReader(first)
	second := c.NewReader(tor.Files()[0])
	second.SetReadahead(16 << 20)
	if _, err := second.Seek(40<<20, io.SeekStart); err != nil {
		t.Fatal(err)
	}
	c.setLoadPriority(nil)
	at := second.getReaderPiece()
	time.Sleep(1500 * time.Millisecond)
	if got := tor.PieceState(at).Priority; got == torrent.PiecePriorityNone {
		t.Fatalf("the new reader's piece %d lost its priority to the cleaning", at)
	}
	c.CloseReader(second)
}
