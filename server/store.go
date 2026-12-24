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
	random := make([]byte, 24)
	if _, err := rand.Read(random); err != nil {
		return "", err
	}

	token := "ent_" + base64.RawURLEncoding.EncodeToString(random)
	if _, err := s.db.Exec(`INSERT INTO api_keys (name, hash, daily_limit) VALUES (?, ?, ?)`, name, Hash(token), limit); err != nil {
		return "", err
	}

	return token, nil
}

// Find is the key a caller sent, or nil when there is no such key.
func (s *Store) Find(token string) (*Key, error) {
	return s.key(`SELECT id, name, daily_limit, blocked, created FROM api_keys WHERE hash = ?`, Hash(token))
}

// ByID is the key with id, or nil when there is none.
func (s *Store) ByID(id int64) (*Key, error) {
	return s.key(`SELECT id, name, daily_limit, blocked, created FROM api_keys WHERE id = ?`, id)
}

func (s *Store) key(query string, arg any) (*Key, error) {
	var key Key
	err := s.db.QueryRow(query, arg).Scan(&key.ID, &key.Name, &key.Limit, &key.Blocked, &key.Created)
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
	rows, err := s.db.Query(`SELECT id, name, daily_limit, blocked, created FROM api_keys ORDER BY id`)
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
		if err := rows.Scan(&key.ID, &key.Name, &key.Limit, &key.Blocked, &key.Created); err != nil {
			return nil, err
		}

		keys = append(keys, key)
	}

	return keys, rows.Err()
}
