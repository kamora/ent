package main

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

// GitHub signs people in with GitHub's OAuth web flow, with PKCE. It asks for no scope, so it sees only a user's
// public profile, and keeps only their id and login.
type GitHub struct {
	ID       string
	Secret   string
	Callback string

	// Where GitHub's pages and API are; tests point them at a stand-in.
	Site string
	API  string

	client *http.Client
}

// NewGitHub is sign-in with the OAuth app whose client is id and secret, returning to callback.
func NewGitHub(id, secret, callback string) *GitHub {
	return &GitHub{
		ID:       id,
		Secret:   secret,
		Callback: callback,
		Site:     "https://github.com",
		API:      "https://api.github.com",
		client:   &http.Client{Timeout: 10 * time.Second},
	}
}

// AuthorizeURL is where to send someone to sign in, with state against forgery and verifier for PKCE.
func (g *GitHub) AuthorizeURL(state, verifier string) string {
	challenge := sha256.Sum256([]byte(verifier))
	return g.Site + "/login/oauth/authorize?" + url.Values{
		"client_id":             {g.ID},
		"redirect_uri":          {g.Callback},
		"state":                 {state},
		"code_challenge":        {base64.RawURLEncoding.EncodeToString(challenge[:])},
		"code_challenge_method": {"S256"},
		"allow_signup":          {"true"},
	}.Encode()
}

// pkceVerifier is a new PKCE code verifier: RFC 7636 asks for 43 to 128 characters of [A-Za-z0-9-._~]; 48 random
// bytes in URL-safe base64 give 64.
func pkceVerifier() (string, error) {
	random := make([]byte, 48)
	if _, err := rand.Read(random); err != nil {
		return "", err
	}

	return base64.RawURLEncoding.EncodeToString(random), nil
}

// Account is a GitHub account, as its public profile names it.
type Account struct {
	ID    int64  `json:"id"`
	Login string `json:"login"`
}

// Exchange turns the code GitHub sent back into the account that signed in.
func (g *GitHub) Exchange(ctx context.Context, code, verifier string) (*Account, error) {
	form := url.Values{
		"client_id":     {g.ID},
		"client_secret": {g.Secret},
		"code":          {code},
		"redirect_uri":  {g.Callback},
		"code_verifier": {verifier},
	}
	request, err := http.NewRequestWithContext(ctx, http.MethodPost, g.Site+"/login/oauth/access_token",
		strings.NewReader(form.Encode()))
	if err != nil {
		return nil, err
	}

	request.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	request.Header.Set("Accept", "application/json")
	var token struct {
		Token       string `json:"access_token"`
		Error       string `json:"error"`
		Description string `json:"error_description"`
	}

	if err := g.fetch(request, &token); err != nil {
		return nil, err
	}

	if token.Error != "" {
		return nil, fmt.Errorf("github: %s: %s", token.Error, token.Description)
	}

	if token.Token == "" {
		return nil, errors.New("github gave no access token")
	}

	request, err = http.NewRequestWithContext(ctx, http.MethodGet, g.API+"/user", nil)
	if err != nil {
		return nil, err
	}

	request.Header.Set("Accept", "application/vnd.github+json")
	request.Header.Set("Authorization", "Bearer "+token.Token)
	var account Account
	if err := g.fetch(request, &account); err != nil {
		return nil, err
	}

	if account.ID == 0 {
		return nil, errors.New("github gave no account")
	}

	return &account, nil
}

func (g *GitHub) fetch(request *http.Request, into any) (err error) {
	response, err := g.client.Do(request)
	if err != nil {
		return err
	}

	defer func() {
		if closing := response.Body.Close(); closing != nil {
			err = errors.Join(err, closing)
		}
	}()
	body, err := io.ReadAll(io.LimitReader(response.Body, 1<<20))
	if err != nil {
		return err
	}

	// GitHub says why in the body; the log keeps it, as GitHub never repeats the secret there.
	if response.StatusCode != http.StatusOK {
		return fmt.Errorf("github %s: %s: %s", request.URL.Path, response.Status, strings.TrimSpace(string(body[:min(len(body), 500)])))
	}

	return json.Unmarshal(body, into)
}
