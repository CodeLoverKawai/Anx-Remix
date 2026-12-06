package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"
	"unsafe"

	"tailscale.com/tsnet"
)

type startConfig struct {
	Provider   string `json:"provider"`
	AuthKey    string `json:"authKey"`
	Hostname   string `json:"hostname"`
	ControlURL string `json:"controlUrl"`
	StateDir   string `json:"stateDir"`
}

type statusPayload struct {
	State       string `json:"state"`
	ProxyPort   int    `json:"proxyPort"`
	TailscaleIP string `json:"tailscaleIp"`
	Hostname    string `json:"hostname"`
	Error       string `json:"error"`
}

var (
	mu           sync.Mutex
	tsServer     *tsnet.Server
	proxyServer  *http.Server
	proxyLn      net.Listener
	currentState = statusPayload{State: "disconnected"}
)

func setStatus(s statusPayload) {
	mu.Lock()
	currentState = s
	mu.Unlock()
}

func stopLocked() {
	if proxyServer != nil {
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		_ = proxyServer.Shutdown(ctx)
		cancel()
		proxyServer = nil
	}
	if proxyLn != nil {
		_ = proxyLn.Close()
		proxyLn = nil
	}
	if tsServer != nil {
		_ = tsServer.Close()
		tsServer = nil
	}
	currentState = statusPayload{State: "disconnected"}
}

func dialViaTailscaleOrDirect(srv *tsnet.Server, ctx context.Context, network, addr string) (net.Conn, error) {
	// Try Tailscale first; tsnet.Dial routes tailnet IPs (100.x.y.z), MagicDNS,
	// advertised subnets, and exit nodes. If the target is a public host and no
	// exit node is configured, tsnet dials directly or we fall back to net.Dialer.
	conn, err := srv.Dial(ctx, network, addr)
	if err == nil {
		return conn, nil
	}
	// If it's explicitly a tailnet IP/MagicDNS host, return the tsnet error directly.
	host, _, splitErr := net.SplitHostPort(addr)
	if splitErr == nil {
		lower := strings.ToLower(host)
		if strings.HasSuffix(lower, ".ts.net") || strings.HasPrefix(lower, "100.") {
			return nil, err
		}
	}
	d := &net.Dialer{Timeout: 15 * time.Second, KeepAlive: 30 * time.Second}
	return d.DialContext(ctx, network, addr)
}

func newLocalProxyHandler(srv *tsnet.Server) http.Handler {
	transport := &http.Transport{
		DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
			return dialViaTailscaleOrDirect(srv, ctx, network, addr)
		},
		ForceAttemptHTTP2:     false,
		MaxIdleConns:          32,
		IdleConnTimeout:       60 * time.Second,
		TLSHandshakeTimeout:   15 * time.Second,
		ExpectContinueTimeout: 2 * time.Second,
	}

	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodConnect {
			handleConnect(w, r, srv)
			return
		}
		handleHTTP(w, r, transport)
	})
}

func handleConnect(w http.ResponseWriter, r *http.Request, srv *tsnet.Server) {
	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()

	targetConn, err := dialViaTailscaleOrDirect(srv, ctx, "tcp", r.Host)
	if err != nil {
		http.Error(w, fmt.Sprintf("anx_vpn dial failed: %v", err), http.StatusBadGateway)
		return
	}

	hijacker, ok := w.(http.Hijacker)
	if !ok {
		_ = targetConn.Close()
		http.Error(w, "hijacking not supported", http.StatusInternalServerError)
		return
	}

	clientConn, _, err := hijacker.Hijack()
	if err != nil {
		_ = targetConn.Close()
		return
	}

	_, _ = clientConn.Write([]byte("HTTP/1.1 200 Connection Established\r\n\r\n"))

	go func() {
		defer targetConn.Close()
		defer clientConn.Close()
		_, _ = io.Copy(targetConn, clientConn)
	}()
	go func() {
		defer clientConn.Close()
		defer targetConn.Close()
		_, _ = io.Copy(clientConn, targetConn)
	}()
}

func handleHTTP(w http.ResponseWriter, r *http.Request, transport *http.Transport) {
	outReq := r.Clone(r.Context())
	outReq.RequestURI = ""
	outReq.Header.Del("Proxy-Connection")
	outReq.Header.Del("Proxy-Authenticate")
	outReq.Header.Del("Proxy-Authorization")

	resp, err := transport.RoundTrip(outReq)
	if err != nil {
		http.Error(w, fmt.Sprintf("anx_vpn proxy error: %v", err), http.StatusBadGateway)
		return
	}
	defer resp.Body.Close()

	for k, vals := range resp.Header {
		for _, v := range vals {
			w.Header().Add(k, v)
		}
	}
	w.WriteHeader(resp.StatusCode)
	_, _ = io.Copy(w, resp.Body)
}

//export anx_vpn_start
func anx_vpn_start(configJSON *C.char) (retPort C.int) {
	defer func() {
		if r := recover(); r != nil {
			setStatus(statusPayload{State: "error", Error: fmt.Sprintf("panic in start: %v", r)})
			retPort = -1
		}
	}()

	if configJSON == nil {
		setStatus(statusPayload{State: "error", Error: "empty config"})
		return -1
	}

	var cfg startConfig
	if err := json.Unmarshal([]byte(C.GoString(configJSON)), &cfg); err != nil {
		setStatus(statusPayload{State: "error", Error: fmt.Sprintf("invalid config JSON: %v", err)})
		return -1
	}

	if strings.TrimSpace(cfg.Hostname) == "" {
		cfg.Hostname = "anx-remix"
	}

	var logFile *os.File
	stateDir := strings.TrimSpace(cfg.StateDir)
	if stateDir != "" {
		_ = os.MkdirAll(stateDir, 0o700)
		// Android does not set HOME/XDG_*/TMPDIR, causing Tailscale logpolicy
		// to panic with "no safe place found to store log state".
		_ = os.Setenv("HOME", stateDir)
		_ = os.Setenv("XDG_CONFIG_HOME", stateDir)
		_ = os.Setenv("XDG_CACHE_HOME", stateDir)
		_ = os.Setenv("TMPDIR", stateDir)
		_ = os.Setenv("TS_LOGS_DIR", stateDir)
		if f, err := os.OpenFile(stateDir+"/vpn.log", os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o600); err == nil {
			logFile = f
		}
	}
	logf := func(format string, args ...any) {
		if logFile != nil {
			_, _ = fmt.Fprintf(logFile, time.Now().Format(time.RFC3339)+" "+format+"\n", args...)
		}
	}

	mu.Lock()
	stopLocked()
	currentState = statusPayload{
		State:    "connecting",
		Hostname: cfg.Hostname,
	}

	srv := &tsnet.Server{
		Hostname:   cfg.Hostname,
		AuthKey:    strings.TrimSpace(cfg.AuthKey),
		ControlURL: strings.TrimSpace(cfg.ControlURL),
		Dir:        strings.TrimSpace(cfg.StateDir),
		Logf:       logf,
		UserLogf:   logf,
	}

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		_ = srv.Close()
		currentState = statusPayload{State: "error", Error: fmt.Sprintf("failed to bind local proxy: %v", err)}
		mu.Unlock()
		return -1
	}

	port := ln.Addr().(*net.TCPAddr).Port
	httpSrv := &http.Server{
		Handler: newLocalProxyHandler(srv),
	}

	tsServer = srv
	proxyLn = ln
	proxyServer = httpSrv
	currentState.ProxyPort = port
	mu.Unlock()

	go func() {
		defer func() {
			if r := recover(); r != nil {
				logf("proxy panic: %v", r)
			}
		}()
		_ = httpSrv.Serve(ln)
	}()

	// Bring up tsnet in background so FFI returns immediately with the local proxy port
	// while status transitions connecting -> connected (or error).
	go func(s *tsnet.Server, p int, host string) {
		defer func() {
			if r := recover(); r != nil {
				logf("tsnet.Up panic: %v", r)
				mu.Lock()
				if tsServer == s {
					currentState = statusPayload{
						State:     "error",
						ProxyPort: p,
						Hostname:  host,
						Error:     fmt.Sprintf("panic: %v", r),
					}
				}
				mu.Unlock()
			}
		}()

		ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
		defer cancel()

		st, err := s.Up(ctx)
		mu.Lock()
		defer mu.Unlock()
		if tsServer != s {
			return // Stopped or replaced
		}
		if err != nil {
			logf("tsnet.Up error: %v", err)
			currentState = statusPayload{
				State:     "error",
				ProxyPort: p,
				Hostname:  host,
				Error:     err.Error(),
			}
			return
		}
		ip := ""
		if st != nil && len(st.TailscaleIPs) > 0 {
			ip = st.TailscaleIPs[0].String()
		}
		logf("tsnet.Up connected: ip=%s proxy=127.0.0.1:%d", ip, p)
		currentState = statusPayload{
			State:       "connected",
			ProxyPort:   p,
			TailscaleIP: ip,
			Hostname:    host,
		}
	}(srv, port, cfg.Hostname)

	return C.int(port)
}

//export anx_vpn_stop
func anx_vpn_stop() {
	mu.Lock()
	stopLocked()
	mu.Unlock()
}

//export anx_vpn_status_json
func anx_vpn_status_json() *C.char {
	mu.Lock()
	st := currentState
	mu.Unlock()

	raw, err := json.Marshal(st)
	if err != nil {
		return C.CString(`{"state":"error","error":"marshal failed"}`)
	}
	return C.CString(string(raw))
}

//export anx_vpn_free
func anx_vpn_free(ptr *C.char) {
	if ptr != nil {
		C.free(unsafe.Pointer(ptr))
	}
}

func main() {}
