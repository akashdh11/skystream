package torr

import (
	"context"
	"errors"
	"log"
	"net"
	"sync"
	"sync/atomic"
	"time"

	"github.com/anacrolix/dht/v2"
	"github.com/anacrolix/publicip"
	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/metainfo"

	"server/settings"
	"server/torr/storage/torrstor"
	"server/torr/utils"
	"server/version"
)

type BTServer struct {
	config *torrent.ClientConfig
	client *torrent.Client

	storage *torrstor.Storage

	torrents map[metainfo.Hash]*Torrent

	// dhtConns are the connections the engine's DHT servers read from
	// (disconnect ends those reads).
	dhtConns []net.PacketConn

	// ended closes as the running engine ends, and portBack once no router
	// hands a port on to an ended engine (mapPort).
	ended    chan struct{}
	portBack <-chan struct{}

	// stops counts the server's stops (Stop), and stopped says that no start
	// came after the last one. A settings write takes its time to rebuild the
	// engine, and one whose server has stopped, since or before, must neither
	// start one nor touch the next server's (inLife).
	stops   int
	stopped bool

	// mu guards all of the above: the HTTP handlers read them while adds,
	// expiries, settings writes and a stop change them.
	mu sync.RWMutex
}

var privateIPBlocks []*net.IPNet

// The engine and the public-IP lookups, as variables for the tests.
var (
	newClient    = torrent.NewClient
	getPublicIP4 = publicip.Get4
	getPublicIP6 = publicip.Get6
)

// publicIPTimeout bounds each public-IP lookup: the engine's start, and every
// add and settings write behind it, waits for it.
const publicIPTimeout = 3 * time.Second

// dhtNodes looks up the nodes an engine's DHT begins with: the public ones
// (SetDHTNodesForTest).
var dhtNodes atomic.Pointer[func() ([]dht.Addr, error)]

// SetDHTNodesForTest makes the DHT of every engine started from now on begin
// with the nodes lookup finds, and returns what puts the public ones back. For
// tests only: no product code calls it.
func SetDHTNodesForTest(lookup func() ([]dht.Addr, error)) (restore func()) {
	prev := dhtNodes.Swap(&lookup)
	return func() { dhtNodes.Store(prev) }
}

// nowhere is an address every search of the DHT leaves out: it has no port.
var nowhere = dht.NewAddr(&net.UDPAddr{IP: net.IPv4zero})

// firstNodes gives a DHT server the nodes lookup finds, and nowhere when it
// finds none (no network, a resolver that blocks them): the server's first
// search, told of no node at all, would wait for ever and hold on to the whole
// engine after its end.
func firstNodes(lookup func() ([]dht.Addr, error)) func(network string) dht.StartingNodesGetter {
	return func(string) dht.StartingNodesGetter {
		return func() ([]dht.Addr, error) {
			nodes, err := lookup()
			if err != nil || len(nodes) == 0 {
				log.Println("the DHT found no node to begin with:", err)
				return []dht.Addr{nowhere}, nil
			}
			return nodes, nil
		}
	}
}

func init() {
	public := func() ([]dht.Addr, error) { return dht.GlobalBootstrapAddrs("udp") }
	dhtNodes.Store(&public)

	for _, cidr := range []string{
		"127.0.0.0/8",    // IPv4 loopback
		"10.0.0.0/8",     // RFC1918
		"172.16.0.0/12",  // RFC1918
		"192.168.0.0/16", // RFC1918
		"169.254.0.0/16", // RFC3927 link-local
		"::1/128",        // IPv6 loopback
		"fe80::/10",      // IPv6 link-local
		"fc00::/7",       // IPv6 unique local addr
	} {
		_, block, err := net.ParseCIDR(cidr)
		if err != nil {
			log.Printf("private block %q not parsed: %v", cidr, err)
			continue
		}
		privateIPBlocks = append(privateIPBlocks, block)
	}
}

func NewBTS() *BTServer {
	bts := new(BTServer)
	bts.torrents = make(map[metainfo.Hash]*Torrent)
	none := make(chan struct{})
	close(none)
	bts.portBack = none
	return bts
}

func (bt *BTServer) Connect() error {
	bt.mu.Lock()
	defer bt.mu.Unlock()
	bt.stopped = false
	return bt.connect()
}

// connect starts an engine, and ends one that still runs first: two settings
// writes at once each rebuild it. mu is held.
func (bt *BTServer) connect() error {
	bt.disconnect()
	var err error
	bt.configure(context.TODO())
	bt.client, err = newClient(bt.config)
	bt.torrents = make(map[metainfo.Hash]*Torrent)
	InitApiHelper(bt)
	if err != nil {
		return err
	}
	bt.ended = make(chan struct{})
	if port := bt.client.LocalPort(); port != 0 && !settings.Sets().DisableUPNP {
		bt.portBack = mapPort(port, bt.config.UpnpID, bt.portBack, bt.ended)
	}
	return nil
}

func (bt *BTServer) Disconnect() {
	bt.mu.Lock()
	defer bt.mu.Unlock()
	bt.disconnect()
}

// disconnect ends the engine with all it started and lets go of what it held;
// mu is held.
//
// The engine's own Close leaves its DHT servers running. Each is closed here
// first, and then its read is ended by a deadline in the past: on a uTP socket
// a read ends with a packet or a deadline, never with the socket's close, and
// its goroutine stayed for good. The other way round the DHT panics, for a
// read that fails while its server runs is one, and on a phone that is the end
// of the app.
func (bt *BTServer) disconnect() {
	if bt.storage != nil {
		bt.storage.Retire()
	}
	if bt.client != nil {
		close(bt.ended)
		for _, server := range bt.client.DhtServers() {
			if s, ok := server.(interface{ Close() }); ok {
				s.Close()
			}
		}
		for _, conn := range bt.dhtConns {
			_ = conn.SetReadDeadline(time.Unix(1, 0))
		}
		bt.client.Close()
	}
	running := bt.client != nil
	bt.client, bt.storage, bt.config, bt.dhtConns = nil, nil, nil, nil
	bt.torrents = make(map[metainfo.Hash]*Torrent)
	if running {
		utils.FreeOSMemGC()
	}
}

// Stop ends the engine for good: a settings write still rebuilding it starts
// none after this.
func (bt *BTServer) Stop() {
	bt.mu.Lock()
	defer bt.mu.Unlock()
	bt.stops++
	bt.stopped = true
	bt.disconnect()
}

// PortBack closes once no router hands a port on to this server any more. A
// stop asks for that and doesn't wait: in a process that ends before, the port
// stays mapped for good.
func (bt *BTServer) PortBack() <-chan struct{} {
	bt.mu.RLock()
	defer bt.mu.RUnlock()
	return bt.portBack
}

// errStopped says that the server a change was meant for has stopped since.
var errStopped = errors.New("the server has stopped")

// life is the server's present life, for inLife.
func (bt *BTServer) life() int {
	bt.mu.RLock()
	defer bt.mu.RUnlock()
	return bt.stops
}

// inLife runs change under mu, unless the server is stopped, or was since life
// was read.
func (bt *BTServer) inLife(life int, change func() error) error {
	bt.mu.Lock()
	defer bt.mu.Unlock()
	if bt.stopped || bt.stops != life {
		return errStopped
	}
	return change()
}

func (bt *BTServer) configure(ctx context.Context) {
	blocklist, _ := utils.ReadBlockedIP()
	bt.config = torrent.NewDefaultClientConfig()

	bt.storage = torrstor.NewStorage(settings.Sets().CacheSize)
	bt.config.DefaultStorage = bt.storage

	userAgent := "qBittorrent/4.3.9"
	peerID := "-qB4390-"
	upnpID := "TorrServer/" + version.Version
	cliVers := userAgent

	//	bt.config.AlwaysWantConns = true
	bt.config.Debug = settings.Sets().EnableDebug
	bt.config.DisableIPv6 = !settings.Sets().EnableIPv6
	bt.config.DisableTCP = settings.Sets().DisableTCP
	bt.config.DisableUTP = settings.Sets().DisableUTP
	//	https://github.com/anacrolix/torrent/issues/703
	//  bt.config.DisableWebtorrent = true // TODO: check memory usage
	//  bt.config.DisableWebseeds = false
	bt.config.NoDefaultPortForwarding = true // mapPort does it
	bt.config.NoDHT = settings.Sets().DisableDHT
	bt.config.DhtStartingNodes = firstNodes(*dhtNodes.Load())
	bt.dhtConns = nil
	bt.config.ConfigureAnacrolixDhtServer = func(server *dht.ServerConfig) {
		bt.dhtConns = append(bt.dhtConns, server.Conn)
	}
	bt.config.DisablePEX = settings.Sets().DisablePEX
	bt.config.NoUpload = settings.Sets().DisableUpload
	bt.config.IPBlocklist = blocklist
	bt.config.Bep20 = peerID
	bt.config.PeerID = utils.PeerIDRandom(peerID)
	bt.config.UpnpID = upnpID
	bt.config.HTTPUserAgent = userAgent
	bt.config.ExtendedHandshakeClientVersion = cliVers
	bt.config.EstablishedConnsPerTorrent = settings.Sets().ConnectionsLimit
	bt.config.TotalHalfOpenConns = 500
	// Encryption/Obfuscation
	bt.config.EncryptionPolicy = torrent.EncryptionPolicy{
		ForceEncryption: settings.Sets().ForceEncrypt,
	}
	//	bt.config.HeaderObfuscationPolicy = torrent.HeaderObfuscationPolicy{
	//		RequirePreferred: settings.Sets().ForceEncrypt,
	//		Preferred:        true,
	//	}
	if settings.Sets().DownloadRateLimit > 0 {
		bt.config.DownloadRateLimiter = utils.Limit(settings.Sets().DownloadRateLimit * 1024)
	}
	if settings.Sets().UploadRateLimit > 0 {
		bt.config.UploadRateLimiter = utils.Limit(settings.Sets().UploadRateLimit * 1024)
	}
	if settings.TorAddr != "" {
		log.Println("Set listen addr", settings.TorAddr)
		bt.config.SetListenAddr(settings.TorAddr)
	} else {
		if settings.Sets().PeersListenPort > 0 {
			log.Println("Set listen port", settings.Sets().PeersListenPort)
			bt.config.ListenPort = settings.Sets().PeersListenPort
		} else {
			// lport := 32000
			// for {
			// 	log.Println("Check listen port", lport)
			// 	l, err := net.Listen("tcp", ":"+strconv.Itoa(lport))
			// 	if l != nil {
			// 		l.Close()
			// 	}
			// 	if err == nil {
			// 		break
			// 	}
			// 	lport++
			// }
			// log.Println("Set listen port", lport)
			log.Println("Set listen port to random autoselect (0)")
			bt.config.ListenPort = 0 // lport
		}
	}

	log.Println("Client config:", settings.Sets())

	var err error

	// set public IPv4
	if settings.PubIPv4 != "" {
		if ip4 := net.ParseIP(settings.PubIPv4); ip4.To4() != nil && !isPrivateIP(ip4) {
			bt.config.PublicIp4 = ip4
		}
	}
	if bt.config.PublicIp4 == nil {
		lookup, cancel := context.WithTimeout(ctx, publicIPTimeout)
		bt.config.PublicIp4, err = getPublicIP4(lookup)
		cancel()
		if err != nil {
			log.Printf("error getting public ipv4 address: %v", err)
		}
	}
	if bt.config.PublicIp4 != nil {
		log.Println("PublicIp4:", bt.config.PublicIp4)
	}

	// set public IPv6
	if settings.PubIPv6 != "" {
		if ip6 := net.ParseIP(settings.PubIPv6); ip6.To16() != nil && ip6.To4() == nil && !isPrivateIP(ip6) {
			bt.config.PublicIp6 = ip6
		}
	}
	if bt.config.PublicIp6 == nil && settings.Sets().EnableIPv6 {
		lookup, cancel := context.WithTimeout(ctx, publicIPTimeout)
		bt.config.PublicIp6, err = getPublicIP6(lookup)
		cancel()
		if err != nil {
			log.Printf("error getting public ipv6 address: %v", err)
		}
	}
	if bt.config.PublicIp6 != nil {
		log.Println("PublicIp6:", bt.config.PublicIp6)
	}
}

func (bt *BTServer) GetTorrent(hash torrent.InfoHash) *Torrent {
	bt.mu.RLock()
	defer bt.mu.RUnlock()
	return bt.torrents[hash]
}

func (bt *BTServer) ListTorrents() map[metainfo.Hash]*Torrent {
	bt.mu.RLock()
	defer bt.mu.RUnlock()
	list := make(map[metainfo.Hash]*Torrent, len(bt.torrents))
	for k, v := range bt.torrents {
		list[k] = v
	}
	return list
}

func (bt *BTServer) RemoveTorrent(hash torrent.InfoHash) bool {
	// Close takes the lock itself to delete the entry.
	if torr := bt.GetTorrent(hash); torr != nil {
		return torr.Close()
	}
	return false
}

// engine is the client and storage in force: a settings write replaces both.
func (bt *BTServer) engine() (*torrent.Client, *torrstor.Storage) {
	bt.mu.RLock()
	defer bt.mu.RUnlock()
	return bt.client, bt.storage
}

func isPrivateIP(ip net.IP) bool {
	if ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast() {
		return true
	}

	for _, block := range privateIPBlocks {
		if block.Contains(ip) {
			return true
		}
	}
	return false
}

func getPublicIp4() net.IP {
	ifaces, err := net.Interfaces()
	if err != nil {
		log.Println("Error get public IPv4")
		return nil
	}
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
				if !isPrivateIP(ip) && ip.To4() != nil {
					return ip
				}
			}
		}
	}
	return nil
}

func getPublicIp6() net.IP {
	ifaces, err := net.Interfaces()
	if err != nil {
		log.Println("Error get public IPv6")
		return nil
	}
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
				if !isPrivateIP(ip) && ip.To16() != nil && ip.To4() == nil {
					return ip
				}
			}
		}
	}
	return nil
}
