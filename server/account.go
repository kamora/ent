package main

import (
	"embed"
	"html/template"
	"log"
	"net/http"
	"strings"
	"time"
)

//go:embed pages
var pages embed.FS

var page = template.Must(template.ParseFS(pages, "pages/account.html"))

const (
	sessionCookie = "ent_session"
	signInCookie  = "ent_signin"
	sessionLength = 30 * 24 * time.Hour
)

// Accounts is the account page, where someone signs in with GitHub and gets their personal key, and the sign-in
// itself. github is nil when the server has no OAuth app to sign in with.
type Accounts struct {
	store  *Store
	github *GitHub

	// origin is the site's public address, such as https://ent-engine.org: forms must come from it.
	origin string
}

// NewAccounts is the account page over store, signing in with github, at origin.
func NewAccounts(store *Store, github *GitHub, origin string) *Accounts {
	return &Accounts{store: store, github: github, origin: origin}
}

// view is what the page shows.
type view struct {
	SignIn  bool
	Limit   int
	User    *User
	Key     *Key
	Calls   int
	Token   string
	Problem string
}

// Routes adds the account page's paths to mux.
func (a *Accounts) Routes(mux *http.ServeMux) {
	mux.HandleFunc("GET /account", a.show)
	mux.HandleFunc("POST /account/key", a.give)
	mux.HandleFunc("GET /auth/github", a.start)
	mux.HandleFunc("GET /auth/github/callback", a.finish)
	mux.HandleFunc("POST /auth/signout", a.signOut)
}

func (a *Accounts) show(w http.ResponseWriter, r *http.Request) {
	user, err := a.user(r)
	if err != nil {
		a.render(w, http.StatusInternalServerError, view{Problem: "Something went wrong on the server."}, err)
		return
	}

	a.render(w, http.StatusOK, view{User: user}, nil)
}

// give makes the signed-in user's key, or replaces it, and shows it this once.
func (a *Accounts) give(w http.ResponseWriter, r *http.Request) {
	if r.Header.Get("Origin") != a.origin {
		a.render(w, http.StatusForbidden, view{Problem: "This form only works from the account page."}, nil)
		return
	}

	user, err := a.user(r)
	if err != nil {
		a.render(w, http.StatusInternalServerError, view{Problem: "Something went wrong on the server."}, err)
		return
	}

	if user == nil {
		a.render(w, http.StatusUnauthorized, view{Problem: "Sign in first."}, nil)
		return
	}

	token, err := a.store.GiveKey(user, limit)
	if err != nil {
		a.render(w, http.StatusInternalServerError, view{User: user, Problem: "Something went wrong on the server."}, err)
		return
	}

	a.render(w, http.StatusOK, view{User: user, Token: token}, nil)
}

// start sends the browser to GitHub, remembering in a short cookie what must come back.
func (a *Accounts) start(w http.ResponseWriter, r *http.Request) {
	if a.github == nil {
		a.render(w, http.StatusServiceUnavailable, view{Problem: "Sign-in is not set up on this server yet."}, nil)
		return
	}

	state, err := secret("")
	if err != nil {
		a.render(w, http.StatusInternalServerError, view{Problem: "Something went wrong on the server."}, err)
		return
	}

	verifier, err := pkceVerifier()
	if err != nil {
		a.render(w, http.StatusInternalServerError, view{Problem: "Something went wrong on the server."}, err)
		return
	}

	http.SetCookie(w, a.cookie(signInCookie, state+"."+verifier, "/auth/github", 10*time.Minute))
	http.Redirect(w, r, a.github.AuthorizeURL(state, verifier), http.StatusFound)
}

// finish is where GitHub sends the browser back: it checks the state, learns the account and starts a session.
func (a *Accounts) finish(w http.ResponseWriter, r *http.Request) {
	if a.github == nil {
		a.render(w, http.StatusServiceUnavailable, view{Problem: "Sign-in is not set up on this server yet."}, nil)
		return
	}

	remembered, err := r.Cookie(signInCookie)
	if err != nil {
		a.render(w, http.StatusBadRequest, view{Problem: "The sign-in took too long or came from " +
			"elsewhere; try again."}, nil)
		return
	}

	state, verifier, ok := strings.Cut(remembered.Value, ".")
	if !ok {
		a.render(w, http.StatusBadRequest, view{Problem: "The sign-in came from elsewhere; try again."}, nil)
		return
	}

	if r.URL.Query().Get("state") != state {
		a.render(w, http.StatusBadRequest, view{Problem: "The sign-in came from elsewhere; try again."}, nil)
		return
	}

	http.SetCookie(w, a.cookie(signInCookie, "", "/auth/github", -1))
	account, err := a.github.Exchange(r.Context(), r.URL.Query().Get("code"), verifier)
	if err != nil {
		a.render(w, http.StatusBadGateway, view{Problem: "GitHub did not confirm the sign-in; try " +
			"again."}, err)
		return
	}

	user, err := a.store.SignIn(account.ID, account.Login)
	if err != nil {
		a.render(w, http.StatusInternalServerError, view{Problem: "Something went wrong on the server."}, err)
		return
	}

	token, err := a.store.NewSession(user.ID, sessionLength)
	if err != nil {
		a.render(w, http.StatusInternalServerError, view{Problem: "Something went wrong on the server."}, err)
		return
	}

	http.SetCookie(w, a.cookie(sessionCookie, token, "/", sessionLength))
	http.Redirect(w, r, "/account", http.StatusFound)
}

func (a *Accounts) signOut(w http.ResponseWriter, r *http.Request) {
	if r.Header.Get("Origin") != a.origin {
		a.render(w, http.StatusForbidden, view{Problem: "This form only works from the account page."}, nil)
		return
	}

	if session, err := r.Cookie(sessionCookie); err == nil {
		if err := a.store.EndSession(session.Value); err != nil {
			a.render(w, http.StatusInternalServerError, view{Problem: "Something went wrong on the server."}, err)
			return
		}
	}

	http.SetCookie(w, a.cookie(sessionCookie, "", "/", -1))
	http.Redirect(w, r, "/account", http.StatusSeeOther)
}

// user is who r's session cookie names, or nil when nobody is signed in.
func (a *Accounts) user(r *http.Request) (*User, error) {
	session, err := r.Cookie(sessionCookie)
	if err != nil {
		return nil, nil
	}

	return a.store.SessionUser(session.Value)
}

// cookie is one of the account page's cookies: never readable by scripts, sent only to this site, and only over
// HTTPS when the site is on HTTPS. A negative length removes it.
func (a *Accounts) cookie(name, value, path string, length time.Duration) *http.Cookie {
	return &http.Cookie{
		Name:     name,
		Value:    value,
		Path:     path,
		MaxAge:   int(length.Seconds()),
		HttpOnly: true,
		Secure:   strings.HasPrefix(a.origin, "https://"),
		SameSite: http.SameSiteLaxMode,
	}
}

// render shows the page with status; err, when given, is logged, never shown.
func (a *Accounts) render(w http.ResponseWriter, status int, v view, err error) {
	if err != nil {
		log.Printf("account: %v", err)
	}

	v.SignIn = a.github != nil
	v.Limit = limit
	if v.User != nil {
		key, err := a.store.UserKey(v.User.ID)
		if err != nil {
			log.Printf("account: %v", err)
		}

		v.Key = key
	}

	if v.Key != nil {
		calls, err := a.store.Calls(v.Key.ID)
		if err != nil {
			log.Printf("account: %v", err)
		}

		v.Calls = calls
	}

	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	if err := page.Execute(w, v); err != nil {
		log.Printf("account page: %v", err)
	}
}
