package api

import (
	"net/http"
	"time"

	"server/safego"
	sets "server/settings"
	"server/torr"

	"github.com/gin-gonic/gin"
)

// shutdown godoc
// @Summary		Shuts down server
// @Description	Gracefully shuts down server after 1 second.
//
// @Tags			API
//
// @Success		200
// @Router			/shutdown [get]
func shutdown(c *gin.Context) {
	if sets.ReadOnly {
		c.Status(http.StatusForbidden)
		return
	}
	c.Status(200)
	safego.Go("api: shutdown", func() {
		// A second for the 200 above to reach the caller (it read 1000 ns).
		time.Sleep(1 * time.Second)
		torr.Shutdown()
	})
}
