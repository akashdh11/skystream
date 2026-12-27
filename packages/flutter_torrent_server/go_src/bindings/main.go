// Package torrServer is the binding of the Go library gomobile builds for
// Android and iOS: TorrServer, in the app's own process.
package torrServer

import (
	"io"
	"log"
	"sync"

	enginelog "github.com/anacrolix/log"

	server "server"
)

// keepQuiet drops what the server and its engine log. In an app that is the
// system's own log, which every bug report of the device takes along, and theirs
// names each torrent somebody watches and the addresses of the device. A failure to
// start is returned, and Go writes a crash itself; what safego catches is lost.
//
// Not in an init: gomobile's own, which points them at the system's log, may run
// after it. Once a process: the engine reads its handlers with no lock, so a
// start that wrote them again would race with one beside it, and with the server
// that runs.
func keepQuiet() {
	quiet.Do(func() {
		log.SetOutput(io.Discard)
		enginelog.DefaultHandler = enginelog.DiscardHandler
		enginelog.Default.SetHandlers(enginelog.DiscardHandler)
	})
}

var quiet sync.Once

// StartTorrentServer starts the embedded server on loopback and returns its
// port: 8090 when it is free, otherwise one the system hands out (another
// app's TorrServer may hold 8090). A second call in the same process returns
// the running server's port and makes authToken the one its privileged
// endpoints accept. A failure is returned, never the end of the app.
//
// gomobile: Java `long startTorrentServer(String, String) throws Exception`;
// Objective-C `BOOL TorrServerStartTorrentServer(NSString*, NSString*, long*, NSError**)`.
//
// authToken is the per-launch secret the host app must present on privileged
// HTTP endpoints (see web.TokenHeader). Generate a fresh unguessable value per
// launch on the host side and keep it in process memory only. Passing "" locks
// the privileged endpoints instead of opening them.
func StartTorrentServer(pathdb, authToken string) (int, error) {
	keepQuiet()
	return server.Start(pathdb, "", authToken, false, false, true)
}

// Port is the running server's port, 0 while none runs.
func Port() int {
	return server.Port()
}

func WaitTorrentServer() {
	server.WaitServer()
}

func StopTorrentServer() {
	server.Stop()
}

func AddTrackers(trackers string) {
	server.AddTrackers(trackers)
}
