package torrstor

import (
	"math"
	"os"
	"path/filepath"
	"sort"
	"sync"
	"sync/atomic"

	"github.com/anacrolix/torrent"

	"server/log"
	"server/safego"
	"server/settings"
	"server/torr/storage/state"
	"server/torr/utils"

	"github.com/anacrolix/torrent/metainfo"
	"github.com/anacrolix/torrent/storage"
)

// Cache is one torrent's pieces in memory or on disk. The download, the
// readers, the cleaner and the status all reach it from goroutines of their
// own: its counters and flags are atomics, readers is guarded by muReaders,
// under which the engine's lock is never taken (readerList), and pieces is
// made by Init and never changed after.
//
// A memory cache holds its capacity and one piece (P2 Part 2, Task 20: a
// 64 MB cache held 1.38-1.67 x at 20 MB/s on devices): a piece counts its
// whole buffer from its first write, which takes a buffer the cache has
// let go of, or makes one while the capacity holds it, or takes a whole
// piece's that no reader needs (attach). Buffers are reused, so no
// cleaning forces a collection.
type Cache struct {
	storage.TorrentImpl
	storage *Storage

	capacity atomic.Int64
	filled   atomic.Int64
	hash     metainfo.Hash

	pieceLength int64
	pieceCount  int
	memory      bool

	pieces map[int]*Piece

	readers   map[*Reader]struct{}
	muReaders sync.Mutex

	// muPrio orders clearPriority and setLoadPriority, as upstream's did
	// (YouROK bd07eb40): the reset after a reader closes cannot wipe what a
	// new reader has just set.
	muPrio sync.Mutex

	// muMem guards the memory pieces' buffers: which pieces hold one
	// (holding) and the ones let go of (free). made counts both, written
	// under muMem. A piece's own lock nests inside muMem, never the other
	// way, and the engine's lock is never taken under it.
	muMem   sync.Mutex
	holding map[*Piece]struct{}
	free    [][]byte
	made    atomic.Int64

	// isRemove: a cleaning runs (one at a time).
	isRemove atomic.Bool
	isClosed atomic.Bool
	torrent  atomic.Pointer[torrent.Torrent]
}

func NewCache(capacity int64, storage *Storage) *Cache {
	ret := &Cache{
		pieces:  make(map[int]*Piece),
		storage: storage,
		readers: make(map[*Reader]struct{}),
		holding: make(map[*Piece]struct{}),
	}
	ret.capacity.Store(capacity)
	return ret
}

func (c *Cache) Init(info *metainfo.Info, hash metainfo.Hash) {
	log.TLogln("Create cache for:", info.Name, hash.HexString())
	if c.capacity.Load() == 0 {
		c.capacity.Store(info.PieceLength * 4)
	}

	c.pieceLength = info.PieceLength
	c.pieceCount = info.NumPieces()
	c.hash = hash
	c.memory = !settings.Sets().UseDisk

	if settings.Sets().UseDisk {
		name := filepath.Join(settings.Sets().TorrentsSavePath, hash.HexString())
		err := os.MkdirAll(name, 0o777)
		if err != nil {
			log.TLogln("Error create dir:", err)
		}
	}

	for i := 0; i < c.pieceCount; i++ {
		c.pieces[i] = NewPiece(i, c)
	}
}

func (c *Cache) SetTorrent(torr *torrent.Torrent) {
	c.torrent.Store(torr)
}

func (c *Cache) Piece(m metainfo.Piece) storage.PieceImpl {
	if val, ok := c.pieces[m.Index()]; ok {
		return val
	}
	return &PieceFake{}
}

func (c *Cache) Close() error {
	log.TLogln("Close cache for:", c.hash)
	c.isClosed.Store(true)

	c.storage.forget(c)

	if settings.Sets().RemoveCacheOnDrop {
		name := filepath.Join(settings.Sets().TorrentsSavePath, c.hash.HexString())
		if name != "" && name != "/" {
			for _, v := range c.pieces {
				if v.dPiece != nil {
					os.Remove(v.dPiece.name)
				}
			}
			os.Remove(name)
		}
	}

	c.muReaders.Lock()
	c.readers = nil
	c.muReaders.Unlock()
	// The pieces' memory goes now, none of it kept (giveBackLocked); the map
	// stays, for whoever still walks it.
	for _, p := range c.pieces {
		if p.mPiece != nil {
			p.mPiece.Release()
		}
	}
	c.muMem.Lock()
	c.made.Add(-int64(len(c.free)))
	c.free = nil
	c.muMem.Unlock()

	utils.FreeOSMemGC()
	return nil
}

func (c *Cache) removePiece(piece *Piece) {
	if !c.isClosed.Load() {
		piece.Release()
	}
}

func (c *Cache) AdjustRA(readahead int64) {
	if settings.Sets().CacheSize == 0 {
		c.capacity.Store(readahead * 3)
	}
	for _, r := range c.readerList() {
		r.SetReadahead(readahead)
	}
}

func (c *Cache) GetState() *state.CacheState {
	cState := new(state.CacheState)

	piecesState := make(map[int]state.ItemState, 0)
	fill := c.held()

	tor := c.torrent.Load()
	if len(c.pieces) > 0 {
		for _, p := range c.pieces {
			if size := p.Size(); size > 0 {
				item := state.ItemState{
					Id:        p.Id,
					Size:      size,
					Length:    c.pieceLength,
					Completed: p.Complete(),
				}
				if tor != nil {
					item.Priority = int(tor.PieceState(p.Id).Priority)
				}
				piecesState[p.Id] = item
			}
		}
	}

	readersState := make([]*state.ReaderState, 0)
	for _, r := range c.readerList() {
		rng := r.getPiecesRange()
		pc := r.getReaderPiece()
		readersState = append(readersState, &state.ReaderState{
			Start:  rng.Start,
			End:    rng.End,
			Reader: pc,
		})
	}

	c.filled.Store(fill)
	cState.Capacity = c.capacity.Load()
	cState.PiecesLength = c.pieceLength
	cState.PiecesCount = c.pieceCount
	cState.Hash = c.hash.HexString()
	cState.Filled = fill
	cState.Pieces = piecesState
	cState.Readers = readersState
	return cState
}

func (c *Cache) cleanPieces() {
	if c.isClosed.Load() || !c.isRemove.CompareAndSwap(false, true) {
		return
	}
	defer c.isRemove.Store(false)

	// Memory goes back to the OS at the torrent's close only: the buffers
	// let go of here are reused (attach).
	remPieces := c.getRemPieces()
	if filled, capacity := c.filled.Load(), c.capacity.Load(); filled > capacity {
		rems := (filled-capacity)/c.pieceLength + 1
		for _, p := range remPieces {
			c.removePiece(p)
			rems--
			if rems <= 0 {
				return
			}
		}
	}
}

func (c *Cache) getRemPieces() []*Piece {
	piecesRemove := make([]*Piece, 0)
	ranges, at := c.spots(true)
	for id, p := range c.pieces {
		if p.Size() > 0 && c.removable(ranges, id) {
			piecesRemove = append(piecesRemove, p)
		}
	}

	c.clearPriority()
	c.setLoadPriority(ranges)

	sort.Slice(piecesRemove, func(i, j int) bool {
		return evictsFirst(piecesRemove[i], piecesRemove[j], at)
	})

	c.filled.Store(c.held())
	return piecesRemove
}

// spots is where the readers in use are: their ranges, merged, and the
// pieces they read. check first turns a reader idle for a minute off, or
// one read again on (checkReader, which calls the engine).
func (c *Cache) spots(check bool) ([]Range, []int) {
	readers := c.readerList()
	if check {
		for _, r := range readers {
			r.checkReader()
		}
	}
	ranges := make([]Range, 0)
	var at []int
	for _, r := range readers {
		if r.isUse.Load() {
			ranges = append(ranges, r.getPiecesRange())
			at = append(at, r.getReaderPiece())
		}
	}
	return mergeRange(ranges), at
}

// readerList is the readers now, for work that calls the engine: its lock
// is never taken under muReaders, because the engine holds it into Close,
// which takes muReaders (TorrServer's stop hung so on macOS and Windows: a
// closing stream's CloseReader, or AdjustRA, waited for the engine under
// muReaders while the engine's close waited for muReaders).
func (c *Cache) readerList() []*Reader {
	c.muReaders.Lock()
	defer c.muReaders.Unlock()
	list := make([]*Reader, 0, len(c.readers))
	for r := range c.readers {
		list = append(list, r)
	}
	return list
}

// inUse is how many readers are on.
func (c *Cache) inUse() int {
	c.muReaders.Lock()
	defer c.muReaders.Unlock()
	n := 0
	for r := range c.readers {
		if r.isUse.Load() {
			n++
		}
	}
	return n
}

// removable says whether the cleaner or a first write may take piece id:
// outside every reader's range and, while readers are on, not in a file's
// first or last max(piece, 8 MB).
func (c *Cache) removable(ranges []Range, id int) bool {
	return !inRanges(ranges, id) && !c.isIdInFileBE(ranges, id)
}

// evictsFirst says whether a goes before b: whole pieces first, because
// the engine never asks again for chunks it holds, so a partial piece's go
// for good with it (upstream's note) and its hash then fails; then farther
// from the readers (at); then the least recently used, in whole seconds, so
// only a tie-break.
func evictsFirst(a, b *Piece, at []int) bool {
	if ac, bc := a.Complete(), b.Complete(); ac != bc {
		return ac
	}
	if da, db := distance(a.Id, at), distance(b.Id, at); da != db {
		return da > db
	}
	return a.Accessed() < b.Accessed()
}

// distance is how far piece id is from the nearest of the pieces at, the
// same for every piece when no reader is on.
func distance(id int, at []int) int {
	d := math.MaxInt
	for _, a := range at {
		d = min(d, max(id-a, a-id))
	}
	return d
}

// held is what the cache's pieces take: a memory piece its whole buffer
// from its first write, a disk piece the bytes written.
func (c *Cache) held() int64 {
	if !c.memory {
		var n int64
		for _, p := range c.pieces {
			n += p.Size()
		}
		return n
	}
	c.muMem.Lock()
	defer c.muMem.Unlock()
	return int64(len(c.holding)) * c.pieceLength
}

// room is how many piece buffers the capacity holds, one at least.
func (c *Cache) room() int64 {
	return max(1, c.capacity.Load()/c.pieceLength)
}

// over says the cache has made more than 1.25 x its capacity in buffers, a
// first write having found no whole piece to take: setLoadPriority then
// starts no piece above the readers' own read-ahead.
func (c *Cache) over() bool {
	return c.made.Load()*c.pieceLength*4 > c.capacity.Load()*5
}

// attach gives p a buffer for its first write: one let go of; else a new one
// while the capacity holds it; else, the cache full, the buffer of the whole
// piece (settled) outside the readers' ranges that goes first (evictsFirst);
// else a new one past the capacity. Then a cleaning starts, as it did at
// every first write.
func (c *Cache) attach(p *MemPiece) {
	ranges, at := c.spots(false)
	var victim *Piece
	c.muMem.Lock()
	if p.buffer == nil {
		var buf []byte
		buf, victim = c.takeLocked(ranges, at)
		p.mu.Lock()
		p.buffer = buf
		p.mu.Unlock()
		c.holding[p.piece] = struct{}{}
	}
	c.muMem.Unlock()
	if victim != nil {
		victim.forgotten()
	}
	safego.Go("cache: clean", c.cleanPieces)
}

// takeLocked is a buffer for a first write, and the piece it was taken from,
// if one was. The caller holds the memory lock; the piece written holds no
// buffer, so it is in no list here.
func (c *Cache) takeLocked(ranges []Range, at []int) ([]byte, *Piece) {
	if n := len(c.free); n > 0 {
		buf := c.free[n-1]
		c.free[n-1] = nil
		c.free = c.free[:n-1]
		return buf, nil
	}
	if c.made.Load() < c.room() {
		c.made.Add(1)
		return make([]byte, c.pieceLength), nil
	}
	var victim *Piece
	for q := range c.holding {
		if q.settled() && c.removable(ranges, q.Id) && (victim == nil || evictsFirst(q, victim, at)) {
			victim = q
		}
	}
	if victim == nil {
		c.made.Add(1)
		return make([]byte, c.pieceLength), nil
	}
	delete(c.holding, victim)
	return victim.mPiece.detachLocked(), victim
}

// giveBackLocked keeps buf for the next first write, at most the capacity's
// worth (room), or lets it go when the cache has made more, or is closed.
// The caller holds the memory lock.
func (c *Cache) giveBackLocked(buf []byte) {
	if c.isClosed.Load() || c.made.Load() > c.room() {
		c.made.Add(-1)
		return
	}
	c.free = append(c.free, buf)
}

func (c *Cache) setLoadPriority(ranges []Range) {
	tor := c.torrent.Load()
	if tor == nil {
		return
	}
	c.muPrio.Lock()
	defer c.muPrio.Unlock()
	over := c.over()
	readers := c.readerList()
	for _, r := range readers {
		if !r.isUse.Load() {
			continue
		}
		if c.isIdInFileBE(ranges, r.getReaderPiece()) {
			continue
		}
		readerPos := r.getReaderPiece()
		readerRAHPos := r.getReaderRAHPiece()
		end := r.getPiecesRange().End
		count := settings.Sets().ConnectionsLimit / len(readers) // max concurrent loading blocks
		limit := 0
		for i := readerPos; i < end && limit < count; i++ {
			if !c.pieces[i].Complete() {
				if i == readerPos {
					tor.Piece(i).SetPriority(torrent.PiecePriorityNow)
				} else if i == readerPos+1 {
					tor.Piece(i).SetPriority(torrent.PiecePriorityNext)
				} else if i > readerPos && i <= readerRAHPos {
					tor.Piece(i).SetPriority(torrent.PiecePriorityReadahead)
				} else if over {
					// Nothing whole to take past 1.25 x: the pieces begun
					// finish, no new one starts until room comes.
					if c.pieces[i].Size() == 0 && tor.PieceState(i).Priority != torrent.PiecePriorityNone {
						tor.Piece(i).SetPriority(torrent.PiecePriorityNone)
					}
				} else if i > readerRAHPos && i <= readerRAHPos+5 && tor.PieceState(i).Priority != torrent.PiecePriorityHigh {
					tor.Piece(i).SetPriority(torrent.PiecePriorityHigh)
				} else if i > readerRAHPos+5 && tor.PieceState(i).Priority != torrent.PiecePriorityNormal {
					tor.Piece(i).SetPriority(torrent.PiecePriorityNormal)
				}
				limit++
			}
		}
	}
}

func (c *Cache) isIdInFileBE(ranges []Range, id int) bool {
	// keep 8/16 MB
	FileRangeNotDelete := int64(c.pieceLength)
	if FileRangeNotDelete < 8<<20 {
		FileRangeNotDelete = 8 << 20
	}

	for _, rng := range ranges {
		ss := int(rng.File.Offset() / c.pieceLength)
		se := int((rng.File.Offset() + FileRangeNotDelete) / c.pieceLength)

		es := int((rng.File.Offset() + rng.File.Length() - FileRangeNotDelete) / c.pieceLength)
		ee := int((rng.File.Offset() + rng.File.Length()) / c.pieceLength)

		if id >= ss && id < se || id > es && id <= ee {
			return true
		}
	}
	return false
}

//////////////////
// Reader section
////////

func (c *Cache) NewReader(file *torrent.File) *Reader {
	return newReader(file, c)
}

func (c *Cache) Readers() int {
	if c == nil {
		return 0
	}
	c.muReaders.Lock()
	defer c.muReaders.Unlock()
	if c.readers == nil {
		return 0
	}
	return len(c.readers)
}

// CloseReader takes r out of the readers, then closes it: outside
// muReaders, as Reader.Close takes the engine's lock (readerList).
func (c *Cache) CloseReader(r *Reader) {
	c.muReaders.Lock()
	delete(c.readers, r)
	c.muReaders.Unlock()
	r.Close()
	safego.Go("cache: clear priority", c.clearPriority)
}

// clearPriority drops the priority of every piece outside the readers'
// ranges. It no longer sleeps a second first, which made every cleaning a
// second long (getRemPieces calls it): muPrio gives the order the sleep was
// there for, and the ranges are read under it.
func (c *Cache) clearPriority() {
	tor := c.torrent.Load()
	if tor == nil {
		return
	}
	c.muPrio.Lock()
	defer c.muPrio.Unlock()
	ranges, _ := c.spots(true)
	for id := range c.pieces {
		if !inRanges(ranges, id) && tor.PieceState(id).Priority != torrent.PiecePriorityNone {
			tor.Piece(id).SetPriority(torrent.PiecePriorityNone)
		}
	}
}

func (c *Cache) GetCapacity() int64 {
	if c == nil {
		return 0
	}
	return c.capacity.Load()
}
