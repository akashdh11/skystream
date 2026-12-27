package utils

import (
	"math"
	"runtime"
	"runtime/debug"
)

// headroom is what the process may hold beside TorrServer's caches: its own
// structures, and the garbage of the time between two collections.
const headroom = 128 << 20

// defaultCache is the size of a cache whose settings name none
// (settings.SetBTSets).
const defaultCache = 64 << 20

// LimitMemoryFor bounds the process's memory by the sizes of the caches it
// holds and a headroom. Without a limit Go's heap grows to twice what is alive
// before it is collected, by a full cache once more. The limit is Go's soft
// one, for all of the process, and nothing else sets it.
func LimitMemoryFor(caches ...int64) {
	limit := int64(headroom)
	for _, size := range caches {
		if size <= 0 {
			size = defaultCache
		}
		limit += min(size, math.MaxInt64-limit)
	}
	debug.SetMemoryLimit(limit)
}

// LiftMemoryLimit takes the limit away.
func LiftMemoryLimit() { debug.SetMemoryLimit(math.MaxInt64) }

func FreeOSMem() {
	debug.FreeOSMemory()
}

func FreeOSMemGC() {
	runtime.GC()
	debug.FreeOSMemory()
}
