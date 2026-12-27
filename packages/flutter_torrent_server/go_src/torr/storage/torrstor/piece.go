package torrstor

import (
	"sync/atomic"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/storage"
	"server/settings"
)

type Piece struct {
	storage.PieceImpl `json:"-"`

	Id int `json:"-"`

	// The download writes these while the cache's cleaner and the status
	// read them: Size, Complete, Accessed.
	size     atomic.Int64
	complete atomic.Bool
	accessed atomic.Int64
	// told: the engine has read the piece whole since it was marked so
	// (Completion), and counted it whole with that read.
	told atomic.Bool

	mPiece *MemPiece  `json:"-"`
	dPiece *DiskPiece `json:"-"`

	cache *Cache `json:"-"`
}

func NewPiece(id int, cache *Cache) *Piece {
	p := &Piece{
		Id:    id,
		cache: cache,
	}

	if !settings.Sets().UseDisk {
		p.mPiece = NewMemPiece(p)
	} else {
		p.dPiece = NewDiskPiece(p)
	}
	return p
}

func (p *Piece) WriteAt(b []byte, off int64) (n int, err error) {
	if !settings.Sets().UseDisk {
		return p.mPiece.WriteAt(b, off)
	} else {
		return p.dPiece.WriteAt(b, off)
	}
}

func (p *Piece) ReadAt(b []byte, off int64) (n int, err error) {
	if !settings.Sets().UseDisk {
		return p.mPiece.ReadAt(b, off)
	} else {
		return p.dPiece.ReadAt(b, off)
	}
}

// Size is how much of the piece the cache holds.
func (p *Piece) Size() int64 { return p.size.Load() }

// Complete says whether the piece is whole and verified.
func (p *Piece) Complete() bool { return p.complete.Load() }

// Accessed is when the piece was last read or written, in Unix seconds.
func (p *Piece) Accessed() int64 { return p.accessed.Load() }

// grow adds n bytes written to the piece's size, at most a whole piece. The
// caller holds the piece's own lock, so two writes never interleave here.
func (p *Piece) grow(n int) {
	if p.size.Add(int64(n)) > p.cache.pieceLength {
		p.size.Store(p.cache.pieceLength)
	}
}

func (p *Piece) MarkComplete() error {
	p.told.Store(false)
	p.complete.Store(true)
	return nil
}

func (p *Piece) MarkNotComplete() error {
	p.complete.Store(false)
	return nil
}

func (p *Piece) Completion() storage.Completion {
	complete := p.complete.Load()
	if complete {
		p.told.Store(true)
	}
	return storage.Completion{
		Complete: complete,
		Ok:       true,
	}
}

// settled says the piece is whole and the engine has counted it so: its
// chunks are no longer the engine's to keep, and it asks for them all again
// once the piece reads incomplete. Between the mark and that read, a piece
// whose buffer went would never be asked for again.
func (p *Piece) settled() bool {
	return p.complete.Load() && p.told.Load()
}

func (p *Piece) Release() {
	if !settings.Sets().UseDisk {
		p.mPiece.Release()
	} else {
		p.dPiece.Release()
	}
	p.forgotten()
}

// forgotten tells the torrent the piece's data is gone: no priority of its
// own, and its completion read again, so the engine asks for it anew. It
// takes the engine's lock: never under the cache's memory lock.
func (p *Piece) forgotten() {
	if tor := p.cache.torrent.Load(); !p.cache.isClosed.Load() && tor != nil {
		tor.Piece(p.Id).SetPriority(torrent.PiecePriorityNone)
		tor.Piece(p.Id).UpdateCompletion()
	}
}
