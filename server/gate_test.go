package main

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"strconv"
	"strings"
	"testing"

	"github.com/modelcontextprotocol/go-sdk/mcp"
)

// These tests need a MariaDB database they may empty, named by ENT_TEST_DATABASE in the driver's form, such as
// me@unix(/tmp/mysql.sock)/ent_test.

// answer is one HTTP answer: its status and headers, and its body.
type answer struct {
	status  int
	headers http.Header
	body    string
}

// fixture is a gated server over the repository's docs, with an empty key store.
type fixture struct {
	t     *testing.T
	store *Store
	url   string
}

func newFixture(t *testing.T) *fixture {
	t.Helper()
	dsn := os.Getenv("ENT_TEST_DATABASE")
	if dsn == "" {
		t.Skip("ENT_TEST_DATABASE names no database to test the gate against")
	}

	store, err := OpenStore(dsn)
	if err != nil {
		t.Fatal(err)
	}

	for _, statement := range []string{"DELETE FROM api_usage", "DELETE FROM api_keys"} {
		if _, err := store.db.Exec(statement); err != nil {
			t.Fatal(err)
		}
	}

	docs, err := LoadDocs(map[string]string{"0.1": ".."})
	if err != nil {
		t.Fatal(err)
	}

	server := NewMCP(docs)
	handler := mcp.NewStreamableHTTPHandler(func(*http.Request) *mcp.Server {
		return server
	}, &mcp.StreamableHTTPOptions{DisableLocalhostProtection: true})
	web := httptest.NewServer(NewGate(store, []string{"127.0.0.1"}, handler))
	t.Cleanup(func() {
		web.Close()
		if err := store.Close(); err != nil {
			t.Error(err)
		}
	})
	return &fixture{t: t, store: store, url: web.URL + "/mcp"}
}

func (f *fixture) key(name string, limit int) string {
	f.t.Helper()
	token, err := f.store.Add(name, limit)
	if err != nil {
		f.t.Fatal(err)
	}

	return token
}

func (f *fixture) post(message, key, session string, headers ...string) answer {
	f.t.Helper()
	request, err := http.NewRequest(http.MethodPost, f.url, strings.NewReader(message))
	if err != nil {
		f.t.Fatal(err)
	}

	request.Header.Set("Content-Type", "application/json")
	request.Header.Set("Accept", "application/json, text/event-stream")
	request.Header.Set("MCP-Protocol-Version", "2025-06-18")
	if key != "" {
		request.Header.Set("Authorization", "Bearer "+key)
	}

	if session != "" {
		request.Header.Set("Mcp-Session-Id", session)
	}

	for i := 0; i+1 < len(headers); i += 2 {
		request.Header.Set(headers[i], headers[i+1])
	}

	// Go's client sends the request's Host field, never a Host header.
	if host := request.Header.Get("Host"); host != "" {
		request.Host = host
	}

	response, err := http.DefaultClient.Do(request)
	if err != nil {
		f.t.Fatal(err)
	}

	defer func() {
		if err := response.Body.Close(); err != nil {
			f.t.Error(err)
		}
	}()
	body, err := io.ReadAll(response.Body)
	if err != nil {
		f.t.Fatal(err)
	}

	return answer{status: response.StatusCode, headers: response.Header, body: string(body)}
}

const initialize = `{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18",` +
	`"capabilities":{},"clientInfo":{"name":"test","version":"1"}}}`

const reading = `{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"read_doc",` +
	`"arguments":{"path":"docs/quickstart.md"}}}`

// open starts a session with key and returns its id.
func (f *fixture) open(key string) string {
	f.t.Helper()
	opened := f.post(initialize, key, "")
	if opened.status != http.StatusOK {
		f.t.Fatalf("initialize: %d %s", opened.status, opened.body)
	}

	session := opened.headers.Get("Mcp-Session-Id")
	f.post(`{"jsonrpc":"2.0","method":"notifications/initialized"}`, key, session)
	return session
}

// resultText is the text of the tool result in a's body.
func resultText(t *testing.T, a answer) string {
	t.Helper()
	for line := range strings.Lines(a.body) {
		data, ok := strings.CutPrefix(strings.TrimSpace(line), "data: ")
		if !ok {
			continue
		}

		var message struct {
			Result struct {
				Content []struct {
					Text string `json:"text"`
				} `json:"content"`
			} `json:"result"`
		}

		if err := json.Unmarshal([]byte(data), &message); err != nil {
			t.Fatal(err)
		}

		return message.Result.Content[0].Text
	}

	t.Fatalf("no message in %q", a.body)
	return ""
}

func (f *fixture) calls(name string) int {
	f.t.Helper()
	all, err := f.store.List()
	if err != nil {
		f.t.Fatal(err)
	}

	for _, key := range all {
		if key.Name == name {
			calls, err := f.store.Calls(key.ID)
			if err != nil {
				f.t.Fatal(err)
			}

			return calls
		}
	}

	f.t.Fatalf("no key %s", name)
	return 0
}

func TestWithoutAKeyACallerGets401ToldHowToSendOne(t *testing.T) {
	got := newFixture(t).post(initialize, "", "")
	if got.status != http.StatusUnauthorized {
		t.Errorf("status %d", got.status)
	}

	if !strings.HasPrefix(got.headers.Get("WWW-Authenticate"), "Bearer") {
		t.Errorf("challenge %q", got.headers.Get("WWW-Authenticate"))
	}

	if !strings.HasPrefix(got.headers.Get("Content-Type"), "text/plain") {
		t.Errorf("content type %q", got.headers.Get("Content-Type"))
	}

	if !strings.Contains(got.body, "Authorization: Bearer <key>") {
		t.Errorf("body %q", got.body)
	}
}

func TestAKeyTheServerDoesNotHaveGets401(t *testing.T) {
	f := newFixture(t)
	f.key("someone", 10)
	got := f.post(initialize, "ent_guessed", "")
	if got.status != http.StatusUnauthorized {
		t.Errorf("status %d", got.status)
	}

	if strings.TrimSpace(got.body) != "This key is not known here." {
		t.Errorf("body %q", got.body)
	}
}

func TestAKeyReadsTheDocsAndEachCallIsCounted(t *testing.T) {
	f := newFixture(t)
	key := f.key("someone", 10)
	session := f.open(key)
	want, err := os.ReadFile("../docs/quickstart.md")
	if err != nil {
		t.Fatal(err)
	}

	got := f.post(reading, key, session)
	if got.status != http.StatusOK {
		t.Fatalf("status %d: %s", got.status, got.body)
	}

	if resultText(t, got) != string(want) {
		t.Error("read_doc did not give the quickstart")
	}

	f.post(reading, key, session)
	if calls := f.calls("someone"); calls != 2 {
		t.Errorf("%d calls counted", calls)
	}
}

func TestPastItsDailyLimitAKeyGets429WithTheSecondsUntilTheCountStartsAgain(t *testing.T) {
	f := newFixture(t)
	key := f.key("someone", 2)
	session := f.open(key)
	f.post(reading, key, session)
	f.post(reading, key, session)
	got := f.post(reading, key, session)
	if got.status != http.StatusTooManyRequests {
		t.Errorf("status %d", got.status)
	}

	if !strings.Contains(got.body, "midnight UTC") {
		t.Errorf("body %q", got.body)
	}

	if seconds, err := strconv.Atoi(got.headers.Get("Retry-After")); err != nil || seconds < 1 || seconds > 86400 {
		t.Errorf("Retry-After %q", got.headers.Get("Retry-After"))
	}

	if calls := f.calls("someone"); calls != 2 {
		t.Errorf("%d calls counted", calls)
	}
}

func TestABlockedKeyGets403AtOnceInASessionItAlreadyHas(t *testing.T) {
	f := newFixture(t)
	key := f.key("someone", 10)
	session := f.open(key)
	if got := f.post(reading, key, session); got.status != http.StatusOK {
		t.Fatalf("status %d before blocking", got.status)
	}

	found, err := f.store.Find(key)
	if err != nil {
		t.Fatal(err)
	}

	if _, err := f.store.SetBlocked(found.ID, true); err != nil {
		t.Fatal(err)
	}

	got := f.post(reading, key, session)
	if got.status != http.StatusForbidden {
		t.Errorf("status %d", got.status)
	}

	if strings.TrimSpace(got.body) != "This key is blocked." {
		t.Errorf("body %q", got.body)
	}
}

func TestAnotherKeyGets403InAKeysSession(t *testing.T) {
	f := newFixture(t)
	first := f.key("first", 10)
	second := f.key("second", 10)
	if got := f.post(reading, second, f.open(first)); got.status != http.StatusForbidden {
		t.Errorf("status %d", got.status)
	}

	if calls := f.calls("second"); calls != 0 {
		t.Errorf("%d calls counted", calls)
	}
}

func TestAForeignHostNameGets403(t *testing.T) {
	f := newFixture(t)
	if got := f.post(initialize, f.key("someone", 10), "", "Host", "evil.example"); got.status != http.StatusForbidden {
		t.Errorf("status %d", got.status)
	}
}

func TestABatchOfMessagesGets400AndIsNotCounted(t *testing.T) {
	f := newFixture(t)
	key := f.key("someone", 10)
	session := f.open(key)
	if got := f.post("["+reading+","+reading+"]", key, session); got.status != http.StatusBadRequest {
		t.Errorf("status %d", got.status)
	}

	if calls := f.calls("someone"); calls != 0 {
		t.Errorf("%d calls counted", calls)
	}
}

func TestTheDatabaseKeepsNoKey(t *testing.T) {
	f := newFixture(t)
	key := f.key("someone", 10)
	var stored string
	if err := f.store.db.QueryRow("SELECT hash FROM api_keys").Scan(&stored); err != nil {
		t.Fatal(err)
	}

	if strings.Contains(stored, key) {
		t.Error("the database holds the key itself")
	}

	if stored != Hash(key) {
		t.Error("the database holds something else than the key's hash")
	}
}

// The SDK refuses batches on its own today; the gate must stop them before the SDK, in case a later one accepts them
// and runs tool calls the count never saw.
func TestTheGateStopsABatchBeforeTheServerSeesIt(t *testing.T) {
	f := newFixture(t)
	key := f.key("someone", 10)
	reached := false
	web := httptest.NewServer(NewGate(f.store, []string{"127.0.0.1"}, http.HandlerFunc(func(http.ResponseWriter, *http.Request) {
		reached = true
	})))
	t.Cleanup(web.Close)
	f.url = web.URL + "/mcp"
	if got := f.post("["+reading+"]", key, ""); got.status != http.StatusBadRequest {
		t.Errorf("status %d", got.status)
	}

	if reached {
		t.Error("the batch reached the server")
	}
}
