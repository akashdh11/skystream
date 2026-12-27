package web

import (
	"errors"
	"net"
	"net/http"
	"sort"
	"time"

	"github.com/gin-contrib/location"
	"github.com/gin-gonic/gin"

	"server/log"
	"server/safego"
	"server/torr"
	"server/version"
	"server/web/api"
)

// LoopbackHost is the only interface the HTTP API is ever bound to.
const LoopbackHost = "127.0.0.1"

var (
	BTS        = torr.NewBTS()
	waitChan   = make(chan error)
	httpServer *http.Server
	running    *requests
)

//	@title			Swagger Torrserver API
//	@version		{version.Version}
//	@description	Torrent streaming server.

//	@license.name	GPL 3.0

//	@BasePath	/

//	@securityDefinitions.basic	BasicAuth

// @externalDocs.description	OpenAPI
// @externalDocs.url			https://swagger.io/resources/open-api/
//
// Start serves the API on l, which the caller bound on LoopbackHost: a bare
// ":port" listens on every interface, and put the user's torrent library on
// the cafe, hotel or office Wi-Fi for anyone who scanned the subnet. The
// engine's start failing is returned, never the end of the process.
func Start(l net.Listener) error {
	log.TLogln("Start TorrServer " + version.Version + " torrent " + version.GetTorrentVersion())
	ips := getLocalIps()
	if len(ips) > 0 {
		log.TLogln("Local IPs:", ips)
	}
	err := BTS.Connect()
	if err != nil {
		log.TLogln("BTS.Connect() error!", err)
		return err
	}

	gin.SetMode(gin.ReleaseMode)

	running = &requests{Handler: newRouter()}
	httpServer = &http.Server{
		Addr:    l.Addr().String(),
		Handler: running,
	}
	srv := httpServer
	safego.Go("web: serve", func() { serve(srv, l) })
	return nil
}

// relistenTries is how many times in a row the server listens again after
// serving failed; relistenGap is the wait before each.
const relistenTries = 3

var relistenGap = time.Second

// serve runs srv on l until Stop. When serving fails while the server should
// still run (iOS takes a suspended app's listening socket back), it listens
// again on the same address, up to relistenTries times in a row, relistenGap
// apart; a listener that then serves a while starts the count again.
func serve(srv *http.Server, l net.Listener) {
	addr := l.Addr().String()
	log.TLogln("Start http server at", addr)
	err := srv.Serve(l)
	for failures := 0; !errors.Is(err, http.ErrServerClosed) && failures < relistenTries; {
		log.TLogln("http server stopped:", err, "- listening again on", addr)
		time.Sleep(relistenGap)
		next, lerr := net.Listen("tcp", addr)
		if lerr != nil {
			err = lerr
			failures++
			continue
		}
		began := time.Now()
		err = srv.Serve(next)
		if time.Since(began) < 10*relistenGap {
			failures++
		} else {
			failures = 0
		}
	}
	if errors.Is(err, http.ErrServerClosed) {
		err = nil
	}
	select {
	case waitChan <- err:
	default:
	}
}

// newRouter builds the HTTP API. Split out of Start so the guards and the
// route table can be exercised without a torrent engine or a database.
func newRouter() *gin.Engine {
	// No CORS middleware. This server has no browser client; the previous
	// AllowAllOrigins configuration handed "Access-Control-Allow-Origin: *"
	// to any page the user happened to have open, which could then read the
	// whole torrent library. loopbackGuard replaces it with something
	// stricter: a foreign Origin, or a Host that is not loopback, is refused
	// outright rather than merely being denied the response.
	route := gin.New()
	route.Use(log.WebLogger(), gin.Recovery(), loopbackGuard, location.Default())

	// Liveness probe only: returns a static version string and no user data.
	// It stays unauthenticated so a launcher can detect a live server before
	// it knows that server's token.
	route.GET("/echo", echo)

	// The open group is not unguarded: openGuard marks a request that carries
	// no valid token, and the streaming handlers then refuse to add a torrent
	// the user never asked for. See auth.go.
	api.SetupRoute(route.Group("", openGuard), route.Group("", tokenGuard))
	return route
}

func Wait() error {
	return <-waitChan
}

// lastRequests is how long Stop waits for the requests that still run.
const lastRequests = time.Second

// Stop ends the API and the engine behind it, and returns when both have ended.
func Stop() {
	if httpServer != nil {
		httpServer.Close()
		httpServer = nil
	}
	BTS.Stop() // the streams end with it
	if running != nil {
		if !running.end(lastRequests) {
			log.TLogln("a request still runs after the stop")
		}
		running = nil
	}
}

// echo godoc
//
//	@Summary		Tests server status
//	@Description	Tests whether server is alive or not
//
//	@Tags			API
//
//	@Produce		plain
//	@Success		200	{string}	string	"Server version"
//	@Router			/echo [get]
func echo(c *gin.Context) {
	c.String(200, "%v", version.Version)
}

func getLocalIps() []string {
	ifaces, err := net.Interfaces()
	if err != nil {
		log.TLogln("Error get local IPs")
		return nil
	}
	var list []string
	for _, i := range ifaces {
		addrs, _ := i.Addrs()
		if i.Flags&net.FlagUp == net.FlagUp {
			for _, addr := range addrs {
				var ip net.IP
				switch v := addr.(type) {
				case *net.IPNet:
					ip = v.IP
				case *net.IPAddr:
					ip = v.IP
				}
				if !ip.IsLoopback() && !ip.IsLinkLocalUnicast() && !ip.IsLinkLocalMulticast() {
					list = append(list, ip.String())
				}
			}
		}
	}
	sort.Strings(list)
	return list
}
