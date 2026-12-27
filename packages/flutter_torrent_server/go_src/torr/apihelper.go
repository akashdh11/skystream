package torr

import (
	"errors"
	"io"
	"os"
	"path/filepath"
	"sort"
	"sync/atomic"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/metainfo"

	"server/log"
	"server/safego"
	sets "server/settings"
)

// btsPtr is the server's BTServer. Connect stores it, while the handlers read
// it, and a settings write connects again.
var btsPtr atomic.Pointer[BTServer]

func InitApiHelper(bt *BTServer) {
	btsPtr.Store(bt)
}

func LoadTorrent(tor *Torrent) *Torrent {
	if tor.TorrentSpec == nil {
		return nil
	}
	tr, err := NewTorrent(tor.TorrentSpec, btsPtr.Load())
	if err != nil {
		return nil
	}
	if !tr.WaitInfo() {
		return nil
	}
	meta := tor.Meta()
	tr.Update(func(tr *Torrent) {
		tr.Title = meta.Title
		tr.Poster = meta.Poster
		tr.Data = meta.Data
	})
	return tr
}

func AddTorrent(spec *torrent.TorrentSpec, title, poster string, data string) (*Torrent, error) {
	torr, err := NewTorrent(spec, btsPtr.Load())
	if err != nil {
		log.TLogln("error add torrent:", err)
		return nil, err
	}

	torDB := GetTorrentDB(spec.InfoHash)

	torr.Update(func(torr *Torrent) {
		if torr.Title == "" {
			torr.Title = title
			if title == "" && torDB != nil {
				torr.Title = torDB.Title
			}
			if torr.Title == "" && torr.live() && torr.Torrent.Info() != nil {
				torr.Title = torr.Info().Name
			}
		}
		if torr.Poster == "" {
			torr.Poster = poster
			if torr.Poster == "" && torDB != nil {
				torr.Poster = torDB.Poster
			}
		}
		if torr.Data == "" {
			torr.Data = data
			if torr.Data == "" && torDB != nil {
				torr.Data = torDB.Data
			}
		}
	})

	return torr, nil
}

func SaveTorrentToDB(torr *Torrent) {
	log.TLogln("save to db:", torr.Hash())
	AddTorrentDB(torr)
}

func GetTorrent(hashHex string) *Torrent {
	hash := metainfo.NewHashFromHex(hashHex)
	bts := btsPtr.Load()
	tor := bts.GetTorrent(hash)
	if tor != nil {
		tor.AddExpiredTime(time.Minute)
		return tor
	}

	tr := GetTorrentDB(hash)
	if tr != nil {
		tor = tr
		meta := tor.Meta()
		safego.Go("torrent: load from the database", func() {
			log.TLogln("New torrent", tor.Hash())
			tr, _ := NewTorrent(tor.TorrentSpec, bts)
			if tr != nil {
				tr.Update(func(tr *Torrent) {
					tr.Title = meta.Title
					tr.Poster = meta.Poster
					tr.Data = meta.Data
					tr.Size = meta.Size
					tr.Timestamp = meta.Timestamp
				})
				tr.GotInfo()
			}
		})
	}
	return tor
}

func SetTorrent(hashHex, title, poster, data string) *Torrent {
	hash := metainfo.NewHashFromHex(hashHex)
	torr := btsPtr.Load().GetTorrent(hash)
	torrDb := GetTorrentDB(hash)

	if title == "" && torr == nil && torrDb != nil {
		torr = GetTorrent(hashHex)
		torr.GotInfo()
		if torr.live() && torr.Torrent.Info() != nil {
			title = torr.Info().Name
		}
	}

	if torr != nil {
		if title == "" && torr.live() && torr.Torrent.Info() != nil {
			title = torr.Info().Name
		}
		torr.Update(func(torr *Torrent) {
			torr.Title = title
			torr.Poster = poster
			torr.Data = data
		})
	}

	if torrDb != nil {
		torrDb.Title = title
		torrDb.Poster = poster
		torrDb.Data = data
		AddTorrentDB(torrDb)
	}
	if torr != nil {
		return torr
	} else {
		return torrDb
	}
}

func RemTorrent(hashHex string) {
	if sets.ReadOnly {
		return
	}
	hash := metainfo.NewHashFromHex(hashHex)
	if btsPtr.Load().RemoveTorrent(hash) {
		if sets.Sets().UseDisk && hashHex != "" && hashHex != "/" {
			name := filepath.Join(sets.Sets().TorrentsSavePath, hashHex)
			ff, _ := os.ReadDir(name)
			for _, f := range ff {
				os.Remove(filepath.Join(name, f.Name()))
			}
			err := os.Remove(name)
			if err != nil {
				log.TLogln("Error remove cache:", err)
			}
		}
	}
	RemTorrentDB(hash)
}

func ListTorrent() []*Torrent {
	btlist := btsPtr.Load().ListTorrents()
	dblist := ListTorrentsDB()

	for hash, t := range dblist {
		if _, ok := btlist[hash]; !ok {
			btlist[hash] = t
		}
	}
	var ret []*Torrent
	metas := make(map[*Torrent]Meta, len(btlist))

	for _, t := range btlist {
		ret = append(ret, t)
		metas[t] = t.Meta()
	}

	sort.Slice(ret, func(i, j int) bool {
		a, b := metas[ret[i]], metas[ret[j]]
		if a.Timestamp != b.Timestamp {
			return a.Timestamp > b.Timestamp
		} else {
			return a.Title > b.Title
		}
	})

	return ret
}

func DropTorrent(hashHex string) {
	hash := metainfo.NewHashFromHex(hashHex)
	btsPtr.Load().RemoveTorrent(hash)
}

// SetSettings makes set the settings in force. A write that changes only
// what the running cache takes as it is (hotOnly) reaches the running engine
// and keeps every torrent; any other write drops every torrent and rebuilds
// the engine, retrying its start (rebuild).
func SetSettings(set *sets.BTSets) {
	if sets.ReadOnly {
		return
	}
	bts := btsPtr.Load()
	life := bts.life()
	prev := sets.Sets()
	sets.SetBTSets(set)
	if prev != nil && hotOnly(*prev, *set) {
		if _, stor := bts.engine(); stor != nil {
			stor.SetCapacity(set.CacheSize)
		}
		log.TLogln("cache settings applied to the running engine")
		return
	}
	rebuild(bts, life, "set settings")
}

func SetDefSettings() {
	if sets.ReadOnly {
		return
	}
	bts := btsPtr.Load()
	life := bts.life()
	sets.SetDefaultConfig()
	rebuild(bts, life, "set default settings")
}

// hotOnly says whether b differs from a only in the cache's size, its
// read-ahead and the preload: the storage takes a new size as it runs, and
// the other two are read from the settings at each use.
func hotOnly(a, b sets.BTSets) bool {
	a.CacheSize, a.ReaderReadAHead, a.PreloadCache = b.CacheSize, b.ReaderReadAHead, b.PreloadCache
	return a == b
}

// connectTries and connectGap bound rebuild's retries of the engine's start:
// the old engine's listening port can take a moment to come free.
const connectTries = 30

var connectGap = time.Second

// setConnectGapForTest makes the retries' gap d and returns what puts it back.
func setConnectGapForTest(d time.Duration) (restore func()) {
	prev := connectGap
	connectGap = d
	return func() { connectGap = prev }
}

// rebuild drops every torrent and starts the engine again with the settings
// in force, up to connectTries times, connectGap apart, logging each failure.
// It ends where it is once the server has stopped (life is over).
func rebuild(bts *BTServer, life int, what string) {
	log.TLogln("drop all torrents")
	dropAllTorrent()
	time.Sleep(time.Second * 1)
	log.TLogln("disconect")
	if err := bts.inLife(life, func() error { bts.disconnect(); return nil }); err != nil {
		log.TLogln(what, "given up:", err)
		return
	}
	log.TLogln("connect")
	for try := 1; ; try++ {
		err := bts.inLife(life, bts.connect)
		if err == nil {
			break
		}
		if errors.Is(err, errStopped) {
			log.TLogln(what, "given up:", err)
			return
		}
		log.TLogln("connect after", what, "failed, try", try, "of", connectTries, ":", err)
		if try == connectTries {
			break
		}
		time.Sleep(connectGap)
	}
	time.Sleep(time.Second * 1)
	log.TLogln("end", what)
}

func dropAllTorrent() {
	for _, torr := range btsPtr.Load().ListTorrents() {
		torr.drop()
		<-torr.closed
	}
}

// shutdownHook is how the running server stops itself on /shutdown (set by
// server.Start): its engine, its listener and its database, so that a later
// start begins again.
var shutdownHook atomic.Pointer[func()]

// SetShutdownHook makes stop what /shutdown runs.
func SetShutdownHook(stop func()) {
	shutdownHook.Store(&stop)
}

func Shutdown() {
	log.TLogln("Received shutdown. Quit")
	if stop := shutdownHook.Load(); stop != nil {
		(*stop)()
		return
	}
	btsPtr.Load().Stop()
	sets.CloseDB()
}

func WriteStatus(w io.Writer) {
	if client, _ := btsPtr.Load().engine(); client != nil {
		client.WriteStatus(w)
	}
}

func Preload(torr *Torrent, index int) {
	cache := float32(sets.Sets().CacheSize)
	preload := float32(sets.Sets().PreloadCache)
	size := int64((cache / 100.0) * preload)
	if size <= 0 {
		return
	}
	if size > sets.Sets().CacheSize {
		size = sets.Sets().CacheSize
	}
	torr.Preload(index, size)
}
