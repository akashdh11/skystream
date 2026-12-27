package utils

import (
	"sync"

	"server/safego"
)

func ParallelFor(begin, end int, fn func(i int)) {
	var wg sync.WaitGroup
	wg.Add(end - begin)
	for i := begin; i < end; i++ {
		safego.Go("parallel", func() {
			// Deferred: a panic in fn must not leave Wait waiting.
			defer wg.Done()
			fn(i)
		})
	}
	wg.Wait()
}
