package main

import (
	"net/http"

	"github.com/modelcontextprotocol/go-sdk/mcp"
)

// NewSite is everything the backend answers, only for the host names in hosts: the MCP server at /mcp behind the
// gate, and the account page with its sign-in. github is nil when the server has no OAuth app; origin is the site's
// public address.
func NewSite(store *Store, docs *Docs, hosts []string, github *GitHub, origin string) http.Handler {
	server := NewMCP(docs)
	handler := mcp.NewStreamableHTTPHandler(func(*http.Request) *mcp.Server {
		return server
	}, &mcp.StreamableHTTPOptions{

		// Behind nginx every request comes from 127.0.0.1 with the public host name, which the SDK's own guard
		// refuses; Hosts answers only to the names given instead.
		DisableLocalhostProtection: true,
	})
	mux := http.NewServeMux()
	mux.Handle("/mcp", NewGate(store, handler))
	NewAccounts(store, github, origin).Routes(mux)
	return Hosts(hosts, mux)
}
