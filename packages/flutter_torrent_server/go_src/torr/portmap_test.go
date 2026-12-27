package torr

import (
	"errors"
	"fmt"
	"net"
	"net/url"
	"slices"
	"sync"
	"testing"
	"time"

	alog "github.com/anacrolix/log"
	"github.com/anacrolix/upnp"

	"server/settings"
)

// home stands in for the home's router.
type home struct {
	search chan struct{} // finding it takes until this closes
	answer chan struct{} // so does its answer to a request for a port
	end    chan struct{} // and its answer to the end of one
	says   error         // what it answers to a request for a port

	mu    sync.Mutex
	maps  []string // the ports it hands on: "TCP 6881"
	asked []string // what it was asked for: "map TCP 6881", "end TCP 6881"
}

func (h *home) note(what string, protocol upnp.Protocol, port int) {
	h.mu.Lock()
	defer h.mu.Unlock()
	mapping := fmt.Sprintf("%s %d", protocol, port)
	h.asked = append(h.asked, what+" "+mapping)
	h.maps = slices.DeleteFunc(h.maps, func(m string) bool { return m == mapping })
	if what == "map" && h.says == nil {
		h.maps = append(h.maps, mapping)
	}
}

func (h *home) AddPortMapping(protocol upnp.Protocol, _, port int, _ string, _ time.Duration) (int, error) {
	h.note("map", protocol, port)
	<-h.answer
	return port, h.says
}

func (h *home) DeletePortMapping(protocol upnp.Protocol, port int) error {
	<-h.end
	h.note("end", protocol, port)
	return nil
}

func (h *home) ID() string                            { return "home" }
func (h *home) GetLocalIPAddress() net.IP             { return net.IPv4(127, 0, 0, 1) }
func (h *home) GetExternalIPAddress() (net.IP, error) { return nil, errors.New("not asked for") }

// mapped are the ports it hands on now, and requests what it was asked for.
func (h *home) mapped() []string {
	h.mu.Lock()
	defer h.mu.Unlock()
	return slices.Sorted(slices.Values(h.maps))
}

func (h *home) requests() []string {
	h.mu.Lock()
	defer h.mu.Unlock()
	return slices.Sorted(slices.Values(h.asked))
}

var atOnce = func() chan struct{} { c := make(chan struct{}); close(c); return c }()

// athome is an engine on loopback in a home whose router is h, which answers at
// once unless told otherwise. change is applied to the engine's settings.
func athome(t *testing.T, h *home, change func(*settings.BTSets)) *BTServer {
	t.Helper()
	for _, wait := range []*chan struct{}{&h.search, &h.answer, &h.end} {
		if *wait == nil {
			*wait = atOnce
		}
	}
	prev := findRouters
	findRouters = func(alog.Logger) []upnp.Device {
		<-h.search
		return []upnp.Device{h}
	}
	t.Cleanup(func() { findRouters = prev })
	onLoopback(t)
	return offlineBTS(t, func(s *settings.BTSets) {
		s.DisableTCP, s.DisableUPNP = false, false
		if change != nil {
			change(s)
		}
	})
}

// portsOf are the mappings of bt's engine.
func portsOf(bt *BTServer) []string {
	client, _ := bt.engine()
	port := client.LocalPort()
	return []string{fmt.Sprint("TCP ", port), fmt.Sprint("UDP ", port)}
}

func eventually(t *testing.T, what string, is func() bool) {
	t.Helper()
	for deadline := time.Now().Add(10 * time.Second); !is(); time.Sleep(time.Millisecond) {
		if time.Now().After(deadline) {
			t.Fatal("never came: ", what)
		}
	}
}

func isBack(bt *BTServer) bool {
	select {
	case <-bt.PortBack():
		return true
	default:
		return false
	}
}

func TestTheRouterHandsThePortOnWhileTheEngineRuns(t *testing.T) {
	h := &home{}
	bt := athome(t, h, nil)
	ports := portsOf(bt)
	eventually(t, "the engine's port on the router", func() bool { return slices.Equal(h.mapped(), ports) })
	if isBack(bt) {
		t.Fatal("the port counts as given back while the engine runs")
	}
	bt.Stop()
	eventually(t, "the port's return", func() bool { return isBack(bt) })
	if left := h.mapped(); len(left) > 0 {
		t.Fatalf("the router still hands on %v", left)
	}
}

// TestAStopWhileTheRouterIsLookedForAsksItForNothing: the engine's own code
// asked for port 0 here, every port nobody else has, and never gave it back.
func TestAStopWhileTheRouterIsLookedForAsksItForNothing(t *testing.T) {
	h := &home{search: make(chan struct{})}
	bt := athome(t, h, nil)
	bt.Stop()
	eventually(t, "an end that doesn't wait for the search", func() bool { return isBack(bt) })
	close(h.search)
	time.Sleep(100 * time.Millisecond)
	if asked := h.requests(); len(asked) > 0 {
		t.Fatalf("after the stop the router was asked: %v", asked)
	}
}

// TestAPortGrantedAfterTheStopIsGivenBack: and the stop itself waits for no
// router, for the next episode waits for the stop.
func TestAPortGrantedAfterTheStopIsGivenBack(t *testing.T) {
	for name, says := range map[string]error{
		"granted":                      nil,
		"unknown: the answer was lost": &url.Error{Op: "Post", URL: "http://192.0.2.1/", Err: errors.New("reset")},
	} {
		t.Run(name, func(t *testing.T) {
			h := &home{answer: make(chan struct{}), says: says}
			bt := athome(t, h, nil)
			eventually(t, "both requests", func() bool { return len(h.requests()) == 2 })
			stopped := make(chan struct{})
			go func() { bt.Stop(); close(stopped) }()
			select {
			case <-stopped:
			case <-time.After(10 * time.Second):
				t.Fatal("the stop waits for the router's answer")
			}
			if isBack(bt) {
				t.Fatal("the port counts as given back before the router has answered")
			}
			close(h.answer)
			eventually(t, "the port's return", func() bool { return isBack(bt) })
			if asked := h.requests(); len(asked) != 4 || len(h.mapped()) > 0 {
				t.Fatalf("the router was asked %v and hands on %v", asked, h.mapped())
			}
		})
	}
}

// TestAPortTheRouterRefusedIsNotOursToEnd: it may be another device's.
func TestAPortTheRouterRefusedIsNotOursToEnd(t *testing.T) {
	h := &home{says: errors.New("AddPortMapping: 500 Internal Server Error")}
	bt := athome(t, h, nil)
	eventually(t, "both requests", func() bool { return len(h.requests()) == 2 })
	bt.Stop()
	eventually(t, "the port's return", func() bool { return isBack(bt) })
	if asked := h.requests(); len(asked) != 2 {
		t.Fatalf("the router was asked %v", asked)
	}
}

// TestNoPortIsAskedForWithoutOne: an engine that listens nowhere has none, and
// with UPnP switched off the router isn't even looked for.
func TestNoPortIsAskedForWithoutOne(t *testing.T) {
	for name, change := range map[string]func(*settings.BTSets){
		"no listener": func(s *settings.BTSets) { s.DisableTCP = true },
		"UPnP off":    func(s *settings.BTSets) { s.DisableUPNP = true },
	} {
		t.Run(name, func(t *testing.T) {
			h := &home{}
			bt := athome(t, h, change)
			if !isBack(bt) {
				t.Fatal("a port is on its way to the router")
			}
			if asked := h.requests(); len(asked) > 0 {
				t.Fatalf("the router was asked %v", asked)
			}
		})
	}
}

// TestTheNextEnginesPortWaitsForTheLastOnes: with a port of the user's choice
// both have the same, and the end of the old mapping would end the new one.
func TestTheNextEnginesPortWaitsForTheLastOnes(t *testing.T) {
	h := &home{end: make(chan struct{})}
	bt := athome(t, h, nil)
	eventually(t, "the first engine's port", func() bool { return len(h.mapped()) == 2 })
	bt.Stop()
	if err := bt.Connect(); err != nil {
		t.Fatal(err)
	}
	time.Sleep(100 * time.Millisecond)
	if asked := h.requests(); len(asked) != 2 {
		t.Fatalf("the next engine asked while the last one's port was still mapped: %v", asked)
	}
	ports := portsOf(bt)
	close(h.end)
	eventually(t, "the next engine's port on the router", func() bool { return slices.Equal(h.mapped(), ports) })
	bt.Stop()
	eventually(t, "the port's return", func() bool { return isBack(bt) })
	if left := h.mapped(); len(left) > 0 {
		t.Fatalf("the router still hands on %v", left)
	}
}
