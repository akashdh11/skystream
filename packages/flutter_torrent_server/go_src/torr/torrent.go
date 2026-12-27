package torr

import (
	"errors"
	"sync"
	"sync/atomic"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/metainfo"

	"server/log"
	"server/safego"
	"server/settings"
	"server/torr/state"
	cacheSt "server/torr/storage/state"
	"server/torr/storage/torrstor"
	"server/torr/utils"
)

// Torrent is one torrent the server holds. Once it is in the server's map the
// HTTP handlers, its own watch and the settings writes all reach it from
// goroutines of their own, so every field another goroutine changes is
// guarded: the metadata (Title, Poster, Data, Timestamp, Size) and the figures
// under muTorrent (write the metadata through Update, read it through Meta),
// the state, the cache and the expiry as atomics.
type Torrent struct {
	Title  string
	Poster string
	Data   string
	*torrent.TorrentSpec

	stat      atomic.Int32 // a state.TorrentStat: State, SetState
	Timestamp int64
	Size      int64

	// The engine's torrent: set by NewTorrent before the torrent is shared and
	// never changed, so its promoted methods are safe to call; dropped says
	// whether it still runs (live).
	*torrent.Torrent
	dropped   atomic.Bool
	muTorrent sync.Mutex

	bt    *BTServer
	cache atomic.Pointer[torrstor.Cache]

	lastTimeSpeed       time.Time
	DownloadSpeed       float64
	UploadSpeed         float64
	BytesReadUsefulData int64
	BytesWrittenData    int64

	PreloadSize    int64
	PreloadedBytes int64

	DurationSeconds float64
	BitRate         string

	expiredTime atomic.Int64 // unix nanoseconds

	closed <-chan struct{}

	progressTicker *time.Ticker
}

// Meta is a torrent's metadata, read at once.
type Meta struct {
	Title, Poster, Data string
	Timestamp, Size     int64
}

// Meta reads the metadata under the torrent's lock.
func (t *Torrent) Meta() Meta {
	t.muTorrent.Lock()
	defer t.muTorrent.Unlock()
	return Meta{Title: t.Title, Poster: t.Poster, Data: t.Data, Timestamp: t.Timestamp, Size: t.Size}
}

// Update changes the metadata under the torrent's lock. change must not call
// a method of the torrent that takes it (Meta, Update, Status).
func (t *Torrent) Update(change func(t *Torrent)) {
	t.muTorrent.Lock()
	defer t.muTorrent.Unlock()
	change(t)
}

// State is the torrent's state.
func (t *Torrent) State() state.TorrentStat {
	return state.TorrentStat(t.stat.Load())
}

// SetState sets the torrent's state.
func (t *Torrent) SetState(s state.TorrentStat) {
	t.stat.Store(int32(s))
}

// live says whether the engine's torrent is there and not dropped.
func (t *Torrent) live() bool {
	return t.Torrent != nil && !t.dropped.Load()
}

func NewTorrent(spec *torrent.TorrentSpec, bt *BTServer) (*Torrent, error) {
	// https://github.com/anacrolix/torrent/issues/747
	if bt == nil {
		return nil, errors.New("BT client not connected")
	}
	client, _ := bt.engine()
	if client == nil {
		return nil, errors.New("BT client not connected")
	}
	switch settings.Sets().RetrackersMode {
	case 1:
		spec.Trackers = append(spec.Trackers, [][]string{utils.GetDefTrackers()}...)
	case 2:
		spec.Trackers = nil
	case 3:
		spec.Trackers = [][]string{utils.GetDefTrackers()}
	}

	trackers := utils.GetTrackerFromFile()
	if len(trackers) > 0 {
		spec.Trackers = append(spec.Trackers, [][]string{trackers}...)
	}

	goTorrent, _, err := client.AddTorrentSpec(spec)
	if err != nil {
		return nil, err
	}

	bt.mu.Lock()
	defer bt.mu.Unlock()
	if bt.client != client {
		// A stop or a settings write has ended this engine meanwhile. In the
		// list of the next one its torrent would stand in the way of the
		// film's next add, and never get its metadata.
		goTorrent.Drop()
		return nil, errors.New("BT client not connected")
	}
	if tor, ok := bt.torrents[spec.InfoHash]; ok {
		return tor, nil
	}

	torr := new(Torrent)
	torr.Torrent = goTorrent
	torr.SetState(state.TorrentAdded)
	torr.lastTimeSpeed = time.Now()
	torr.bt = bt
	torr.closed = goTorrent.Closed()
	torr.TorrentSpec = spec
	torr.AddExpiredTime(time.Minute)
	torr.Timestamp = time.Now().Unix()

	safego.Go("torrent: watch", torr.watch)

	bt.torrents[spec.InfoHash] = torr
	return torr, nil
}

// infoTimeout is how long a torrent waits for its metadata before it is
// closed: 5 minutes, in nanoseconds (SetInfoTimeoutForTest).
var infoTimeout atomic.Int64

func init() {
	infoTimeout.Store(int64(5 * time.Minute))
}

// SetInfoTimeoutForTest makes the metadata wait d and returns what puts it
// back. For tests only: no product code calls it.
func SetInfoTimeoutForTest(d time.Duration) (restore func()) {
	prev := infoTimeout.Swap(int64(d))
	return func() { infoTimeout.Store(prev) }
}

func (t *Torrent) WaitInfo() bool {
	if t.Torrent == nil {
		return false
	}

	// Close torrent if not info while infoTimeout (5 minutes)
	tm := time.NewTimer(time.Duration(infoTimeout.Load()))
	defer tm.Stop()

	select {
	case <-t.Torrent.GotInfo():
		// A settings write may have replaced the storage, and this
		// torrent's cache with it.
		_, stor := t.bt.engine()
		if stor == nil {
			return false
		}
		c := stor.GetCache(t.Hash())
		if c == nil {
			return false
		}
		c.SetTorrent(t.Torrent)
		t.cache.Store(c)
		return true
	case <-t.closed:
		return false
	case <-tm.C:
		return false
	}
}

func (t *Torrent) GotInfo() bool {
	if t.State() == state.TorrentClosed {
		return false
	}
	// assume we have info in preload state
	// and dont override with TorrentWorking
	if t.State() == state.TorrentPreload {
		return true
	}
	t.SetState(state.TorrentGettingInfo)
	if t.WaitInfo() {
		t.SetState(state.TorrentWorking)
		t.AddExpiredTime(time.Minute * 5)
		return true
	} else {
		t.Close()
		return false
	}
}

func (t *Torrent) AddExpiredTime(duration time.Duration) {
	t.expiredTime.Store(time.Now().Add(duration).UnixNano())
}

func (t *Torrent) watch() {
	t.progressTicker = time.NewTicker(time.Second)
	defer t.progressTicker.Stop()

	for {
		select {
		case <-t.progressTicker.C:
			safego.Go("torrent: progress", t.progressEvent)
		case <-t.closed:
			return
		}
	}
}

func (t *Torrent) progressEvent() {
	if t.expired() {
		if t.TorrentSpec != nil {
			log.TLogln("Torrent close by timeout", t.TorrentSpec.InfoHash.HexString())
		}
		t.bt.RemoveTorrent(t.Hash())
		return
	}

	t.muTorrent.Lock()
	if t.live() && t.Torrent.Info() != nil {
		st := t.Torrent.Stats()
		deltaDlBytes := st.BytesRead.Int64() - t.BytesReadUsefulData
		deltaUpBytes := st.BytesWritten.Int64() - t.BytesWrittenData
		deltaTime := time.Since(t.lastTimeSpeed).Seconds()

		t.DownloadSpeed = float64(deltaDlBytes) / deltaTime
		t.UploadSpeed = float64(deltaUpBytes) / deltaTime

		t.BytesReadUsefulData = st.BytesRead.Int64()
		t.BytesWrittenData = st.BytesWritten.Int64()

		if c := t.GetCache(); c != nil {
			t.PreloadedBytes = c.GetState().Filled
		}
	} else {
		t.DownloadSpeed = 0
		t.UploadSpeed = 0
	}
	t.lastTimeSpeed = time.Now()
	t.muTorrent.Unlock()

	t.updateRA()
}

func (t *Torrent) updateRA() {
	// t.muTorrent.Lock()
	// defer t.muTorrent.Unlock()
	// if t.Torrent != nil && t.Torrent.Info() != nil {
	// 	pieceLen := t.Torrent.Info().PieceLength
	// 	adj := pieceLen * int64(t.Torrent.Stats().ActivePeers) / int64(1+t.cache.Readers())
	// 	switch {
	// 	case adj < pieceLen:
	// 		adj = pieceLen
	// 	case adj > pieceLen*4:
	// 		adj = pieceLen * 4
	// 	}
	// 	go t.cache.AdjustRA(adj)
	// }
	adj := int64(16 << 20) // 16 MB fixed RA
	if c := t.GetCache(); c != nil {
		safego.Go("torrent: readahead", func() { c.AdjustRA(adj) })
	}
}

func (t *Torrent) expired() bool {
	st := t.State()
	return t.GetCache().Readers() == 0 && t.expiredTime.Load() < time.Now().UnixNano() &&
		(st == state.TorrentWorking || st == state.TorrentClosed)
}

func (t *Torrent) Files() []*torrent.File {
	if t.live() && t.Torrent.Info() != nil {
		files := t.Torrent.Files()
		return files
	}
	return nil
}

func (t *Torrent) Hash() metainfo.Hash {
	if t.Torrent != nil {
		t.Torrent.InfoHash()
	}
	if t.TorrentSpec != nil {
		return t.TorrentSpec.InfoHash
	}
	return [20]byte{}
}

func (t *Torrent) Length() int64 {
	if !t.live() || t.Info() == nil {
		return 0
	}
	return t.Torrent.Length()
}

func (t *Torrent) NewReader(file *torrent.File) *torrstor.Reader {
	c := t.GetCache()
	if t.State() == state.TorrentClosed || c == nil {
		return nil
	}
	return c.NewReader(file)
}

func (t *Torrent) CloseReader(reader *torrstor.Reader) {
	if c := t.GetCache(); c != nil {
		c.CloseReader(reader)
	}
	t.AddExpiredTime(time.Second * time.Duration(settings.Sets().TorrentDisconnectTimeout))
}

func (t *Torrent) GetCache() *torrstor.Cache {
	return t.cache.Load()
}

func (t *Torrent) drop() {
	t.muTorrent.Lock()
	defer t.muTorrent.Unlock()
	if t.Torrent != nil && t.dropped.CompareAndSwap(false, true) {
		t.Torrent.Drop()
	}
}

func (t *Torrent) Close() bool {
	if t.GetCache().Readers() > 0 {
		return false
	}
	t.SetState(state.TorrentClosed)

	t.bt.mu.Lock()
	delete(t.bt.torrents, t.Hash())
	t.bt.mu.Unlock()

	t.drop()
	return true
}

func (t *Torrent) Status() *state.TorrentStatus {
	t.muTorrent.Lock()
	defer t.muTorrent.Unlock()

	st := new(state.TorrentStatus)

	st.Stat = t.State()
	st.StatString = st.Stat.String()
	st.Title = t.Title
	st.Poster = t.Poster
	st.Data = t.Data
	st.Timestamp = t.Timestamp
	st.TorrentSize = t.Size
	st.BitRate = t.BitRate
	st.DurationSeconds = t.DurationSeconds

	if t.TorrentSpec != nil {
		st.Hash = t.TorrentSpec.InfoHash.HexString()
	}
	if t.live() {
		st.Name = t.Torrent.Name()
		st.Hash = t.Torrent.InfoHash().HexString()
		st.LoadedSize = t.Torrent.BytesCompleted()

		st.PreloadedBytes = t.PreloadedBytes
		st.PreloadSize = t.PreloadSize
		st.DownloadSpeed = t.DownloadSpeed
		st.UploadSpeed = t.UploadSpeed

		tst := t.Torrent.Stats()
		st.BytesWritten = tst.BytesWritten.Int64()
		st.BytesWrittenData = tst.BytesWrittenData.Int64()
		st.BytesRead = tst.BytesRead.Int64()
		st.BytesReadData = tst.BytesReadData.Int64()
		st.BytesReadUsefulData = tst.BytesReadUsefulData.Int64()
		st.ChunksWritten = tst.ChunksWritten.Int64()
		st.ChunksRead = tst.ChunksRead.Int64()
		st.ChunksReadUseful = tst.ChunksReadUseful.Int64()
		st.ChunksReadWasted = tst.ChunksReadWasted.Int64()
		st.PiecesDirtiedGood = tst.PiecesDirtiedGood.Int64()
		st.PiecesDirtiedBad = tst.PiecesDirtiedBad.Int64()
		st.TotalPeers = tst.TotalPeers
		st.PendingPeers = tst.PendingPeers
		st.ActivePeers = tst.ActivePeers
		st.ConnectedSeeders = tst.ConnectedSeeders
		st.HalfOpenPeers = tst.HalfOpenPeers
		st.Trackers = flattenStringArray(t.TorrentSpec.Trackers)

		if t.Torrent.Info() != nil {
			st.TorrentSize = t.Torrent.Length()

			files := t.Files()
			for i, f := range files {
				st.FileStats = append(st.FileStats, &state.TorrentFileStat{
					Id:     i,
					Path:   f.Path(),
					Length: f.Length(),
				})
			}
		}
	}

	return st
}

func (t *Torrent) CacheState() *cacheSt.CacheState {
	if c := t.GetCache(); t.live() && c != nil {
		st := c.GetState()
		st.Torrent = t.Status()
		return st
	}
	return nil
}

func flattenStringArray(arr [][]string) []string {
	var result []string
	for _, subArray := range arr {
		result = append(result, subArray...)
	}
	return result
}
