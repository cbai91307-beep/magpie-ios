// Package mobile exposes the magpie gateway to the iOS shell app
// (gomobile bind): this is `magpie serve --web` as a library — the
// gateway and its page from one process, no GUI, no plugin hosts.
// Built with -tags nogui, it carries the web UI and the OpenAI/Anthropic
// endpoints the agents point at.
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
	mu  sync.Mutex
	web *gui.Web
)

// Start boots the gateway and its web page, as `magpie serve --web` does.
// spec is "<dataDir>|<gatewayAddr>": the data dir keeps magpie's config
// and cache inside the app sandbox (XDG_* point there), and the gateway
// addr is host:port, empty meaning 127.0.0.1:3425. The page serves beside
// it on the same host one port up, magpie's own web habit (3425 → 3430),
// and WebLink gives the signed-in link the app's web view loads.
func Start(spec string) error {
	mu.Lock()
	defer mu.Unlock()
	if web != nil {
		return errors.New("magpie: already running")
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
	// MAGPIE_ADDR (internal/gateway) — point all of it into the sandbox.
	for _, e := range [][2]string{
		{"XDG_CONFIG_HOME", filepath.Join(dataDir, "config")},
		{"XDG_CACHE_HOME", filepath.Join(dataDir, "cache")},
		{"XDG_DATA_HOME", filepath.Join(dataDir, "data")},
		{"XDG_STATE_HOME", filepath.Join(dataDir, "state")},
		{"MAGPIE_ADDR", gwAddr},
	} {
		os.Setenv(e[0], e[1])
	}

	w, err := gui.StartWeb(webAddr, "ios")
	if err != nil {
		return err
	}
	web = w
	return nil
}

// Stop shuts the page and the gateway it serves down: Web.Close stops
// serving and saves the gateway's sessions (stopServing).
func Stop() error {
	mu.Lock()
	defer mu.Unlock()
	if web == nil {
		return nil
	}
	web.Close()
	web = nil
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
