package torrstor

import (
	"sync"

	"server/torr/storage"
	"server/torr/utils"

	"github.com/anacrolix/torrent/metainfo"
	ts "github.com/anacrolix/torrent/storage"
)

// Storage holds the caches of an engine's torrents, and bounds the process's
// memory by them until the engine ends (Retire).
type Storage struct {
	storage.Storage

	caches   map[metainfo.Hash]*Cache
	capacity int64
	retired  bool
	mu       sync.Mutex
}

func NewStorage(capacity int64) *Storage {
	stor := new(Storage)
	stor.capacity = capacity
	stor.caches = make(map[metainfo.Hash]*Cache)
	stor.limitMemory()
	return stor
}

// limitMemory sets the process's memory limit for the caches open now, or for
// one before the first is. It counts them all: the last film's stays open
// beside the next one's for up to a minute, and a limit below what is alive
// has the collector take half of the processor's time. mu is held.
func (s *Storage) limitMemory() {
	if s.retired {
		return
	}
	sizes := make([]int64, 0, 2)
	for _, ch := range s.caches {
		sizes = append(sizes, ch.capacity.Load())
	}
	if len(sizes) == 0 {
		sizes = append(sizes, s.capacity)
	}
	utils.LimitMemoryFor(sizes...)
}

// Retire: the engine ends, and from now on this storage sets no memory limit,
// whatever still reaches it. The next one's, or none, is in force.
func (s *Storage) Retire() {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.retired = true
}

func (s *Storage) OpenTorrent(info *metainfo.Info, infoHash metainfo.Hash) (ts.TorrentImpl, error) {
	// capFunc := func() (int64, bool) {
	// 	return s.capacity, true
	// }
	s.mu.Lock()
	defer s.mu.Unlock()
	ch := NewCache(s.capacity, s)
	ch.Init(info, infoHash)
	s.caches[infoHash] = ch
	s.limitMemory()
	return ch, nil
	// return ts.TorrentImpl{
	// 	Piece:    ch.Piece,
	// 	Close:    ch.Close,
	// 	Capacity: &capFunc,
	// }, nil
}

// The caches are closed outside the lock: Cache.Close, which the engine also
// calls by itself when it drops a torrent, takes it to forget the cache.
func (s *Storage) CloseHash(hash metainfo.Hash) {
	s.mu.Lock()
	ch, ok := s.caches[hash]
	delete(s.caches, hash)
	s.mu.Unlock()
	if ok {
		ch.Close()
	}
}

func (s *Storage) Close() error {
	s.mu.Lock()
	caches := s.caches
	s.caches = make(map[metainfo.Hash]*Cache)
	s.mu.Unlock()
	for _, ch := range caches {
		ch.Close()
	}
	return nil
}

// forget removes ch from the caches, unless another cache has its hash now.
func (s *Storage) forget(ch *Cache) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.caches[ch.hash] == ch {
		delete(s.caches, ch.hash)
	}
	s.limitMemory()
}

// SetCapacity makes capacity the cache size of every torrent from now on,
// those running included: a cache-only settings write needs no rebuild.
func (s *Storage) SetCapacity(capacity int64) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.capacity = capacity
	for _, ch := range s.caches {
		ch.capacity.Store(capacity)
	}
	s.limitMemory()
}

// Capacity is the cache size a new torrent gets.
func (s *Storage) Capacity() int64 {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.capacity
}

func (s *Storage) GetCache(hash metainfo.Hash) *Cache {
	s.mu.Lock()
	defer s.mu.Unlock()
	if cache, ok := s.caches[hash]; ok {
		return cache
	}
	return nil
}
