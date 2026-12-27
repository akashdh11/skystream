package torr

import (
	"errors"
	"log"
	"net/url"
	"sync"
	"time"

	alog "github.com/anacrolix/log"
	"github.com/anacrolix/upnp"

	"server/safego"
	"server/settings"
)

// findRouters looks for the home's routers (UPnP), two seconds long; a
// variable for the tests.
var findRouters = func(logger alog.Logger) []upnp.Device {
	return upnp.Discover(0, 2*time.Second, logger)
}

// mapPort has the home's routers hand port on to this device, for TCP and UDP,
// until ended closes, so that peers outside can reach the engine. The channel
// it returns closes once none does any more. before is that of the engine
// before this one: its port goes first, for the two may be the same.
//
// The engine can do this itself, and is told not to (configure). It looked at
// its port only once it had found a router: closed by then, it had none, and
// asked for port 0, which in UPnP is every port nobody else has. And what a
// router granted after its close, it never gave back. None of it had a lease,
// so it stayed for good.
func mapPort(port int, name string, before, ended <-chan struct{}) (back <-chan struct{}) {
	// The library's log names the router's address: for debugging alone.
	level := alog.Disabled
	if settings.Sets().EnableDebug {
		level = alog.Debug
	}
	find, logger := findRouters, alog.Default.WithFilterLevel(level)

	done := make(chan struct{})
	safego.Go("engine: its port", func() {
		defer close(done)
		<-before
		found := make(chan []upnp.Device, 1)
		safego.Go("engine: find the router", func() { found <- find(logger) })
		select {
		case <-ended:
		case routers := <-found:
			var all sync.WaitGroup
			for _, router := range routers {
				for _, protocol := range []upnp.Protocol{upnp.TCP, upnp.UDP} {
					all.Add(1)
					safego.Go("engine: its port on a router", func() {
						defer all.Done()
						mapOn(router, protocol, port, name, ended)
					})
				}
			}
			all.Wait()
		}
	})
	return done
}

// mapOn has router hand port on for protocol until ended closes.
func mapOn(router upnp.Device, protocol upnp.Protocol, port int, name string, ended <-chan struct{}) {
	_, err := router.AddPortMapping(protocol, port, port, name, 0)
	var unanswered *url.Error
	switch {
	case err == nil:
		log.Println("the router hands on port", port, protocol)
	case errors.As(err, &unanswered):
		// It may have done it all the same.
		log.Println("no answer from the router for port", port, protocol)
	default:
		// Its own no. The port may be another device's, whose mapping isn't
		// ours to end.
		log.Println("the router doesn't hand on port", port, protocol)
		return
	}
	<-ended
	if err := router.DeletePortMapping(protocol, port); err != nil {
		log.Printf("the router may still hand on port %d %s: %T", port, protocol, err)
	}
}
