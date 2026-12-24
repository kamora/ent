# server

Ent Engine's backend, in Go: the MCP server that answers AI assistants from Ent's docs (`docs/` and every package's
README), for the version of Ent the app uses, only to callers with a personal key. It only reads the docs, and nothing
of the caller's code reaches it.

Tools:

- `search_docs(query, version?)`: the pages that best match, with their paths.
- `read_doc(path, version?)`: one page, as the repository holds it.

`version` is the app's Ent version (`0.1.0`), a constraint (`^0.1.0`) or a line (`0.1`). The docs are kept per
version line, one checkout of the repository each. Without a version the answer is for the newest line and says so; a
version Ent has no docs for is an error, never another version's answer.

## Keys

Every request carries a personal key, free of charge:

```sh
claude mcp add --transport http ent https://ent-engine.org/mcp --header "Authorization: Bearer <key>"
```

A refusal is an HTTP error with its reason in plain text: 401 without a key or with one the server does not have,
403 for a blocked key, another key's session or a host name the server does not answer to, 429 past the key's daily
tool calls, with `Retry-After` saying when the count starts again (midnight UTC). Only tool calls count.

The keys and their calls per day are in MariaDB, in the tables `api_keys` and `api_usage`, which the server creates
when they are missing. It keeps each key's hash, never the key, and never the queries.

## Running it

```sh
go build -o ent-server .

./ent-server keys add <name> [<calls a day, 1000 by default>]   # prints the key once
./ent-server keys list
./ent-server keys limit <id> <calls>
./ent-server keys block <id>                                     # and unblock <id>

./ent-server serve --line 0.1=.. --allow ent-engine.org          # http://127.0.0.1:8090/mcp
```

By default both reach MariaDB through its local socket (`/run/mysqld/mysqld.sock`, `/var/lib/mysql/mysql.sock` or
`/tmp/mysql.sock`), as the system user they run as, to the database `ent`: with MariaDB's socket login no password is
needed or stored. `--database` or `ENT_DATABASE` names another database, in the driver's form
(`user:password@tcp(host:3306)/ent`). Once, as MariaDB's administrator, for the user `www`:

```sql
CREATE DATABASE ent;
CREATE USER www@localhost IDENTIFIED VIA unix_socket;
GRANT ALL ON ent.* TO www@localhost;
```

Behind nginx, `--allow` names the public host name; the server answers to no other.

## Tests

```sh
go vet ./...
ENT_TEST_DATABASE='me@unix(/tmp/mysql.sock)/ent_test' go test ./...
```

The tests of the gate need a MariaDB database they may empty, named by `ENT_TEST_DATABASE`; without it they are
skipped and say so.
