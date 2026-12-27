package utils

import (
	"math"
	"runtime/debug"
	"testing"
)

// limit is Go's soft memory limit now; none is the highest number there is.
func limit() int64 { return debug.SetMemoryLimit(-1) }

func TestTheLimitIsTheCachesAndTheHeadroom(t *testing.T) {
	t.Cleanup(LiftMemoryLimit)
	const mib = 1 << 20
	for name, c := range map[string]struct {
		caches []int64
		want   int64
	}{
		"64 MB":                    {[]int64{64 * mib}, 192 * mib},
		"two of 256 MB":            {[]int64{256 * mib, 256 * mib}, 640 * mib},
		"a cache of 0":             {[]int64{0}, 192 * mib},
		"one below 0":              {[]int64{-1}, 192 * mib},
		"one bigger than a device": {[]int64{1 << 50}, 1<<50 + 128*mib},
		"the biggest number":       {[]int64{math.MaxInt64}, math.MaxInt64},
		"two past it":              {[]int64{math.MaxInt64 / 2, math.MaxInt64 / 2}, math.MaxInt64},
	} {
		debug.SetMemoryLimit(1 << 40) // the caches' before
		LimitMemoryFor(c.caches...)
		if got := limit(); got != c.want {
			t.Errorf("%s: the limit is %d, want %d", name, got, c.want)
		}
		LiftMemoryLimit()
		if got := limit(); got != math.MaxInt64 {
			t.Errorf("%s: %d is left after the limit was lifted", name, got)
		}
	}
}
