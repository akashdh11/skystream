package torrstor

import (
	"math"
	"runtime/debug"
	"testing"

	"github.com/anacrolix/torrent/metainfo"

	"server/torr/utils"
)

// limit is Go's soft memory limit now, in MiB; none is noLimit.
func limit() int64 { return debug.SetMemoryLimit(-1) >> 20 }

const noLimit = math.MaxInt64 >> 20

func open(t *testing.T, s *Storage, hash byte) *Cache {
	t.Helper()
	info := metainfo.Info{Name: "film.bin", PieceLength: 1 << 20, Length: 1 << 20, Pieces: make([]byte, 20)}
	if _, err := s.OpenTorrent(&info, metainfo.Hash{hash}); err != nil {
		t.Fatal(err)
	}
	return s.GetCache(metainfo.Hash{hash})
}

// TestTheLimitCountsEveryOpenCache: for up to a minute the last film's torrent
// stays loaded beside the next one's. With a limit for one cache of the two,
// the collector took half of the processor's time just then, and with it the
// next film's start.
func TestTheLimitCountsEveryOpenCache(t *testing.T) {
	testSets(t)
	t.Cleanup(utils.LiftMemoryLimit)
	s := NewStorage(64 << 20)
	want := func(when string, mib int64) {
		t.Helper()
		if got := limit(); got != mib {
			t.Errorf("%s: the limit is %d MiB, want %d", when, got, mib)
		}
	}
	want("before a torrent is open", 64+128)
	first := open(t, s, 1)
	want("with one", 64+128)
	open(t, s, 2)
	want("with two", 2*64+128)
	s.SetCapacity(100 << 20)
	want("with two of a new size", 2*100+128)
	first.Close()
	want("after one of them", 100+128)
	first.Close()
	want("after its second close", 100+128)
	s.CloseHash(metainfo.Hash{2})
	want("after both", 100+128)
}

// TestAStorageThatEndedSetsNoLimit: an engine may close a torrent after its
// end, and a settings write may reach the storage of an engine that has ended.
// A limit set by then would be nobody's to lift.
func TestAStorageThatEndedSetsNoLimit(t *testing.T) {
	testSets(t)
	t.Cleanup(utils.LiftMemoryLimit)
	s := NewStorage(64 << 20)
	late := open(t, s, 1)
	open(t, s, 2)
	s.Retire()
	utils.LiftMemoryLimit()
	late.Close()
	s.SetCapacity(100 << 20)
	open(t, s, 3)
	s.Close()
	if got := limit(); got != noLimit {
		t.Fatalf("an ended storage set a limit of %d MiB", got)
	}
}
