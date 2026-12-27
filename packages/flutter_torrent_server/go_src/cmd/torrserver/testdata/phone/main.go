// Command phone stands in for the app's process on a phone: it starts and
// stops TorrServer through the mobile binding, as its stdin asks ("start DIR",
// "stop"), and lives on after a stop. Each line gets one back: "port N", "ok",
// or what went wrong.
package main

import (
	"bufio"
	"fmt"
	"os"
	"strings"

	torrServer "server/bindings"
)

func main() {
	asked := bufio.NewScanner(os.Stdin)
	for asked.Scan() {
		switch what, dir, _ := strings.Cut(asked.Text(), " "); what {
		case "start":
			if port, err := torrServer.StartTorrentServer(dir, "phone-token"); err != nil {
				fmt.Println("no start:", err)
			} else {
				fmt.Println("port", port)
			}
		case "stop":
			torrServer.StopTorrentServer()
			fmt.Println("ok")
		default:
			fmt.Println("not known:", what)
		}
	}
}
