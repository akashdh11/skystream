package torr

import (
	"fmt"
	"io"
	"sync"
	"time"

	"github.com/anacrolix/torrent"

	"server/log"
	"server/safego"
	"server/settings"
	"server/torr/state"
	utils2 "server/utils"
)

func (t *Torrent) Preload(index int, size int64) {
	if size <= 0 {
		return
	}
	t.muTorrent.Lock()
	t.PreloadSize = size
	t.muTorrent.Unlock()

	if t.State() == state.TorrentGettingInfo {
		if !t.WaitInfo() {
			return
		}
		// wait change status
		time.Sleep(100 * time.Millisecond)
	}

	if !t.stat.CompareAndSwap(int32(state.TorrentWorking), int32(state.TorrentPreload)) {
		return
	}

	defer func() {
		if t.stat.CompareAndSwap(int32(state.TorrentPreload), int32(state.TorrentWorking)) {
			// Очистка по окончании прелоада
			t.muTorrent.Lock()
			t.BitRate = ""
			t.DurationSeconds = 0
			t.muTorrent.Unlock()
		}
	}()

	file := t.findFileIndex(index)
	if file == nil {
		file = t.Files()[0]
	}

	if size > file.Length() {
		size = file.Length()
	}

	if t.Info() != nil {
		// Запуск лога в отдельном потоке
		safego.Go("preload: log", func() {
			for t.State() == state.TorrentPreload {
				t.muTorrent.Lock()
				preloaded, preloadSize, speed := t.PreloadedBytes, t.PreloadSize, t.DownloadSpeed
				t.muTorrent.Unlock()
				stat := fmt.Sprint(file.Torrent().InfoHash().HexString(), " ", utils2.Format(float64(preloaded)), "/", utils2.Format(float64(preloadSize)), " Speed:", utils2.Format(speed), " Peers:[", t.Torrent.Stats().ConnectedSeeders, "]", t.Torrent.Stats().ActivePeers, "/", t.Torrent.Stats().TotalPeers)
				log.TLogln("Preload:", stat)
				t.AddExpiredTime(time.Second * time.Duration(settings.Sets().TorrentDisconnectTimeout))
				time.Sleep(time.Second)
			}
		})

		if t.State() == state.TorrentClosed {
			log.TLogln("End preload: torrent closed")
			return
		}

		// startend -> 8/16 MB
		startend := t.Info().PieceLength
		if startend < 8<<20 {
			startend = 8 << 20
		}

		readerStart := file.NewReader()
		defer readerStart.Close()
		readerStart.SetResponsive()
		readerStart.SetReadahead(0)
		readerStartEnd := size - startend

		if readerStartEnd < 0 {
			// Если конец начального ридера оказался за началом
			readerStartEnd = size
		}
		if readerStartEnd > file.Length() {
			// Если конец начального ридера оказался после конца файла
			readerStartEnd = file.Length()
		}

		readerEndStart := file.Length() - startend
		readerEndEnd := file.Length()

		var wg sync.WaitGroup
		// Added before the goroutine starts, so the Wait below cannot pass it.
		wg.Add(1)
		safego.Go("preload: end", func() {
			defer wg.Done()
			offset := int64(0)
			if readerEndStart > readerStartEnd {
				// Если конечный ридер не входит в диапозон начального
				if t.State() == state.TorrentPreload {
					readerEnd := file.NewReader()
					readerEnd.SetResponsive()
					readerEnd.SetReadahead(0)
					readerEnd.Seek(readerEndStart, io.SeekStart)
					offset = readerEndStart
					tmp := make([]byte, 32768)
					for offset+int64(len(tmp)) < readerEndEnd {
						n, err := readerEnd.Read(tmp)
						if err != nil {
							break
						}
						offset += int64(n)
					}
					readerEnd.Close()
				}
			}
		})

		pieceLength := t.Info().PieceLength
		readahead := pieceLength * 4
		if readerStartEnd < readahead {
			readahead = 0
		}
		readerStart.SetReadahead(readahead)
		offset := int64(0)
		tmp := make([]byte, 32768)
		for offset+int64(len(tmp)) < readerStartEnd {
			n, err := readerStart.Read(tmp)
			if err != nil {
				log.TLogln("Error preload:", err)
				return
			}
			offset += int64(n)
			if readahead > 0 && readerStartEnd-(offset+int64(len(tmp))) < readahead {
				readahead = 0
				readerStart.SetReadahead(0)
			}
		}

		wg.Wait()
	}
	log.TLogln("End preload:", file.Torrent().InfoHash().HexString(), "Peers:[", t.Torrent.Stats().ConnectedSeeders, "]", t.Torrent.Stats().ActivePeers, "/", t.Torrent.Stats().TotalPeers)
}

func (t *Torrent) findFileIndex(index int) *torrent.File {
	st := t.Status()
	var stFile *state.TorrentFileStat
	for _, f := range st.FileStats {
		if index == f.Id {
			stFile = f
			break
		}
	}
	if stFile == nil {
		return nil
	}
	for _, file := range t.Files() {
		if file.Path() == stFile.Path {
			return file
		}
	}
	return nil
}
