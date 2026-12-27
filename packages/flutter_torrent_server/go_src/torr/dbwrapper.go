package torr

import (
	"encoding/json"
	"time"

	"server/torr/utils"

	"server/settings"
	"server/torr/state"

	"github.com/anacrolix/torrent/metainfo"
)

type tsFiles struct {
	TorrServer struct {
		Files []*state.TorrentFileStat `json:"Files"`
	} `json:"TorrServer"`
}

func AddTorrentDB(torr *Torrent) {
	meta := torr.Meta()
	t := new(settings.TorrentDB)
	t.TorrentSpec = torr.TorrentSpec
	t.Title = meta.Title
	if meta.Data == "" {
		files := new(tsFiles)
		files.TorrServer.Files = torr.Status().FileStats
		buf, _ := json.Marshal(files)
		t.Data = string(buf)
		torr.Update(func(torr *Torrent) { torr.Data = t.Data })
	} else {
		t.Data = meta.Data
	}
	if utils.CheckImgUrl(meta.Poster) {
		t.Poster = meta.Poster
	}
	t.Size = meta.Size
	if t.Size == 0 && torr.live() {
		t.Size = torr.Torrent.Length()
	}
	t.Timestamp = time.Now().Unix()
	settings.AddTorrent(t)
}

func GetTorrentDB(hash metainfo.Hash) *Torrent {
	list := settings.ListTorrent()
	for _, db := range list {
		if hash == db.InfoHash {
			torr := new(Torrent)
			torr.TorrentSpec = db.TorrentSpec
			torr.Title = db.Title
			torr.Poster = db.Poster
			torr.Timestamp = db.Timestamp
			torr.Size = db.Size
			torr.Data = db.Data
			torr.SetState(state.TorrentInDB)
			return torr
		}
	}
	return nil
}

func RemTorrentDB(hash metainfo.Hash) {
	settings.RemTorrent(hash)
}

func ListTorrentsDB() map[metainfo.Hash]*Torrent {
	ret := make(map[metainfo.Hash]*Torrent)
	list := settings.ListTorrent()
	for _, db := range list {
		torr := new(Torrent)
		torr.TorrentSpec = db.TorrentSpec
		torr.Title = db.Title
		torr.Poster = db.Poster
		torr.Timestamp = db.Timestamp
		torr.Size = db.Size
		torr.Data = db.Data
		torr.SetState(state.TorrentInDB)
		ret[torr.TorrentSpec.InfoHash] = torr
	}
	return ret
}
