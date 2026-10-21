// pcli - Pre Server CLI
//
// An interactive command-line tool for the pre_server (Dart Frog) project.
//
// Commands:
//
//	run [flags]                     start the servers; in a terminal, keeps accepting commands
//	routes                          list routes discovered from routes/
//	status                          show server status
//	exit / quit                     run the backend shutdown hook, stop the servers, and leave
//
// API:
//
//	GET /routes   returns all registered routes as JSON.
//
// Shutdown:
//
//	pcli starts the Dart server as an attached child process and passes a
//	loopback control port and token via environment variables (PCLI_CONTROL_PORT,
//	PCLI_CONTROL_TOKEN). 'exit' POSTs to the control /shutdown endpoint;
//	pre_server/main.dart runs its onShutdown hook, closes the HTTP server and
//	exits the process.
package main

import (
	"bufio"
	"context"
	"crypto/rand"
	"encoding/csv"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"io/fs"
	"net"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"text/tabwriter"
	"time"
)

const (
	programName = "pcli"
	version     = "0.7.0"

	defaultPort          = WireDefaultManagementPort
	defaultBackendPort   = WireDefaultServerPort
	backendReadyTimeout  = 60 * time.Second
	backendShutdownGrace = 10 * time.Second
)

// 通信参数：与 share/lib/wire.dart 是同一张表（那里是 Dart 侧的定义，
// 这里是 Go 侧用到的那些）。改协议时两边一起改。
const (
	WireDefaultServerPort     = 9000
	WireDefaultManagementPort = 8080

	// 鉴权：`Authorization: Bearer <token>`，与服务端同一套方案。
	WireAuthHeader   = "Authorization"
	WireBearerPrefix = "Bearer "

	// pcli → pre_server 控制通道。
	WireControlPortEnv   = "PCLI_CONTROL_PORT"
	WireControlTokenEnv  = "PCLI_CONTROL_TOKEN"
	WireEndpointHealth   = "/health"
	WireEndpointShutdown = "/shutdown"
	WireEndpointRoutes   = "/routes"

	// 统一信封的字段名。
	WireKeyOk      = "ok"
	WireKeyData    = "data"
	WireKeyError   = "error"
	WireKeyCode    = "code"
	WireKeyMessage = "message"

	// 统一信封的错误码。
	WireErrorNotFound         = "not_found"
	WireErrorMethodNotAllowed = "method_not_allowed"
)

// Route describes one API route.
type Route struct {
	Method      string `json:"method"`
	Path        string `json:"path"`
	Description string `json:"description"`
	Source      string `json:"source"` // "dart-frog" or "pcli"
}

// app is the HTTP handler state for the management server.
type app struct {
	service string
	routes  []Route
}

// CLI holds the interactive session state.
type CLI struct {
	ctx       context.Context
	routes    []Route
	routesDir string

	mu     sync.Mutex
	server *http.Server
	port   int

	backend *backend
}

// backend is the spawned Dart Frog server process.
type backend struct {
	cmd          *exec.Cmd
	port         int
	done         chan error // receives the result of cmd.Wait, exactly once
	controlPort  int
	controlToken string
}

// runOptions holds the parsed flags of the "run" command.
type runOptions struct {
	port        int
	routesDir   string
	backendPort int
	dartBin     string
	backendDir  string
	noBackend   bool
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	cli := &CLI{ctx: ctx}
	if len(os.Args) > 1 {
		os.Exit(cli.runOneShot(os.Args[1:]))
	}
	cli.repl()
}

// runOneShot executes a single command from the command line and exits.
func (c *CLI) runOneShot(args []string) int {
	cmd, rest := args[0], args[1:]
	switch cmd {
	case "help", "-h", "--help":
		printHelp(os.Stdout)
		return 0
	case "version", "--version", "-v":
		fmt.Printf("%s %s\n", programName, version)
		return 0
	case "routes":
		dir, err := parseRoutesFlag(rest)
		if err != nil {
			return fail("routes: %v", err)
		}
		routes, err := c.loadRoutes(dir)
		if err != nil {
			return fail("%v", err)
		}
		printRoutes(os.Stdout, routes)
		return 0
	case "run":
		opts, err := parseRunFlags(rest)
		if err != nil {
			return fail("run: %v", err)
		}
		if err := c.runCmdWith(opts); err != nil {
			return fail("%v", err)
		}
		if stdinIsTerminal() {
			// 启动成功后保持交互，继续接受 status / routes / exit 等命令。
			c.replLoop()
			return 0
		}
		<-c.ctx.Done()
		fmt.Println()
		if err := c.stopBackend(backendShutdownGrace); err != nil {
			return fail("%v", err)
		}
		if err := c.stopServer(); err != nil {
			return fail("%v", err)
		}
		return 0
	case "status":
		c.statusCmd()
		return 0
	case "exit", "quit":
		fmt.Println("'exit' is only available in interactive mode.")
		return 0
	default:
		fmt.Fprintf(os.Stderr, "unknown command: %s\n\n", cmd)
		printHelp(os.Stderr)
		return 2
	}
}

func fail(format string, args ...any) int {
	fmt.Fprintf(os.Stderr, "error: "+format+"\n", args...)
	return 1
}

// repl runs the interactive shell with a startup banner.
func (c *CLI) repl() {
	fmt.Printf("%s %s - Pre Server CLI. Type 'help' for available commands.\n", programName, version)
	c.replLoop()
}

// replLoop runs the interactive shell until exit, EOF, or a signal.
func (c *CLI) replLoop() {
	sc := bufio.NewScanner(os.Stdin)
	sc.Buffer(make([]byte, 0, 64*1024), 1<<20)
	lines := make(chan string)
	go func() {
		for sc.Scan() {
			lines <- sc.Text()
		}
		close(lines)
	}()

	for {
		fmt.Print("pcli> ")
		select {
		case <-c.ctx.Done():
			fmt.Println()
			c.stopBackend(backendShutdownGrace)
			c.stopServer()
			fmt.Println("Bye!")
			return
		case line, ok := <-lines:
			if !ok {
				c.stopBackend(backendShutdownGrace)
				c.stopServer()
				fmt.Println("Bye!")
				return
			}
			if !c.execLine(strings.TrimSpace(line)) {
				c.stopBackend(backendShutdownGrace)
				c.stopServer()
				fmt.Println("Bye!")
				return
			}
		}
	}
}

// stdinIsTerminal reports whether stdin is a terminal (console).
func stdinIsTerminal() bool {
	info, err := os.Stdin.Stat()
	if err != nil {
		return false
	}
	return info.Mode()&os.ModeCharDevice != 0
}

// execLine handles one REPL line. It returns false when the CLI should exit.
func (c *CLI) execLine(line string) bool {
	if line == "" {
		return true
	}
	fields := strings.Fields(line)
	cmd, args := fields[0], fields[1:]

	switch cmd {
	case "help", "h":
		printHelp(os.Stdout)
	case "routes":
		dir, err := parseRoutesFlag(args)
		if err != nil {
			fmt.Fprintln(os.Stderr, "error:", err)
			break
		}
		routes, err := c.loadRoutes(dir)
		if err != nil {
			fmt.Fprintln(os.Stderr, "error:", err)
			break
		}
		printRoutes(os.Stdout, routes)
	case "run":
		if err := c.runCmd(args); err != nil {
			fmt.Fprintln(os.Stderr, "error:", err)
		}
	case "status":
		c.statusCmd()
	case "version", "v":
		fmt.Printf("%s %s\n", programName, version)
	case "exit", "quit", "q":
		return false
	default:
		fmt.Fprintf(os.Stderr, "unknown command: %s (type 'help')\n", cmd)
	}
	return true
}

func (c *CLI) runCmd(args []string) error {
	opts, err := parseRunFlags(args)
	if err != nil {
		return fmt.Errorf("run: %w", err)
	}
	return c.runCmdWith(opts)
}

// runCmdWith starts the Dart Frog backend (unless disabled) and the management server.
func (c *CLI) runCmdWith(opts runOptions) error {
	routes, err := c.loadRoutes(opts.routesDir)
	if err != nil {
		return err
	}
	if err := checkPort(opts.port); err != nil {
		return err
	}
	if !opts.noBackend {
		if err := checkPort(opts.backendPort); err != nil {
			return err
		}
		if err := c.startBackend(opts); err != nil {
			return err
		}
	}
	if err := c.startServer(opts.port, routes); err != nil {
		if !opts.noBackend {
			_ = c.stopBackend(backendShutdownGrace)
		}
		return err
	}
	return nil
}

// portOwner is a process listening on a TCP port.
type portOwner struct {
	PID  int
	Name string
}

// checkPort verifies that the given TCP port can be bound. If a process is
// already listening on it, the returned error includes that process's PID
// (and name when available).
func checkPort(port int) error {
	if owners := portOwners(port); len(owners) > 0 {
		return fmt.Errorf(
			"port %d is already in use by %s; choose another port with --port/--backend-port",
			port, describeOwners(owners),
		)
	}
	ln, err := net.Listen("tcp", fmt.Sprintf(":%d", port))
	if err != nil {
		return fmt.Errorf("port %d cannot be bound: %v", port, err)
	}
	ln.Close()
	return nil
}

func describeOwners(owners []portOwner) string {
	parts := make([]string, 0, len(owners))
	for _, o := range owners {
		if o.Name != "" {
			parts = append(parts, fmt.Sprintf("PID %d (%s)", o.PID, o.Name))
		} else {
			parts = append(parts, fmt.Sprintf("PID %d", o.PID))
		}
	}
	return strings.Join(parts, ", ")
}

// portOwners returns the processes currently listening on the given port.
func portOwners(port int) []portOwner {
	if runtime.GOOS == "windows" {
		return windowsPortOwners(port)
	}
	return unixPortOwners(port)
}

func windowsPortOwners(port int) []portOwner {
	out, err := exec.Command("netstat", "-ano").Output()
	if err != nil {
		return nil
	}
	suffix := fmt.Sprintf(":%d", port)
	var pids []int
	seen := make(map[int]bool)
	for _, line := range strings.Split(string(out), "\n") {
		fields := strings.Fields(line)
		if len(fields) < 5 || fields[0] != "TCP" || fields[3] != "LISTENING" {
			continue
		}
		if !strings.HasSuffix(fields[1], suffix) {
			continue
		}
		pid, err := strconv.Atoi(fields[4])
		if err != nil || seen[pid] {
			continue
		}
		seen[pid] = true
		pids = append(pids, pid)
	}
	return windowsProcessNames(pids)
}

func windowsProcessNames(pids []int) []portOwner {
	owners := make([]portOwner, 0, len(pids))
	if len(pids) == 0 {
		return owners
	}
	names := make(map[int]string)
	if out, err := exec.Command("tasklist", "/FO", "CSV", "/NH").Output(); err == nil {
		if records, err := csv.NewReader(strings.NewReader(string(out))).ReadAll(); err == nil {
			for _, rec := range records {
				if len(rec) < 2 {
					continue
				}
				if pid, err := strconv.Atoi(strings.TrimSpace(rec[1])); err == nil {
					names[pid] = rec[0]
				}
			}
		}
	}
	for _, pid := range pids {
		owners = append(owners, portOwner{PID: pid, Name: names[pid]})
	}
	return owners
}

func unixPortOwners(port int) []portOwner {
	if lsof, err := exec.LookPath("lsof"); err == nil {
		out, err := exec.Command(lsof, "-t", "-iTCP:"+strconv.Itoa(port), "-sTCP:LISTEN").Output()
		if err == nil {
			var owners []portOwner
			for _, line := range strings.Split(strings.TrimSpace(string(out)), "\n") {
				line = strings.TrimSpace(line)
				if line == "" {
					continue
				}
				if pid, err := strconv.Atoi(line); err == nil {
					owners = append(owners, portOwner{PID: pid, Name: readProcName(pid)})
				}
			}
			return owners
		}
	}
	return nil
}

func readProcName(pid int) string {
	data, err := os.ReadFile(fmt.Sprintf("/proc/%d/comm", pid))
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(data))
}

func (c *CLI) statusCmd() {
	c.mu.Lock()
	running := c.server != nil
	port := c.port
	b := c.backend
	c.mu.Unlock()

	if running {
		fmt.Printf("status: running on port %d\n", port)
	} else {
		fmt.Println("status: stopped")
	}
	if b != nil {
		ctrl := ""
		if b.controlPort > 0 {
			ctrl = fmt.Sprintf(" (control port %d)", b.controlPort)
		}
		fmt.Printf("backend: running on port %d (pid %d)%s\n", b.port, b.cmd.Process.Pid, ctrl)
	} else {
		fmt.Println("backend: stopped")
	}
	dir := c.routesDir
	if dir == "" {
		dir = "(not loaded yet - run 'routes' or 'run')"
	}
	fmt.Printf("routes: %d discovered (%s)\n", len(c.routes), dir)
}

// loadRoutes discovers routes from the Dart Frog routes directory.
func (c *CLI) loadRoutes(explicitDir string) ([]Route, error) {
	dir, ok := resolveRoutesDir(explicitDir)
	if !ok {
		if explicitDir != "" {
			return nil, fmt.Errorf("routes directory not found: %s", explicitDir)
		}
		return nil, fmt.Errorf(
			"routes directory not found (tried ../routes, routes, pre_server/routes); " +
				"pass --routes DIR to specify it",
		)
	}
	routes, err := discoverRoutes(dir)
	if err != nil {
		return nil, err
	}
	c.routes = routes
	c.routesDir = dir
	return routes, nil
}

// resolveRoutesDir returns the routes directory, auto-detecting when empty.
func resolveRoutesDir(explicit string) (string, bool) {
	if explicit != "" {
		if info, err := os.Stat(explicit); err == nil && info.IsDir() {
			abs, _ := filepath.Abs(explicit)
			return abs, true
		}
		return "", false
	}
	candidates := []string{"../routes", "routes", "pre_server/routes"}
	if exe, err := os.Executable(); err == nil {
		candidates = append(candidates, filepath.Join(filepath.Dir(exe), "..", "routes"))
	}
	for _, dir := range candidates {
		if info, err := os.Stat(dir); err == nil && info.IsDir() {
			abs, _ := filepath.Abs(dir)
			return abs, true
		}
	}
	return "", false
}

// discoverRoutes walks the Dart Frog routes directory and builds a route table.
func discoverRoutes(dir string) ([]Route, error) {
	var routes []Route
	err := filepath.WalkDir(dir, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			return nil
		}
		name := d.Name()
		if !strings.HasSuffix(name, ".dart") || strings.HasPrefix(name, "_") {
			return nil // skip non-route and middleware files
		}
		rel, err := filepath.Rel(dir, path)
		if err != nil {
			return err
		}
		content, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		text := string(content)
		routePath := dartRoutePath(rel)
		for _, m := range inferMethods(text) {
			routes = append(routes, Route{
				Method:      m,
				Path:        routePath,
				Description: firstDocComment(text),
				Source:      "dart-frog",
			})
		}
		return nil
	})
	if err != nil {
		return nil, fmt.Errorf("scan routes directory %s: %w", dir, err)
	}
	if len(routes) == 0 {
		return nil, fmt.Errorf("no routes found in %s", dir)
	}
	sortRoutes(routes)
	return routes, nil
}

// dartRoutePath converts a Dart Frog file path into an HTTP path,
// e.g. "api/version.dart" -> "/api/version", "index.dart" -> "/".
func dartRoutePath(rel string) string {
	parts := strings.Split(filepath.ToSlash(rel), "/")
	last := strings.TrimSuffix(parts[len(parts)-1], ".dart")
	if last == "index" {
		parts = parts[:len(parts)-1]
	} else {
		parts[len(parts)-1] = last
	}
	p := "/" + strings.Join(parts, "/")
	if p == "/" {
		return "/"
	}
	return strings.TrimSuffix(p, "/")
}

// inferMethods guesses the HTTP methods a Dart Frog handler accepts.
func inferMethods(content string) []string {
	known := []string{"get", "post", "put", "delete", "options", "patch", "head"}
	var found []string
	for _, m := range known {
		if strings.Contains(content, "HttpMethod."+m) {
			found = append(found, strings.ToUpper(m))
		}
	}
	if len(found) > 0 {
		return found
	}
	// No explicit method checks: handlers reading a request body are POST,
	// everything else responds to any method (Dart Frog default).
	// 业务接口统一用 WireRequest.read 解析 POST 体，所以也要认它。
	if strings.Contains(content, "request.body()") ||
		strings.Contains(content, "WireRequest.read(") {
		return []string{"POST"}
	}
	return []string{"ANY"}
}

// firstDocComment returns the first Dart doc comment line of a file.
func firstDocComment(content string) string {
	for _, line := range strings.Split(content, "\n") {
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "///") {
			return strings.TrimSpace(strings.TrimPrefix(line, "///"))
		}
	}
	return ""
}

func sortRoutes(routes []Route) {
	sort.Slice(routes, func(i, j int) bool {
		if routes[i].Path != routes[j].Path {
			return routes[i].Path < routes[j].Path
		}
		return routes[i].Method < routes[j].Method
	})
}

func printRoutes(w io.Writer, routes []Route) {
	tw := tabwriter.NewWriter(w, 0, 4, 2, ' ', 0)
	fmt.Fprintln(tw, "METHOD\tPATH\tSOURCE\tDESCRIPTION")
	for _, r := range routes {
		desc := r.Description
		if desc == "" {
			desc = "-"
		}
		fmt.Fprintf(tw, "%s\t%s\t%s\t%s\n", r.Method, r.Path, r.Source, desc)
	}
	tw.Flush()
	fmt.Fprintf(w, "\n%d route(s)\n", len(routes))
}

// startServer starts the management HTTP server on the given port.
func (c *CLI) startServer(port int, routes []Route) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.server != nil {
		return fmt.Errorf("server is already running on port %d", c.port)
	}

	all := make([]Route, 0, len(routes)+2)
	all = append(all, routes...)
	all = append(all,
		Route{Method: http.MethodGet, Path: "/", Description: "Service information", Source: "pcli"},
		Route{Method: http.MethodGet, Path: "/routes", Description: "List all registered routes", Source: "pcli"},
	)
	sortRoutes(all)

	ln, err := net.Listen("tcp", fmt.Sprintf(":%d", port))
	if err != nil {
		return fmt.Errorf("listen on port %d: %w", port, err)
	}

	a := &app{service: "pre_server (pcli management API)", routes: all}
	mux := http.NewServeMux()
	mux.HandleFunc("/", a.handleRoot)
	mux.HandleFunc("/routes", a.handleRoutes)

	c.port = ln.Addr().(*net.TCPAddr).Port
	c.server = &http.Server{
		Handler:           withCORS(mux),
		ReadHeaderTimeout: 10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}
	go func() {
		_ = c.server.Serve(ln)
	}()
	fmt.Printf("Server running at http://127.0.0.1:%d (routes API: /routes)\n", c.port)
	return nil
}

// stopServer gracefully shuts the management server down.
func (c *CLI) stopServer() error {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.server == nil {
		return nil
	}
	srv := c.server
	port := c.port
	c.server = nil

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := srv.Shutdown(ctx); err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	fmt.Printf("Server on port %d stopped.\n", port)
	return nil
}

func (a *app) handleRoot(w http.ResponseWriter, r *http.Request) {
	if r.URL.Path != "/" {
		writeWireError(w, http.StatusNotFound, WireErrorNotFound,
			"not found; try GET "+WireEndpointRoutes)
		return
	}
	if r.Method != http.MethodGet {
		writeWireError(w, http.StatusMethodNotAllowed, WireErrorMethodNotAllowed,
			"method not allowed")
		return
	}
	var paths []string
	seen := make(map[string]bool)
	for _, rt := range a.routes {
		if !seen[rt.Path] {
			seen[rt.Path] = true
			paths = append(paths, rt.Path)
		}
	}
	writeWireOK(w, map[string]any{
		"service":   a.service,
		"endpoints": paths,
		"routes":    WireEndpointRoutes,
	})
}

func (a *app) handleRoutes(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeWireError(w, http.StatusMethodNotAllowed, WireErrorMethodNotAllowed,
			"method not allowed")
		return
	}
	writeWireOK(w, map[string]any{
		"service": a.service,
		"count":   len(a.routes),
		"routes":  a.routes,
	})
}

// writeWireOK 输出四端统一的成功信封：{"ok": true, "data": ...}。
func writeWireOK(w http.ResponseWriter, data any) {
	writeJSON(w, http.StatusOK, map[string]any{
		WireKeyOk:   true,
		WireKeyData: data,
	})
}

// writeWireError 输出四端统一的失败信封：
// {"ok": false, "error": {"code": ..., "message": ...}}。
func writeWireError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]any{
		WireKeyOk: false,
		WireKeyError: map[string]any{
			WireKeyCode:    code,
			WireKeyMessage: message,
		},
	})
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func withCORS(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Origin, Content-Type, authorization")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func parseRunFlags(args []string) (runOptions, error) {
	var opts runOptions
	fs := flag.NewFlagSet("run", flag.ContinueOnError)
	fs.SetOutput(io.Discard)
	fs.IntVar(&opts.port, "port", defaultPort, "management HTTP listen port")
	fs.StringVar(&opts.routesDir, "routes", "", "Dart Frog routes directory (auto-detected when empty)")
	fs.IntVar(&opts.backendPort, "backend-port", defaultBackendPort, "Dart Frog backend listen port")
	fs.StringVar(&opts.dartBin, "dart", "", "path to the dart executable (auto-detected when empty)")
	fs.StringVar(&opts.backendDir, "backend-dir", "", "pre_server directory (auto-detected when empty)")
	fs.BoolVar(&opts.noBackend, "no-backend", false, "start only the management server, without the Dart backend")
	if err := fs.Parse(args); err != nil {
		return opts, err
	}
	if fs.NArg() > 0 {
		return opts, fmt.Errorf("unexpected argument: %s", fs.Arg(0))
	}
	return opts, nil
}

// resolveDartBin finds the dart executable, either explicitly or via PATH.
// The real dart.exe is preferred over the dart.bat shim: the Flutter batch
// wrapper acquires flutter.bat.lock and can hang indefinitely while another
// Flutter/Dart process holds it.
func resolveDartBin(explicit string) (string, error) {
	if explicit != "" {
		if _, err := os.Stat(explicit); err != nil {
			return "", fmt.Errorf("dart executable not found: %s", explicit)
		}
		return explicit, nil
	}
	if p, err := exec.LookPath("dart"); err == nil {
		base := strings.ToLower(filepath.Base(p))
		if strings.HasSuffix(base, ".exe") {
			return p, nil
		}
	}
	// Fall back to the Dart SDK bundled with Flutter.
	if flutter, err := exec.LookPath("flutter"); err == nil {
		flutterRoot := filepath.Dir(filepath.Dir(flutter))
		p := filepath.Join(flutterRoot, "bin", "cache", "dart-sdk", "bin", "dart.exe")
		if _, err := os.Stat(p); err == nil {
			return p, nil
		}
	}
	return "", fmt.Errorf("dart not found in PATH; pass --dart <path>")
}

// resolveBackendDir finds the pre_server directory (containing .dart_frog/server.dart).
func resolveBackendDir(explicit string) (string, error) {
	check := func(dir string) bool {
		_, err := os.Stat(filepath.Join(dir, ".dart_frog", "server.dart"))
		return err == nil
	}
	if explicit != "" {
		if check(explicit) {
			abs, _ := filepath.Abs(explicit)
			return abs, nil
		}
		return "", fmt.Errorf("backend directory not found: %s", explicit)
	}
	candidates := []string{".", "..", "pre_server", "../pre_server"}
	if exe, err := os.Executable(); err == nil {
		candidates = append(candidates, filepath.Join(filepath.Dir(exe), "..", "pre_server"))
	}
	for _, dir := range candidates {
		if check(dir) {
			abs, _ := filepath.Abs(dir)
			return abs, nil
		}
	}
	return "", fmt.Errorf("pre_server directory not found; pass --backend-dir DIR")
}

// startBackend spawns the Dart Frog server as an attached child process and
// waits until its control channel (/health) is reachable.
func (c *CLI) startBackend(opts runOptions) error {
	dartBin, err := resolveDartBin(opts.dartBin)
	if err != nil {
		return err
	}
	dir, err := resolveBackendDir(opts.backendDir)
	if err != nil {
		return err
	}
	controlPort, err := freeLoopbackPort()
	if err != nil {
		return err
	}
	token, err := randomToken()
	if err != nil {
		return err
	}

	c.mu.Lock()
	if c.backend != nil {
		c.mu.Unlock()
		return fmt.Errorf("backend is already running on port %d", c.backend.port)
	}
	c.mu.Unlock()

	cmd := exec.Command(dartBin, "run", ".dart_frog/server.dart")
	cmd.Dir = dir
	appData := filepath.Join(os.TempDir(), "pcli-dart")
	_ = os.MkdirAll(appData, 0o755)
	cmd.Env = append(os.Environ(),
		WireControlPortEnv+"="+strconv.Itoa(controlPort),
		WireControlTokenEnv+"="+token,
		fmt.Sprintf("PORT=%d", opts.backendPort),
		"APPDATA="+appData,
	)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("start backend: %w", err)
	}

	b := &backend{
		cmd:          cmd,
		port:         opts.backendPort,
		done:         make(chan error, 1),
		controlPort:  controlPort,
		controlToken: token,
	}
	go func() {
		err := cmd.Wait()
		c.mu.Lock()
		if c.backend == b {
			c.backend = nil
		}
		c.mu.Unlock()
		b.done <- err
		if err != nil {
			fmt.Fprintf(os.Stderr, "backend process exited unexpectedly: %v\n", err)
		}
	}()
	c.backend = b

	fmt.Printf("Backend (Dart Frog) starting on port %d (pid %d)...\n", opts.backendPort, cmd.Process.Pid)
	if err := waitForBackend(b, backendReadyTimeout); err != nil {
		killProcessTree(cmd)
		<-b.done
		return err
	}
	fmt.Printf("Backend ready on port %d.\n", opts.backendPort)
	return nil
}

// waitForBackend polls the backend control channel until /health answers.
func waitForBackend(b *backend, timeout time.Duration) error {
	healthURL := fmt.Sprintf("http://127.0.0.1:%d%s", b.controlPort, WireEndpointHealth)
	client := &http.Client{Timeout: 2 * time.Second}
	deadline := time.Now().Add(timeout)
	for {
		resp, err := client.Get(healthURL)
		if err == nil {
			resp.Body.Close()
			if resp.StatusCode == http.StatusOK {
				return nil
			}
		}
		if len(b.done) > 0 {
			return fmt.Errorf("backend exited during startup")
		}
		if time.Now().After(deadline) {
			return fmt.Errorf("backend did not become ready within %s; check the output above", timeout)
		}
		time.Sleep(500 * time.Millisecond)
	}
}

// freeLoopbackPort picks an available TCP port on the loopback interface.
func freeLoopbackPort() (int, error) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, err
	}
	port := ln.Addr().(*net.TCPAddr).Port
	ln.Close()
	return port, nil
}

// randomToken generates a 32-character hex token for the control channel.
func randomToken() (string, error) {
	buf := make([]byte, 16)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

// killProcessTree terminates a child process and its descendants
// (taskkill /T on Windows, where killing only the direct child can orphan it).
func killProcessTree(cmd *exec.Cmd) {
	if runtime.GOOS == "windows" {
		taskkill := exec.Command("taskkill", "/pid", strconv.Itoa(cmd.Process.Pid), "/T", "/F")
		_ = taskkill.Run()
		return
	}
	_ = cmd.Process.Kill()
}

// stopBackend asks the Dart server to run its shutdown hook through the
// control channel, waits for a clean exit, and kills the process tree as a
// last resort.
func (c *CLI) stopBackend(timeout time.Duration) error {
	c.mu.Lock()
	b := c.backend
	c.backend = nil
	c.mu.Unlock()
	if b == nil {
		return nil
	}

	req, err := http.NewRequest(http.MethodPost,
		fmt.Sprintf("http://127.0.0.1:%d%s", b.controlPort, WireEndpointShutdown), nil)
	if err != nil {
		return err
	}
	req.Header.Set(WireAuthHeader, WireBearerPrefix+b.controlToken)
	client := &http.Client{Timeout: 5 * time.Second}
	if resp, err := client.Do(req); err != nil {
		fmt.Fprintln(os.Stderr, "warning: control request failed:", err)
	} else {
		resp.Body.Close()
	}

	select {
	case err := <-b.done:
		if err != nil {
			return fmt.Errorf("backend exited with error: %w", err)
		}
		fmt.Printf("Backend on port %d stopped cleanly.\n", b.port)
		return nil
	case <-time.After(timeout):
		killProcessTree(b.cmd)
		<-b.done
		return fmt.Errorf("backend did not shut down within %s; killed", timeout)
	}
}

func parseRoutesFlag(args []string) (string, error) {
	fs := flag.NewFlagSet("routes", flag.ContinueOnError)
	fs.SetOutput(io.Discard)
	var dir string
	fs.StringVar(&dir, "routes", "", "Dart Frog routes directory (auto-detected when empty)")
	if err := fs.Parse(args); err != nil {
		return "", err
	}
	if fs.NArg() > 0 {
		return "", fmt.Errorf("unexpected argument: %s", fs.Arg(0))
	}
	return dir, nil
}

func printHelp(w io.Writer) {
	fmt.Fprintf(w, `%s %s - interactive CLI for pre_server

Usage:
  %s                  start interactive mode
  %s <command>        run a single command

Commands:
  run [--port N] [--backend-port N] [--dart PATH] [--backend-dir DIR] [--no-backend] [--routes DIR]
                                  start the management server (default port: %d)
                                  and the Dart Frog backend (default port: %d);
                                  with an interactive terminal, keeps accepting
                                  commands (status / routes / exit) after startup;
                                  fails with the owning PID if a port is in use
  routes [--routes DIR]           list routes discovered from the Dart Frog routes directory
  status                          show server status
  version                         show version
  exit, quit                      run the backend shutdown hook, stop the servers, and exit
  help                            show this help

HTTP API (available after 'run'):
  GET /routes                     returns all registered routes as JSON

How shutdown works:
  pcli starts the Dart server as an attached child process with a local control
  channel. 'exit' POSTs to the control /shutdown endpoint; pre_server/main.dart
  runs its onShutdown hook, closes the HTTP server, then exits. Ctrl+C triggers
  the same path.

`, programName, version, programName, programName, defaultPort, defaultBackendPort)
}
