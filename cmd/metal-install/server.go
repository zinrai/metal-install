package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"

	"github.com/zinrai/metal-install/internal/data"
	"github.com/zinrai/metal-install/internal/datadir"
	"github.com/zinrai/metal-install/internal/render"
)

func serverCmd(args []string) error {
	fs := flag.NewFlagSet("server", flag.ContinueOnError)
	dataDir := fs.String("data-dir", ".", "path to data directory")
	stateDir := fs.String("state-dir", "./state", "path to state directory (nodes/, configs/)")
	listen := fs.String("listen", ":8080", "listen address")
	if err := fs.Parse(args); err != nil {
		return err
	}

	ds, err := datadir.Load(*dataDir)
	if err != nil {
		return fmt.Errorf("load data dir: %w", err)
	}
	log.Printf("loaded: %d machines, %d os, %d templates",
		len(ds.Machines), len(ds.OS), len(ds.Templates))

	if err := os.MkdirAll(filepath.Join(*stateDir, "nodes"), 0o755); err != nil {
		return fmt.Errorf("mkdir state/nodes: %w", err)
	}
	if err := os.MkdirAll(filepath.Join(*stateDir, "configs"), 0o755); err != nil {
		return fmt.Errorf("mkdir state/configs: %w", err)
	}

	srv := &server{ds: ds, stateDir: *stateDir}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", srv.handleHealth)
	mux.HandleFunc("POST /nodes", srv.handleCreateNode)
	mux.HandleFunc("GET /nodes", srv.handleListNodes)
	mux.HandleFunc("GET /nodes/{node_id}", srv.handleGetNode)
	mux.HandleFunc("DELETE /nodes/{node_id}", srv.handleDeleteNode)
	mux.HandleFunc("GET /configs/{node_id}/{file...}", srv.handleGetConfig)

	log.Printf("listening on %s", *listen)
	return http.ListenAndServe(*listen, mux)
}

type server struct {
	ds       *data.DataSet
	stateDir string
	mu       sync.Mutex
}

// Not "." either: it names the configs directory itself, and removing
// that node's artifacts would remove every node's.
func validNodeID(id string) bool {
	return id != "" && id != "." && !strings.Contains(id, "/") && !strings.Contains(id, "..")
}

func (s *server) nodePath(id string) string {
	return filepath.Join(s.stateDir, "nodes", id+".json")
}

func (s *server) configDir(id string) string {
	return filepath.Join(s.stateDir, "configs", id)
}

// The node file first, not the artifacts: it is what lets them be served,
// so no request sees them half removed. Not an error when either is
// already gone: a retried removal should succeed.
func (s *server) remove(id string) error {
	if err := os.Remove(s.nodePath(id)); err != nil && !os.IsNotExist(err) {
		return err
	}
	return os.RemoveAll(s.configDir(id))
}

func (s *server) registered(id string) bool {
	_, err := os.Stat(s.nodePath(id))
	return err == nil
}

func (s *server) register(spec *data.Spec, files map[string][]byte) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	// Removed, not written over: a node registered again for another OS
	// would keep the first one's files next to the new ones.
	if err := s.remove(spec.NodeID); err != nil {
		return fmt.Errorf("remove previous registration: %w", err)
	}
	if err := writeArtifacts(s.configDir(spec.NodeID), files); err != nil {
		return fmt.Errorf("write artifacts: %w", err)
	}
	nodeBytes, err := json.MarshalIndent(spec, "", "  ")
	if err != nil {
		return fmt.Errorf("marshal: %w", err)
	}
	if err := os.WriteFile(s.nodePath(spec.NodeID), nodeBytes, 0o644); err != nil {
		return fmt.Errorf("write node: %w", err)
	}
	return nil
}

func (s *server) deregister(id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	return s.remove(id)
}

func (s *server) handleHealth(w http.ResponseWriter, r *http.Request) {
	fmt.Fprintln(w, "ok")
}

func (s *server) handleCreateNode(w http.ResponseWriter, r *http.Request) {
	var spec data.Spec
	if err := json.NewDecoder(r.Body).Decode(&spec); err != nil {
		http.Error(w, "decode spec: "+err.Error(), http.StatusBadRequest)
		return
	}

	if !validNodeID(spec.NodeID) {
		http.Error(w, "invalid node_id", http.StatusBadRequest)
		return
	}

	result, err := render.Render(render.Request{
		DataSet: s.ds,
		Spec:    &spec,
	})
	if err != nil {
		http.Error(w, "render: "+err.Error(), http.StatusBadRequest)
		return
	}

	if err := s.register(&spec, result.Files); err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	files := make([]string, 0, len(result.Files))
	for name := range result.Files {
		files = append(files, name)
	}
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]any{
		"node_id": spec.NodeID,
		"files":   files,
	})
}

func (s *server) handleListNodes(w http.ResponseWriter, r *http.Request) {
	entries, err := os.ReadDir(filepath.Join(s.stateDir, "nodes"))
	if err != nil {
		http.Error(w, "read nodes dir: "+err.Error(), http.StatusInternalServerError)
		return
	}
	ids := make([]string, 0, len(entries))
	for _, e := range entries {
		name := e.Name()
		if strings.HasSuffix(name, ".json") {
			ids = append(ids, strings.TrimSuffix(name, ".json"))
		}
	}
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]any{"nodes": ids})
}

func (s *server) handleGetNode(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("node_id")
	if !validNodeID(id) {
		http.Error(w, "invalid node_id", http.StatusBadRequest)
		return
	}
	b, err := os.ReadFile(s.nodePath(id))
	if err != nil {
		if os.IsNotExist(err) {
			http.Error(w, "not found", http.StatusNotFound)
			return
		}
		http.Error(w, "read: "+err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	w.Write(b)
}

func (s *server) handleDeleteNode(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("node_id")
	if !validNodeID(id) {
		http.Error(w, "invalid node_id", http.StatusBadRequest)
		return
	}
	if err := s.deregister(id); err != nil {
		http.Error(w, "remove: "+err.Error(), http.StatusInternalServerError)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) handleGetConfig(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("node_id")
	file := r.PathValue("file")
	if !validNodeID(id) {
		http.Error(w, "invalid node_id", http.StatusBadRequest)
		return
	}
	if !s.registered(id) {
		http.NotFound(w, r)
		return
	}
	for _, seg := range strings.Split(file, "/") {
		if seg == "" || seg == "." || seg == ".." {
			http.Error(w, "invalid file path", http.StatusBadRequest)
			return
		}
	}
	configRoot := s.configDir(id)
	fullpath := filepath.Join(configRoot, filepath.FromSlash(file))
	// Not left to the segment check alone: this one looks at the
	// resolved path, so it holds however the path was built.
	if !strings.HasPrefix(fullpath+string(filepath.Separator), configRoot+string(filepath.Separator)) {
		http.Error(w, "invalid file path", http.StatusBadRequest)
		return
	}
	http.ServeFile(w, r, fullpath)
}
