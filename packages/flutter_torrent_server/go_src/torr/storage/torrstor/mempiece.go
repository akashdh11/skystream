package torrstor

import (
	"io"
	"sync"
	"time"

	"server/safego"
)

// MemPiece is a piece in memory. Its buffer comes from the cache at the
// piece's first write and goes back to it at the release (Cache.attach,
// giveBackLocked): the cache's memory lock is taken before a piece's own,
// never after.
type MemPiece struct {
	piece *Piece

	buffer []byte
	mu     sync.RWMutex
}

func NewMemPiece(p *Piece) *MemPiece {
	return &MemPiece{piece: p}
}

func (p *MemPiece) WriteAt(b []byte, off int64) (n int, err error) {
	p.mu.Lock()
	defer p.mu.Unlock()

	for p.buffer == nil {
		// Unlocked for the cache, which may take another piece's buffer.
		p.mu.Unlock()
		p.piece.cache.attach(p)
		p.mu.Lock()
	}
	n = copy(p.buffer[off:], b[:])
	p.piece.grow(n)
	p.piece.accessed.Store(time.Now().Unix())
	return
}

func (p *MemPiece) ReadAt(b []byte, off int64) (n int, err error) {
	p.mu.RLock()
	defer p.mu.RUnlock()

	size := len(b)
	if size+int(off) > len(p.buffer) {
		size = len(p.buffer) - int(off)
		if size < 0 {
			size = 0
		}
	}
	if len(p.buffer) < int(off) || len(p.buffer) < int(off)+size {
		return 0, io.EOF
	}
	n = copy(b, p.buffer[int(off) : int(off)+size][:])
	p.piece.accessed.Store(time.Now().Unix())
	if int64(len(b))+off >= p.piece.size.Load() {
		safego.Go("cache: clean", p.piece.cache.cleanPieces)
	}
	if n == 0 {
		return 0, io.EOF
	}
	return n, nil
}

// Release gives the piece's buffer back to the cache.
func (p *MemPiece) Release() {
	c := p.piece.cache
	c.muMem.Lock()
	defer c.muMem.Unlock()
	if buf := p.detachLocked(); buf != nil {
		delete(c.holding, p.piece)
		c.giveBackLocked(buf)
	}
}

// detachLocked takes the piece's buffer away, and its size and completion
// with it. The caller holds the cache's memory lock.
func (p *MemPiece) detachLocked() []byte {
	p.mu.Lock()
	defer p.mu.Unlock()
	buf := p.buffer
	p.buffer = nil
	p.piece.size.Store(0)
	p.piece.complete.Store(false)
	p.piece.told.Store(false)
	return buf
}
