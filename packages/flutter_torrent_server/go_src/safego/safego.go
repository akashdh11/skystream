// Package safego starts the module's goroutines. On Android and iOS this
// module runs inside the app, and a panic in a goroutine nobody recovers ends
// the app's process: every goroutine the module starts goes through Go.
package safego

import (
	"fmt"
	"runtime/debug"

	"server/log"
)

// Go runs f in a goroutine of its own that recovers a panic and logs
// "safego: <name>: <panic>" with the stack, instead of ending the process.
func Go(name string, f func()) {
	go func() {
		defer func() {
			if r := recover(); r != nil {
				log.TLogln(fmt.Sprintf("safego: %s: %v\n%s", name, r, debug.Stack()))
			}
		}()
		f()
	}()
}
