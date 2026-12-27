package settings

import (
	"fmt"
	"path/filepath"
	"sync"

	"server/log"
)

var (
	tdb  *TDB
	Path string
	Port string
	// AuthToken is the per-launch secret that privileged HTTP endpoints
	// require. It is never persisted: a fresh one is minted on every launch
	// (see server.Start), so a token that leaks dies with the process. Set it
	// with SetAuthToken and read it with Token: a second start in the same
	// process replaces it while requests read it.
	AuthToken string
	ReadOnly  bool
	HttpAuth  bool
	SearchWA  bool
	PubIPv4   string
	PubIPv6   string
	TorAddr   string
)

// InitSets opens the settings database under Path and loads the settings. A
// database it cannot open is an error for the caller, never the end of the
// process: on Android and iOS the process is the app.
func InitSets(readOnly, searchWA bool) error {
	ReadOnly = readOnly
	SearchWA = searchWA
	db, err := NewTDB()
	if err != nil {
		log.TLogln("Error open db:", filepath.Join(Path, "config.db"))
		return fmt.Errorf("cannot open %s: %w", filepath.Join(Path, "config.db"), err)
	}
	tdb = db
	loadBTSets()
	Migrate()
	return nil
}

var tokenMu sync.RWMutex

// SetAuthToken makes token the one privileged endpoints accept.
func SetAuthToken(token string) {
	tokenMu.Lock()
	AuthToken = token
	tokenMu.Unlock()
}

// Token is the token privileged endpoints accept.
func Token() string {
	tokenMu.RLock()
	defer tokenMu.RUnlock()
	return AuthToken
}

func CloseDB() {
	if tdb != nil {
		tdb.CloseDB()
	}
}
