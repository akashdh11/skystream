package server

import (
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"

	"server/log"
	"server/safego"
	"server/settings"
	"server/torr"
	"server/torr/utils"
	"server/web"
)

// DefaultPort is the port the server takes when nothing else is on it.
const DefaultPort = "8090"

var (
	startMu sync.Mutex
	// running is the loopback port of the server this process started, 0
	// while none runs.
	running int
)

// Start brings up the embedded torrent server and returns the loopback port
// it listens on.
//
// It never ends the process. On Android and iOS the server runs inside the
// app, so an os.Exit here ended the app: every failure is returned instead.
//
//   - port "" means DefaultPort. When that port is taken (another app's
//     TorrServer on 8090) and fallback is set, the server listens on a port
//     the system hands out, and the caller builds its URLs from the port
//     returned. Without fallback (the desktop executable, whose launcher
//     picked the port) a taken port is an error.
//   - The listener is bound once and served as it is, so nothing can take the
//     port between a check and the bind.
//   - A second call while a server runs in this process (Android: a new
//     Flutter engine after the old activity finished, with the process kept)
//     returns the running server's port; the token it brings replaces the
//     old one, whose holder is gone.
//
// authToken is the per-launch secret that privileged HTTP endpoints require.
// Passing "" mints an unguessable token that nobody holds, which locks the
// privileged surface rather than opening it.
func Start(pathdb, port, authToken string, roSets, searchWA, fallback bool) (int, error) {
	startMu.Lock()
	defer startMu.Unlock()

	if authToken == "" {
		authToken = web.NewAuthToken()
	}
	if running != 0 {
		settings.SetAuthToken(authToken)
		log.TLogln("Server already running on port", running)
		return running, nil
	}

	settings.Path = pathdb
	if err := settings.InitSets(roSets, searchWA); err != nil {
		return 0, err
	}
	if roSets {
		log.TLogln("Enabled Read-only DB mode!")
	}
	settings.SetAuthToken(authToken)

	if port == "" {
		port = DefaultPort
	}
	log.TLogln("Check web port", port)
	l, err := net.Listen("tcp", net.JoinHostPort(web.LoopbackHost, port))
	if err != nil && fallback {
		log.TLogln("Port", port, "is taken; listening on a free port instead:", err)
		l, err = net.Listen("tcp", net.JoinHostPort(web.LoopbackHost, "0"))
	}
	if err != nil {
		settings.CloseDB()
		return 0, fmt.Errorf("cannot listen on %s:%s: %w", web.LoopbackHost, port, err)
	}
	bound := l.Addr().(*net.TCPAddr).Port
	settings.Port = strconv.Itoa(bound)

	// remove old disk caches; read here, not in the goroutine, which would
	// race with a settings write replacing the settings
	if settings.Sets().UseDisk {
		safego.Go("server: clean the disk cache", cleanCache)
	}
	if err := web.Start(l); err != nil {
		l.Close()
		settings.CloseDB()
		utils.LiftMemoryLimit() // the engine's storage had set it
		return 0, err
	}
	running = bound
	torr.SetShutdownHook(Stop)
	return bound, nil
}

// Port is the loopback port of the running server, 0 while none runs.
func Port() int {
	startMu.Lock()
	defer startMu.Unlock()
	return running
}

func cleanCache() {
	if !settings.Sets().UseDisk || settings.Sets().TorrentsSavePath == "/" || settings.Sets().TorrentsSavePath == "" {
		return
	}

	dirs, err := os.ReadDir(settings.Sets().TorrentsSavePath)
	if err != nil {
		return
	}

	torrs := settings.ListTorrent()

	log.TLogln("Remove unused cache in dir:", settings.Sets().TorrentsSavePath)
	for _, d := range dirs {
		if len(d.Name()) != 40 {
			// Not a hash
			continue
		}

		if !settings.Sets().RemoveCacheOnDrop {
			for _, t := range torrs {
				if d.IsDir() && d.Name() != t.InfoHash.HexString() {
					log.TLogln("Remove unused cache:", d.Name())
					removeAllFiles(filepath.Join(settings.Sets().TorrentsSavePath, d.Name()))
					break
				}
			}
		} else {
			if d.IsDir() {
				log.TLogln("Remove unused cache:", d.Name())
				removeAllFiles(filepath.Join(settings.Sets().TorrentsSavePath, d.Name()))
			}
		}
	}
}

func removeAllFiles(path string) {
	files, err := os.ReadDir(path)
	if err != nil {
		return
	}
	for _, f := range files {
		name := filepath.Join(path, f.Name())
		os.Remove(name)
	}
	os.Remove(path)
}

func WaitServer() string {
	err := web.Wait()
	if err != nil {
		return err.Error()
	}
	return ""
}

// Stop ends the running server and lets a later Start begin again. It takes
// the memory limit away and hands the freed memory back to the system, which
// takes its time: never call it on a thread that draws.
func Stop() {
	startMu.Lock()
	defer startMu.Unlock()
	if running == 0 {
		return
	}
	web.Stop()
	settings.CloseDB()
	utils.LiftMemoryLimit()
	utils.FreeOSMem()
	running = 0
}

// PortBack closes once the home's router no longer hands TorrServer's port on.
// Stop asks for that and doesn't wait: a process that ends right after it does,
// for the mapping carries no lease.
func PortBack() <-chan struct{} { return web.BTS.PortBack() }

func AddTrackers(trackers string) {
	tracks := strings.Split(trackers, ",\n")
	utils.SetDefTrackers(tracks)
}
