package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

// Gate lets only callers with a personal key through to next, and counts their tool calls against the key's daily
// limit. A refusal is an HTTP error with its reason in plain text. A session belongs to the key that first used it,
// and no other key may use it.
type Gate struct {
	store *Store
	next  http.Handler

	mu     sync.Mutex
	owners map[string]int64
}

// NewGate guards next with store's keys.
func NewGate(store *Store, next http.Handler) *Gate {
	return &Gate{store: store, next: next, owners: map[string]int64{}}
}

func (g *Gate) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	if !ok {
		refuse(w, http.StatusUnauthorized, "Ent's MCP server needs a personal key, free of charge: send it as the "+
			`header "Authorization: Bearer <key>".`, challenge)
		return
	}

	key, err := g.store.Find(strings.TrimSpace(token))
	if err != nil {
		fail(w, err)
		return
	}

	if key == nil {
		refuse(w, http.StatusUnauthorized, "This key is not known here.", challenge)
		return
	}

	if key.Blocked {
		refuse(w, http.StatusForbidden, "This key is blocked.", nil)
		return
	}

	if session := r.Header.Get("Mcp-Session-Id"); session != "" {
		if !g.own(session, key.ID) {
			refuse(w, http.StatusForbidden, "This session belongs to another key.", nil)
			return
		}
	}

	if r.Method == http.MethodPost {
		body, err := io.ReadAll(r.Body)
		if err != nil {
			refuse(w, http.StatusBadRequest, "The request could not be read.", nil)
			return
		}

		// A batch of messages could hide tool calls from the count, and current MCP versions send one message a request.
		if bytes.HasPrefix(bytes.TrimSpace(body), []byte("[")) {
			refuse(w, http.StatusBadRequest, "Batches of messages are not accepted; send one message per request.", nil)
			return
		}

		r.Body = io.NopCloser(bytes.NewReader(body))
		if call(body) {
			spent, err := g.store.Spend(key.ID, key.Limit)
			if err != nil {
				fail(w, err)
				return
			}

			if !spent {
				refuse(w, http.StatusTooManyRequests, fmt.Sprintf("This key has made its %d calls for today; the "+
					"count starts again at midnight UTC.", key.Limit), map[string]string{"Retry-After": untilMidnight()})
				return
			}
		}
	}

	g.next.ServeHTTP(w, r)
}

var challenge = map[string]string{"WWW-Authenticate": `Bearer realm="ent"`}

// own gives session to the key with id when the session is new; false when it is another key's.
func (g *Gate) own(session string, id int64) bool {
	g.mu.Lock()
	defer g.mu.Unlock()
	owner, ok := g.owners[session]
	if !ok {
		g.owners[session] = id
		return true
	}

	return owner == id
}

// call tells whether body is a tool call: the only request that reads the docs, so the one that counts.
func call(body []byte) bool {
	var message struct {
		Method string `json:"method"`
	}

	if err := json.Unmarshal(body, &message); err != nil {
		return false
	}

	return message.Method == "tools/call"
}

// Hosts answers through next only to requests for the host names in names; others get 403. Behind nginx it is the
// guard against DNS rebinding.
func Hosts(names []string, next http.Handler) http.Handler {
	allowed := map[string]bool{}
	for _, name := range names {
		allowed[name] = true
	}

	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !allowed[hostname(r.Host)] {
			refuse(w, http.StatusForbidden, fmt.Sprintf("This server does not answer to %s.", r.Host), nil)
			return
		}

		next.ServeHTTP(w, r)
	})
}

func hostname(host string) string {
	name, _, err := net.SplitHostPort(host)
	if err != nil {
		return host
	}

	return name
}

// untilMidnight is the seconds until the next day starts in UTC.
func untilMidnight() string {
	now := time.Now().UTC()
	return fmt.Sprint(int(now.Truncate(24*time.Hour).Add(24*time.Hour).Sub(now).Seconds()) + 1)
}

func refuse(w http.ResponseWriter, status int, reason string, headers map[string]string) {
	for name, value := range headers {
		w.Header().Set(name, value)
	}

	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(status)
	if _, err := fmt.Fprintln(w, reason); err != nil {
		log.Printf("answer %d: %v", status, err)
	}
}

func fail(w http.ResponseWriter, err error) {
	log.Printf("database: %v", err)
	refuse(w, http.StatusInternalServerError, "Something went wrong on the server.", nil)
}
