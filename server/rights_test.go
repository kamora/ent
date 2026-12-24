package main

import (
	"fmt"
	"testing"

	"github.com/go-sql-driver/mysql"
)

// rights are what the README tells the administrator to grant; the server must start with no more, on an empty
// database and on one with the first version's tables.
const rights = "SELECT, INSERT, UPDATE, DELETE, CREATE, REFERENCES, ALTER, INDEX"

func TestTheServerStartsWithTheRightsTheReadmeGrants(t *testing.T) {
	admin := newFixture(t).store
	config, err := mysql.ParseDSN(dsnOf(t))
	if err != nil {
		t.Fatal(err)
	}

	for _, old := range []bool{false, true} {
		for _, statement := range []string{
			"DROP DATABASE IF EXISTS ent_rights",
			"CREATE DATABASE ent_rights",
			"DROP USER IF EXISTS ent_rights@localhost",
			"CREATE USER ent_rights@localhost IDENTIFIED BY 'rights'",
			fmt.Sprintf("GRANT %s ON ent_rights.* TO ent_rights@localhost", rights),
		} {
			if _, err := admin.db.Exec(statement); err != nil {
				t.Fatal(err)
			}
		}

		// The first version had only these two tables.
		if old {
			for _, statement := range []string{schema[0], schema[len(schema)-1]} {
				if _, err := admin.db.Exec("USE ent_rights"); err != nil {
					t.Fatal(err)
				}

				if _, err := admin.db.Exec(statement); err != nil {
					t.Fatal(err)
				}
			}
		}

		limited := mysql.NewConfig()
		limited.User = "ent_rights"
		limited.Passwd = "rights"
		limited.Net = config.Net
		limited.Addr = config.Addr
		limited.DBName = "ent_rights"
		store, err := OpenStore(limited.FormatDSN())
		if err != nil {
			t.Fatalf("old tables %t: %v", old, err)
		}

		if err := store.Close(); err != nil {
			t.Error(err)
		}
	}

	for _, statement := range []string{"DROP DATABASE ent_rights", "DROP USER ent_rights@localhost"} {
		if _, err := admin.db.Exec(statement); err != nil {
			t.Error(err)
		}
	}
}
