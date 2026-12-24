package main

import (
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"time"

	"github.com/go-sql-driver/mysql"
)

// Key is a personal key: who it is for, how many tool calls a day it may make, and whether it is blocked. The
// database keeps only the key's hash, so it gives away no key.
type Key struct {
	ID      int64
	Name    string
	Limit   int
	Blocked bool
	Created time.Time

	// Hint is the key's last characters, so its owner can tell which key it is.
	Hint string
}

// Store keeps the keys and their daily calls in MariaDB.
type Store struct {
	db *sql.DB
}

// The tables are created when missing. A day is a UTC date.
var schema = []string{
	`CREATE TABLE IF NOT EXISTS api_keys (
		id BIGINT AUTO_INCREMENT PRIMARY KEY,
		name VARCHAR(200) NOT NULL,
		hash CHAR(64) NOT NULL UNIQUE,
		daily_limit INT NOT NULL,
		blocked BOOLEAN NOT NULL DEFAULT FALSE,
		created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
	)`,
	`CREATE TABLE IF NOT EXISTS users (
		id BIGINT AUTO_INCREMENT PRIMARY KEY,
		github_id BIGINT NOT NULL UNIQUE,
		login VARCHAR(100) NOT NULL,
		created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
	)`,
	`CREATE TABLE IF NOT EXISTS sessions (
		hash CHAR(64) PRIMARY KEY,
		user_id BIGINT NOT NULL,
		expires TIMESTAMP NOT NULL,
		FOREIGN KEY (user_id) REFERENCES users (id)
	)`,

	// A key made on the account page belongs to its user, one key each; hint is its last characters, to recognise it.
	`ALTER TABLE api_keys ADD COLUMN IF NOT EXISTS user_id BIGINT NULL UNIQUE`,
	`ALTER TABLE api_keys ADD FOREIGN KEY IF NOT EXISTS api_keys_user (user_id) REFERENCES users (id)`,
	`ALTER TABLE api_keys ADD COLUMN IF NOT EXISTS hint VARCHAR(8) NOT NULL DEFAULT ''`,
	`CREATE TABLE IF NOT EXISTS api_usage (
		key_id BIGINT NOT NULL,
		day DATE NOT NULL,
		calls INT NOT NULL,
		PRIMARY KEY (key_id, day),
		FOREIGN KEY (key_id) REFERENCES api_keys (id)
	)`,
}

// OpenStore connects to the database named by dsn, in the driver's form (user@unix(/run/mysqld/mysqld.sock)/ent),
// and creates the tables it lacks.
func OpenStore(dsn string) (*Store, error) {
	config, err := mysql.ParseDSN(dsn)
	if err != nil {
		return nil, err
	}

	config.ParseTime = true
	config.Loc = time.UTC

	// An update reports the rows it matched, not only those it changed: blocking a blocked key still finds it.
	config.ClientFoundRows = true
	connector, err := mysql.NewConnector(config)
	if err != nil {
		return nil, err
	}

	db := sql.OpenDB(connector)
	for _, statement := range schema {
		if _, err := db.Exec(statement); err != nil {
			return nil, errors.Join(fmt.Errorf("the database: %w", err), db.Close())
		}
	}

	return &Store{db: db}, nil
}

// Close closes the connection to the database.
func (s *Store) Close() error {
	return s.db.Close()
}

// Hash is what the database keeps of a key.
func Hash(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

// Add makes a key for name with limit calls a day and returns it as the caller must send it: it is shown this once
// and never stored.
func (s *Store) Add(name string, limit int) (string, error) {
	token, err := secret("ent_")
	if err != nil {
		return "", err
	}

	if _, err := s.db.Exec(`INSERT INTO api_keys (name, hash, hint, daily_limit) VALUES (?, ?, ?, ?)`, name, Hash(token),
		hint(token), limit); err != nil {
		return "", err
	}

	return token, nil
}

// Find is the key a caller sent, or nil when there is no such key.
func (s *Store) Find(token string) (*Key, error) {
	return s.key(`SELECT id, name, daily_limit, blocked, created, hint FROM api_keys WHERE hash = ?`, Hash(token))
}

// ByID is the key with id, or nil when there is none.
func (s *Store) ByID(id int64) (*Key, error) {
	return s.key(`SELECT id, name, daily_limit, blocked, created, hint FROM api_keys WHERE id = ?`, id)
}

func (s *Store) key(query string, arg any) (*Key, error) {
	var key Key
	err := s.db.QueryRow(query, arg).Scan(&key.ID, &key.Name, &key.Limit, &key.Blocked, &key.Created, &key.Hint)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}

	if err != nil {
		return nil, err
	}

	return &key, nil
}

// SetLimit gives the key with id a new daily limit; false when there is no such key.
func (s *Store) SetLimit(id int64, limit int) (bool, error) {
	return s.changed(s.db.Exec(`UPDATE api_keys SET daily_limit = ? WHERE id = ?`, limit, id))
}

// SetBlocked blocks or unblocks the key with id; false when there is no such key.
func (s *Store) SetBlocked(id int64, blocked bool) (bool, error) {
	return s.changed(s.db.Exec(`UPDATE api_keys SET blocked = ? WHERE id = ?`, blocked, id))
}

func (s *Store) changed(result sql.Result, err error) (bool, error) {
	if err != nil {
		return false, err
	}

	rows, err := result.RowsAffected()
	if err != nil {
		return false, err
	}

	return rows > 0, nil
}

// Spend counts a tool call of the key with id; false, and not counted, when the key has made limit calls today.
func (s *Store) Spend(id int64, limit int) (bool, error) {
	if _, err := s.db.Exec(`INSERT IGNORE INTO api_usage (key_id, day, calls) VALUES (?, UTC_DATE(), 0)`, id); err != nil {
		return false, err
	}

	return s.changed(s.db.Exec(
		`UPDATE api_usage SET calls = calls + 1 WHERE key_id = ? AND day = UTC_DATE() AND calls < ?`, id, limit,
	))
}

// Calls is how many tool calls the key with id made today.
func (s *Store) Calls(id int64) (int, error) {
	var calls int
	err := s.db.QueryRow(`SELECT calls FROM api_usage WHERE key_id = ? AND day = UTC_DATE()`, id).Scan(&calls)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}

	if err != nil {
		return 0, err
	}

	return calls, nil
}

// List is every key, oldest first.
func (s *Store) List() (keys []Key, err error) {
	rows, err := s.db.Query(`SELECT id, name, daily_limit, blocked, created, hint FROM api_keys ORDER BY id`)
	if err != nil {
		return nil, err
	}

	defer func() {
		if closing := rows.Close(); closing != nil {
			err = errors.Join(err, closing)
		}
	}()
	for rows.Next() {
		var key Key
		if err := rows.Scan(&key.ID, &key.Name, &key.Limit, &key.Blocked, &key.Created, &key.Hint); err != nil {
			return nil, err
		}

		keys = append(keys, key)
	}

	return keys, rows.Err()
}

// secret is a new random token with prefix, 24 random bytes in URL-safe base64.
func secret(prefix string) (string, error) {
	random := make([]byte, 24)
	if _, err := rand.Read(random); err != nil {
		return "", err
	}

	return prefix + base64.RawURLEncoding.EncodeToString(random), nil
}

func hint(token string) string {
	return token[len(token)-4:]
}

// User is someone who signed in with GitHub.
type User struct {
	ID     int64
	Login  string
	GitHub int64
}

// SignIn records the GitHub account with id and login, a new one or one seen before, and returns its user.
func (s *Store) SignIn(github int64, login string) (*User, error) {
	if _, err := s.db.Exec(`INSERT INTO users (github_id, login) VALUES (?, ?) ON DUPLICATE KEY UPDATE login = ?`,
		github, login, login); err != nil {
		return nil, err
	}

	var user User
	if err := s.db.QueryRow(`SELECT id, login, github_id FROM users WHERE github_id = ?`, github).Scan(&user.ID,
		&user.Login, &user.GitHub); err != nil {
		return nil, err
	}

	return &user, nil
}

// NewSession starts a session for the user with id, lasting length, and returns its token for the cookie; the
// database keeps only its hash.
func (s *Store) NewSession(id int64, length time.Duration) (string, error) {
	token, err := secret("")
	if err != nil {
		return "", err
	}

	if _, err := s.db.Exec(`INSERT INTO sessions (hash, user_id, expires) VALUES (?, ?, ?)`, Hash(token), id,
		time.Now().UTC().Add(length)); err != nil {
		return "", err
	}

	return token, nil
}

// SessionUser is the user of the session with token, or nil when there is no such session or it has expired.
func (s *Store) SessionUser(token string) (*User, error) {
	var user User
	err := s.db.QueryRow(`SELECT users.id, users.login, users.github_id FROM sessions JOIN users ON users.id = `+
		`sessions.user_id WHERE sessions.hash = ? AND sessions.expires > UTC_TIMESTAMP()`, Hash(token)).Scan(&user.ID,
		&user.Login, &user.GitHub)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}

	if err != nil {
		return nil, err
	}

	return &user, nil
}

// EndSession ends the session with token.
func (s *Store) EndSession(token string) error {
	_, err := s.db.Exec(`DELETE FROM sessions WHERE hash = ?`, Hash(token))
	return err
}

// UserKey is the key of the user with id, or nil when they have none yet.
func (s *Store) UserKey(id int64) (*Key, error) {
	return s.key(`SELECT id, name, daily_limit, blocked, created, hint FROM api_keys WHERE user_id = ?`, id)
}

// GiveKey makes a key for user, or replaces theirs, and returns it as they must send it: it is shown this once. A
// replaced key stops working at once; the new one keeps its record, so today's calls still count.
func (s *Store) GiveKey(user *User, limit int) (string, error) {
	token, err := secret("ent_")
	if err != nil {
		return "", err
	}

	if _, err := s.db.Exec(`INSERT INTO api_keys (name, hash, hint, daily_limit, user_id) VALUES (?, ?, ?, ?, ?) `+
		`ON DUPLICATE KEY UPDATE hash = VALUES(hash), hint = VALUES(hint)`, "github:"+user.Login, Hash(token),
		hint(token), limit, user.ID); err != nil {
		return "", err
	}

	return token, nil
}
