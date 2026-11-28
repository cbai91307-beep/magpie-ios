// Package mobile exposes the magpie gateway to the iOS shell app
// (gomobile bind): this is `magpie serve --web` as a library — the
// gateway and its page from one process, no GUI, no plugin hosts.
// Built with -tags nogui, it carries the web UI and the OpenAI/Anthropic
// endpoints the agents point at.
//
// One gateway per process: upstream ends the gateway through a package
// context that is never armed again (internal/gui backendCtx), so after
// Stop the next Start would serve the page with no gateway behind it.
// Start refuses instead; the app asks the user to relaunch it.
package mobile

import (
	"errors"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"

	"github.com/yetone/magpie/internal/gui"
)

var (
	mu      sync.Mutex
	web     *gui.Web
	stopped bool
)

// errStopped is what Start says after a Stop in this process. The app
// matches on it to tell the user to relaunch.
var errStopped = errors.New("magpie: stopped in this process; reopen the app to start again")

// Start boots the gateway and its web page, as `magpie serve --web` does.
// spec is "<dataDir>|<gatewayAddr>": the data dir keeps magpie's config
// and cache inside the app sandbox (XDG_* point there), and the gateway
// addr is host:port, empty meaning 127.0.0.1:3425. The page serves beside
// it on the same host one port up (3425 → 3430, the ports `magpie serve
// --web` picks by default), and WebLink gives the signed-in link the
// app's web view loads.
func Start(spec string) error {
	mu.Lock()
	defer mu.Unlock()
	if web != nil {
		return errors.New("magpie: already running")
	}
	if stopped {
		return errStopped
	}
	dataDir, gwAddr := "", "127.0.0.1:3425"
	if parts := strings.SplitN(spec, "|", 2); len(parts) == 2 {
		dataDir, gwAddr = parts[0], parts[1]
	}
	if dataDir == "" {
		return errors.New("magpie: no data dir in spec")
	}
	host, gwPort, err := net.SplitHostPort(gwAddr)
	if err != nil {
		return fmt.Errorf("magpie: bad gateway addr %q: %w", gwAddr, err)
	}
	port, err := strconv.Atoi(gwPort)
	if err != nil {
		return fmt.Errorf("magpie: bad gateway port %q: %w", gwPort, err)
	}
	webAddr := net.JoinHostPort(host, strconv.Itoa(port+5))

	// magpie keeps its files under XDG_* (internal/appdir) and listens by
	// MAGPIE_ADDR (internal/settings) — point all of it into the sandbox,
	// the folders made so nothing writes outside them.
	for _, e := range [][2]string{
		{"XDG_CONFIG_HOME", filepath.Join(dataDir, "config")},
		{"XDG_CACHE_HOME", filepath.Join(dataDir, "cache")},
		{"XDG_DATA_HOME", filepath.Join(dataDir, "data")},
		{"XDG_STATE_HOME", filepath.Join(dataDir, "state")},
	} {
		if err := os.MkdirAll(e[1], 0o700); err != nil {
			return fmt.Errorf("magpie: %s: %w", e[1], err)
		}
		os.Setenv(e[0], e[1])
	}
	os.Setenv("MAGPIE_ADDR", gwAddr)

	w, err := gui.StartWeb(webAddr, "ios")
	if err != nil {
		return err
	}
	web = w
	return nil
}

// Stop shuts the page and the gateway it serves down: Web.Close stops
// serving and saves the gateway's sessions (stopServing). The gateway
// can't be started again in this process — see the package comment.
func Stop() error {
	mu.Lock()
	defer mu.Unlock()
	if web == nil {
		return nil
	}
	web.Close()
	web = nil
	stopped = true
	return nil
}

// WebLink is the signed-in page link (?k=…): the app's web view loads it
// once, the cookie keeps the session for the run. Empty while stopped.
func WebLink() string {
	mu.Lock()
	defer mu.Unlock()
	if web == nil {
		return ""
	}
	return web.Link
}

// Running says the gateway and page are up.
func Running() bool {
	mu.Lock()
	defer mu.Unlock()
	return web != nil
}
