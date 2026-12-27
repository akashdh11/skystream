package main

import (
	"flag"
	"fmt"
	"io"
	"log"
	"os"
	"os/signal"
	"syscall"
	"time"

	"server"
	"server/safego"
)

// outliveTheAppsPipes: an app that crashes takes its ends of stdout and stderr
// along, and a log line into them must not end this process before TorrServer
// has stopped.
func outliveTheAppsPipes() { signal.Ignore(syscall.SIGPIPE) }

// appGone gets SIGTERM when one comes, and when the app's end of stdin closes
// (the app is gone, however it went).
func appGone() <-chan os.Signal {
	gone := make(chan os.Signal, 2)
	signal.Notify(gone, syscall.SIGTERM, os.Interrupt)
	safego.Go("app mode: stdin", func() {
		_, _ = io.Copy(io.Discard, os.Stdin)
		gone <- syscall.SIGTERM
	})
	return gone
}

// stopLimit bounds the end of -app mode: neither a stop that hangs nor a router
// that doesn't answer may leave a process of ours behind. The app itself waits
// 3 s before it kills the process.
const stopLimit = 2 * time.Second

// stopTorrServer ends TorrServer in a process that ends right after: it also
// waits until the router no longer hands TorrServer's port on. That mapping
// carries no lease, so one left behind would stay for good.
func stopTorrServer() {
	stopped := make(chan struct{})
	safego.Go("app mode: stop", func() {
		defer close(stopped)
		server.Stop()
		<-server.PortBack()
	})
	select {
	case <-stopped:
	case <-time.After(stopLimit):
		fmt.Fprintln(os.Stderr, "TorrServer took too long to stop")
	}
}

// runApp is the desktops' -app mode: TorrServer for this app, on a port the
// system hands out, which goes to stdout as "TORRSERVER <port>" once it
// answers. It stops, and the process ends, when the app is gone, on SIGTERM,
// or when the server ends by itself (/shutdown).
func runApp(dir, token string) {
	outliveTheAppsPipes()
	port, err := server.Start(dir, "0", token, false, false, false)
	if err != nil {
		fmt.Fprintln(os.Stderr, "TorrServer did not start:", err)
		os.Exit(1)
	}
	// Watched before the app learns the port: from then on it may end anything.
	gone := appGone()
	ended := make(chan string, 1)
	safego.Go("app mode: wait", func() { ended <- server.WaitServer() })
	fmt.Printf("TORRSERVER %d\n", port)
	select {
	case <-gone:
	case <-ended:
	}
	stopTorrServer()
}

func main() {
	port := flag.String("p", "8090", "Port to listen on (loopback only)")
	dbPath := flag.String("d", ".", "Path to database directory")
	appMode := flag.Bool("app", false, "Run TorrServer for the app, on a port of its own")
	flag.Parse()

	// The per-launch token arrives via the environment, never argv: argv is
	// world-readable through `ps` on macOS and Linux.
	authToken := os.Getenv("TORRSERVER_AUTH_TOKEN")
	os.Unsetenv("TORRSERVER_AUTH_TOKEN")

	if *appMode {
		runApp(*dbPath, authToken)
		return
	}

	log.Printf("Starting TorrServer on 127.0.0.1:%s with DB at %s", *port, *dbPath)

	// The launcher picked the port and talks to it, so a taken port is an
	// error here, not a move. This process is TorrServer's own: exiting with
	// status 1 is how the launcher learns the start failed.
	bound, err := server.Start(*dbPath, *port, authToken, false, false, false)
	if err != nil {
		fmt.Fprintln(os.Stderr, "TorrServer did not start:", err)
		os.Exit(1)
	}
	fmt.Printf("Listening on 127.0.0.1:%d\n", bound)

	// Wait until the server stops or encounters an error
	if err := server.WaitServer(); err != "" {
		log.Fatalf("Server error: %s", err)
	}
}
