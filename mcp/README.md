# ent_mcp

The MCP server of Ent Engine: it answers an AI assistant from Ent's docs (`docs/` and every package's README), for the
version of Ent the app uses. It only reads them, and nothing of the caller's code reaches it.

Tools:

- `search_docs(query, version?)`: the pages that best match, with their paths.
- `read_doc(path, version?)`: one page, as the repository holds it.

`version` is the app's Ent version (`0.1.0`), a constraint (`^0.1.0`) or a line (`0.1`). The docs are kept per
version line, one checkout of the repository each: within a line the API only grows, so its docs keep improving while
it is current. Without a version the answer is for the newest line and says so; a version Ent has no docs for is an
error, never another version's answer.

The hosted server is free but needs a personal key, sent with every request as `Authorization: Bearer <key>`:

```sh
claude mcp add --transport http ent https://ent-engine.org/mcp --header "Authorization: Bearer <key>"
```

A refusal is an HTTP error with its reason in plain text: 401 without a key or with one the server does not have,
403 for a blocked key or another key's session, 429 past the key's daily tool calls, with `Retry-After` saying when
the count starts again (midnight UTC). The server keeps only what it needs to count: each key's hash, name and
limit, and its calls per day; never the queries.

```sh
dart pub get
dart test
dart compile exe bin/server.dart -o ent_mcp

# The keys and the daily counts live in two JSON files outside the repository.
./ent_mcp keys --keys keys.json --usage usage.json add <name> [<calls a day, 1000 by default>]   # prints the key once
./ent_mcp keys --keys keys.json --usage usage.json list
./ent_mcp keys --keys keys.json --usage usage.json limit <id> <calls>
./ent_mcp keys --keys keys.json --usage usage.json block <id>      # and unblock <id>

./ent_mcp --line 0.1=.. --keys keys.json --usage usage.json   # http://127.0.0.1:8090/mcp
./ent_mcp --line 0.1=.. --open                                # without keys, to work on the server locally
```

The server reads the key file again whenever it changes, so a new, blocked or re-limited key works at once. It
writes the counts every 30 seconds and when it stops (Ctrl-C or SIGTERM).

Behind a public address, name it with `--allow <host name>`; the server answers only to the names it allows.
