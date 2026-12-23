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

```sh
dart pub get
dart test
dart run bin/server.dart --line 0.1=..   # http://127.0.0.1:8090/mcp
```

Behind a public address, name it with `--allow <host name>`; the server answers only to the names it allows.
