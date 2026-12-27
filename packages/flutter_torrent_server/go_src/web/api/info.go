package api

import (
	"github.com/gin-gonic/gin"

	"server/safego"
	"server/torr"
)

// gotInfo waits for tor's metadata, or for the caller to leave, whichever
// comes first: GotInfo alone held a request for up to 5 minutes after its
// caller had gone. The torrent goes on waiting either way, so the caller's
// next try of the same link finds it. ok says the metadata came; gone says
// the caller left first, and the handler then answers nothing.
func gotInfo(c *gin.Context, tor *torr.Torrent) (ok, gone bool) {
	got := make(chan bool, 1)
	safego.Go("api: wait for info", func() { got <- tor.GotInfo() })
	select {
	case ok := <-got:
		return ok, false
	case <-c.Request.Context().Done():
		return false, true
	}
}
