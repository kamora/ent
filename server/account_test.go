package main

import (
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"io"
	"log"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"net/url"
	"os"
	"regexp"
	"strings"
	"testing"
	"time"
)

// verifierForm is RFC 7636's rule for a PKCE code verifier, which GitHub enforces.
var verifierForm = regexp.MustCompile(`^[A-Za-z0-9._~-]{43,128}$`)

// A stand-in for GitHub: it checks the code exchange as GitHub would, PKCE included, and knows one account.
type fakeGitHub struct {
	server    *httptest.Server
	challenge string
	callback  string
	login     string
	broken    bool
}

func newFakeGitHub(t *testing.T) *fakeGitHub {
	t.Helper()
	g := &fakeGitHub{login: "octo"}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /login/oauth/access_token", func(w http.ResponseWriter, r *http.Request) {
		if err := r.ParseForm(); err != nil {
			t.Error(err)
		}

		verifier := sha256.Sum256([]byte(r.Form.Get("code_verifier")))
		answer := map[string]string{"access_token": "gh_token"}
		switch {
		case g.broken:
			w.WriteHeader(http.StatusBadRequest)
			answer = map[string]string{"error": "server_error", "error_description": "down"}
		case r.Form.Get("client_id") != "id" || r.Form.Get("client_secret") != "secret":
			answer = map[string]string{"error": "incorrect_client_credentials"}
		case r.Form.Get("code") != "good":
			answer = map[string]string{"error": "bad_verification_code"}
		case !verifierForm.MatchString(r.Form.Get("code_verifier")):
			w.WriteHeader(http.StatusBadRequest)
			answer = map[string]string{"error": "invalid_grant", "error_description": "Per RFC 7636, PKCE code_verifiers must be between 43 and 128 characters long"}
		case r.Form.Get("redirect_uri") != g.callback:
			answer = map[string]string{"error": "redirect_uri_mismatch"}
		case base64.RawURLEncoding.EncodeToString(verifier[:]) != g.challenge:
			answer = map[string]string{"error": "invalid_grant"}
		}

		if err := json.NewEncoder(w).Encode(answer); err != nil {
			t.Error(err)
		}
	})
	mux.HandleFunc("GET /user", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer gh_token" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}

		if err := json.NewEncoder(w).Encode(map[string]any{"id": 4242, "login": g.login}); err != nil {
			t.Error(err)
		}
	})
	g.server = httptest.NewServer(mux)
	t.Cleanup(g.server.Close)
	return g
}

// site is the whole backend over a fresh database, signing in with a fake GitHub, and a browser for it that keeps
// cookies and does not follow redirects.
type site struct {
	t       *testing.T
	store   *Store
	github  *fakeGitHub
	url     string
	browser *http.Client
}

func newSite(t *testing.T, signIn bool) *site {
	t.Helper()
	f := newFixture(t)
	for _, statement := range []string{"DELETE FROM sessions", "UPDATE api_keys SET user_id = NULL", "DELETE FROM users"} {
		if _, err := f.store.db.Exec(statement); err != nil {
			t.Fatal(err)
		}
	}

	docs, err := LoadDocs(map[string]string{"0.1": ".."})
	if err != nil {
		t.Fatal(err)
	}

	fake := newFakeGitHub(t)
	var handler http.Handler
	web := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		handler.ServeHTTP(w, r)
	}))
	t.Cleanup(web.Close)
	var github *GitHub
	if signIn {
		github = NewGitHub("id", "secret", web.URL+"/auth/github/callback")
		github.Site = fake.server.URL
		github.API = fake.server.URL
		fake.callback = github.Callback
	}

	handler = NewSite(f.store, docs, []string{"127.0.0.1"}, github, web.URL)
	jar, err := cookiejar.New(nil)
	if err != nil {
		t.Fatal(err)
	}

	return &site{t: t, store: f.store, github: fake, url: web.URL, browser: &http.Client{
		Jar: jar,
		CheckRedirect: func(*http.Request, []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}}
}

func (s *site) do(method, path string, origin bool) (int, http.Header, string) {
	s.t.Helper()
	request, err := http.NewRequest(method, s.url+path, nil)
	if err != nil {
		s.t.Fatal(err)
	}

	if origin {
		request.Header.Set("Origin", s.url)
	}

	response, err := s.browser.Do(request)
	if err != nil {
		s.t.Fatal(err)
	}

	defer func() {
		if err := response.Body.Close(); err != nil {
			s.t.Error(err)
		}
	}()
	body, err := io.ReadAll(response.Body)
	if err != nil {
		s.t.Fatal(err)
	}

	return response.StatusCode, response.Header, string(body)
}

// signIn goes to GitHub and comes back with code and the state GitHub was given; it returns the callback's status.
func (s *site) signIn(code string) int {
	s.t.Helper()
	status, headers, _ := s.do(http.MethodGet, "/auth/github", false)
	if status != http.StatusFound {
		s.t.Fatalf("sign-in started with %d", status)
	}

	authorize, err := url.Parse(headers.Get("Location"))
	if err != nil {
		s.t.Fatal(err)
	}

	if !strings.HasPrefix(authorize.String(), s.github.server.URL+"/login/oauth/authorize?") {
		s.t.Fatalf("sent to %s", authorize)
	}

	if authorize.Query().Get("scope") != "" {
		s.t.Errorf("asked for scope %q", authorize.Query().Get("scope"))
	}

	s.github.challenge = authorize.Query().Get("code_challenge")
	status, headers, _ = s.do(http.MethodGet, "/auth/github/callback?"+url.Values{
		"code":  {code},
		"state": {authorize.Query().Get("state")},
	}.Encode(), false)
	if status == http.StatusFound && headers.Get("Location") != "/account" {
		s.t.Errorf("signed in, then sent to %s", headers.Get("Location"))
	}

	return status
}

var shownKey = regexp.MustCompile(`<pre><code>(ent_[A-Za-z0-9_-]+)</code></pre>`)

// newKey presses the key button and returns the key the page shows.
func (s *site) newKey() string {
	s.t.Helper()
	status, _, body := s.do(http.MethodPost, "/account/key", true)
	if status != http.StatusOK {
		s.t.Fatalf("key button: %d", status)
	}

	match := shownKey.FindStringSubmatch(body)
	if match == nil {
		s.t.Fatal("the page shows no key")
	}

	return match[1]
}

// works tells whether key opens an MCP session.
func (s *site) works(key string) bool {
	s.t.Helper()
	return (&fixture{t: s.t, store: s.store, url: s.url + "/mcp"}).post(initialize, key, "").status == http.StatusOK
}

func TestWithoutAnOAuthAppTheAccountPageSaysSignInIsNotSetUp(t *testing.T) {
	s := newSite(t, false)
	if _, _, body := s.do(http.MethodGet, "/account", false); !strings.Contains(body, "Sign-in is not set up") {
		t.Error("the page does not say so")
	}

	if status, _, _ := s.do(http.MethodGet, "/auth/github", false); status != http.StatusServiceUnavailable {
		t.Errorf("sign-in answered %d", status)
	}
}

func TestSomeoneNotSignedInIsOfferedGitHub(t *testing.T) {
	status, headers, body := newSite(t, true).do(http.MethodGet, "/account", false)
	if status != http.StatusOK {
		t.Errorf("status %d", status)
	}

	if !strings.Contains(body, `href="/auth/github"`) {
		t.Error("no sign-in button")
	}

	if headers.Get("Cache-Control") != "no-store" {
		t.Errorf("Cache-Control %q", headers.Get("Cache-Control"))
	}
}

func TestSigningInWithGitHubShowsTheAccountAndNoKeyYet(t *testing.T) {
	s := newSite(t, true)
	if status := s.signIn("good"); status != http.StatusFound {
		t.Fatalf("callback %d", status)
	}

	_, _, body := s.do(http.MethodGet, "/account", false)
	if !strings.Contains(body, "<strong>octo</strong>") {
		t.Error("the page does not name the account")
	}

	if !strings.Contains(body, "Create my key") {
		t.Error("no button to create a key")
	}
}

func TestTheNewKeyIsShownOnceAndOpensTheMCPServer(t *testing.T) {
	s := newSite(t, true)
	s.signIn("good")
	key := s.newKey()
	if !s.works(key) {
		t.Error("the key does not open a session")
	}

	_, _, body := s.do(http.MethodGet, "/account", false)
	if strings.Contains(body, key) {
		t.Error("the page shows the key again")
	}

	if !strings.Contains(body, "…"+key[len(key)-4:]) {
		t.Error("the page does not show how the key ends")
	}

	if !strings.Contains(body, "<strong>0</strong> of its 1000 calls") {
		t.Error("the page does not show today's calls")
	}
}

func TestAReplacedKeyStopsAtOnceAndTodaysCallsStillCount(t *testing.T) {
	s := newSite(t, true)
	s.signIn("good")
	old := s.newKey()
	f := &fixture{t: t, store: s.store, url: s.url + "/mcp"}
	f.post(reading, old, f.open(old))
	replaced := s.newKey()
	if s.works(old) {
		t.Error("the old key still works")
	}

	if !s.works(replaced) {
		t.Error("the new key does not work")
	}

	if _, _, body := s.do(http.MethodGet, "/account", false); !strings.Contains(body, "<strong>1</strong> of its") {
		t.Error("replacing the key reset today's count")
	}
}

func TestASignInWhoseStateDoesNotMatchIsRefused(t *testing.T) {
	s := newSite(t, true)
	if status, _, _ := s.do(http.MethodGet, "/auth/github/callback?code=good&state=forged", false); status != http.StatusBadRequest {
		t.Errorf("without the cookie: %d", status)
	}

	s.do(http.MethodGet, "/auth/github", false)
	if status, _, _ := s.do(http.MethodGet, "/auth/github/callback?code=good&state=forged", false); status != http.StatusBadRequest {
		t.Errorf("with another state: %d", status)
	}
}

func TestACodeGitHubDoesNotConfirmSignsNobodyIn(t *testing.T) {
	s := newSite(t, true)
	if status := s.signIn("bad"); status != http.StatusBadGateway {
		t.Errorf("status %d", status)
	}

	if _, _, body := s.do(http.MethodGet, "/account", false); strings.Contains(body, "octo") {
		t.Error("signed in anyway")
	}
}

func TestWhenGitHubFailsTheSignInSaysSoAndTheLogKeepsGitHubsReason(t *testing.T) {
	s := newSite(t, true)
	s.github.broken = true
	var logged strings.Builder
	log.SetOutput(&logged)
	t.Cleanup(func() {
		log.SetOutput(os.Stderr)
	})
	if status := s.signIn("good"); status != http.StatusBadGateway {
		t.Errorf("status %d", status)
	}

	if !strings.Contains(logged.String(), "server_error") {
		t.Errorf("the log does not say why: %q", logged.String())
	}
}

func TestTheKeyButtonOnlyWorksFromTheSite(t *testing.T) {
	s := newSite(t, true)
	s.signIn("good")
	if status, _, _ := s.do(http.MethodPost, "/account/key", false); status != http.StatusForbidden {
		t.Errorf("status %d", status)
	}

	user, err := s.store.SignIn(4242, "octo")
	if err != nil {
		t.Fatal(err)
	}

	if key, err := s.store.UserKey(user.ID); err != nil || key != nil {
		t.Errorf("a key was made: %v %v", key, err)
	}
}

func TestSigningOutEndsTheSession(t *testing.T) {
	s := newSite(t, true)
	s.signIn("good")
	if status, _, _ := s.do(http.MethodPost, "/auth/signout", true); status != http.StatusSeeOther {
		t.Errorf("status %d", status)
	}

	var sessions int
	if err := s.store.db.QueryRow("SELECT COUNT(*) FROM sessions").Scan(&sessions); err != nil {
		t.Fatal(err)
	}

	if sessions != 0 {
		t.Errorf("%d sessions left", sessions)
	}

	if _, _, body := s.do(http.MethodGet, "/account", false); strings.Contains(body, "octo") {
		t.Error("still signed in")
	}
}

func TestAnExpiredSessionNamesNobody(t *testing.T) {
	s := newSite(t, true)
	user, err := s.store.SignIn(4242, "octo")
	if err != nil {
		t.Fatal(err)
	}

	token, err := s.store.NewSession(user.ID, -time.Minute)
	if err != nil {
		t.Fatal(err)
	}

	if found, err := s.store.SessionUser(token); err != nil || found != nil {
		t.Errorf("an expired session names %v (%v)", found, err)
	}
}

func TestSigningInAgainKeepsOneUserWithTheNewName(t *testing.T) {
	s := newSite(t, true)
	s.signIn("good")
	s.github.login = "octo-renamed"
	s.signIn("good")
	var users int
	var login string
	if err := s.store.db.QueryRow("SELECT COUNT(*), MAX(login) FROM users").Scan(&users, &login); err != nil {
		t.Fatal(err)
	}

	if users != 1 || login != "octo-renamed" {
		t.Errorf("%d users, login %s", users, login)
	}
}

func TestTheDatabaseKeepsNoSessionToken(t *testing.T) {
	s := newSite(t, true)
	s.signIn("good")
	address, err := url.Parse(s.url)
	if err != nil {
		t.Fatal(err)
	}

	var stored string
	if err := s.store.db.QueryRow("SELECT hash FROM sessions").Scan(&stored); err != nil {
		t.Fatal(err)
	}

	for _, cookie := range s.browser.Jar.Cookies(address) {
		if cookie.Name == sessionCookie && cookie.Value == stored {
			t.Error("the database holds the session's token itself")
		}
	}
}
