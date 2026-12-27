package settings

import (
	"encoding/json"
	"io"
	"io/fs"
	"path/filepath"
	"strings"
	"sync/atomic"

	"server/log"
	"server/safego"
)

type BTSets struct {
	// Cache
	CacheSize       int64 // in byte, def 64 MB
	ReaderReadAHead int   // in percent, 5%-100%, [...S__X__E...] [S-E] not clean
	PreloadCache    int   // in percent

	// Disk
	UseDisk           bool
	TorrentsSavePath  string
	RemoveCacheOnDrop bool

	// Torrent
	ForceEncrypt             bool
	RetrackersMode           int  // 0 - don`t add, 1 - add retrackers (def), 2 - remove retrackers 3 - replace retrackers
	TorrentDisconnectTimeout int  // in seconds
	EnableDebug              bool // debug logs

	// DLNA
	EnableDLNA   bool
	FriendlyName string

	// BT Config
	EnableIPv6        bool
	DisableTCP        bool
	DisableUTP        bool
	DisableUPNP       bool
	DisableDHT        bool
	DisablePEX        bool
	DisableUpload     bool
	DownloadRateLimit int // in kb, 0 - inf
	UploadRateLimit   int // in kb, 0 - inf
	ConnectionsLimit  int
	PeersListenPort   int
}

func (v *BTSets) String() string {
	buf, _ := json.Marshal(v)
	return string(buf)
}

// btsets holds the settings in force. A write stores a new value; nothing
// writes through the pointer Sets returns, which every goroutine may be
// reading.
var btsets atomic.Pointer[BTSets]

// Sets is the settings in force (nil before InitSets). Read it, never write
// through it: SetBTSets stores a new value.
func Sets() *BTSets {
	return btsets.Load()
}

// SetBTSets makes sets, which the caller hands over and no longer writes, the
// settings in force and saves them.
func SetBTSets(sets *BTSets) {
	if ReadOnly {
		return
	}
	// failsafe checks (use defaults)
	if sets.CacheSize == 0 {
		sets.CacheSize = 64 * 1024 * 1024
	}
	if sets.ConnectionsLimit == 0 {
		sets.ConnectionsLimit = 25
	}
	if sets.TorrentDisconnectTimeout == 0 {
		sets.TorrentDisconnectTimeout = 30
	}

	if sets.ReaderReadAHead < 5 {
		sets.ReaderReadAHead = 5
	}
	if sets.ReaderReadAHead > 100 {
		sets.ReaderReadAHead = 100
	}

	if sets.PreloadCache < 0 {
		sets.PreloadCache = 0
	}
	if sets.PreloadCache > 100 {
		sets.PreloadCache = 100
	}

	if sets.TorrentsSavePath == "" {
		sets.UseDisk = false
	} else if sets.UseDisk {
		base := sets.TorrentsSavePath
		safego.Go("settings: find .tsc", func() {
			findTSC(base)
		})
	}

	btsets.Store(sets)
	buf, err := json.Marshal(sets)
	if err != nil {
		log.TLogln("Error marshal btsets", err)
		return
	}
	tdb.Set("Settings", "BitTorr", buf)
}

// findTSC looks under base for a ".tsc" directory and, when one is there and
// the settings still name base, uses it as the cache directory for this run
// (not saved).
func findTSC(base string) {
	_ = filepath.WalkDir(base, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() && strings.ToLower(d.Name()) == ".tsc" {
			cur := btsets.Load()
			if cur == nil || cur.TorrentsSavePath != base {
				return io.EOF
			}
			next := *cur
			next.TorrentsSavePath = path
			btsets.CompareAndSwap(cur, &next)
			log.TLogln("Find directory \"" + path + "\", use as cache dir")
			return io.EOF
		}
		if d.IsDir() && strings.HasPrefix(d.Name(), ".") {
			return filepath.SkipDir
		}
		return nil
	})
}

func SetDefaultConfig() {
	sets := new(BTSets)
	sets.CacheSize = 64 * 1024 * 1024 // 64 MB
	sets.PreloadCache = 50
	sets.ConnectionsLimit = 25
	sets.RetrackersMode = 1
	sets.TorrentDisconnectTimeout = 30
	sets.ReaderReadAHead = 95 // 95%
	btsets.Store(sets)
	if !ReadOnly {
		buf, err := json.Marshal(sets)
		if err != nil {
			log.TLogln("Error marshal btsets", err)
			return
		}
		tdb.Set("Settings", "BitTorr", buf)
	}
}

func loadBTSets() {
	buf := tdb.Get("Settings", "BitTorr")
	if len(buf) > 0 {
		sets := new(BTSets)
		err := json.Unmarshal(buf, sets)
		if err == nil {
			if sets.ReaderReadAHead < 5 {
				sets.ReaderReadAHead = 5
			}
			btsets.Store(sets)
			return
		}
		log.TLogln("Error unmarshal btsets", err)
	}

	SetDefaultConfig()
}
