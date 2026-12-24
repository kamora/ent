package main

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/modelcontextprotocol/go-sdk/mcp"
)

// connect gives a client of the MCP server over docs, and closes it when the test ends.
func connect(t *testing.T, docs *Docs) *mcp.ClientSession {
	t.Helper()
	ctx := context.Background()
	server, client := mcp.NewInMemoryTransports()
	if _, err := NewMCP(docs).Connect(ctx, server, nil); err != nil {
		t.Fatal(err)
	}

	session, err := mcp.NewClient(&mcp.Implementation{Name: "test", Version: "1"}, nil).Connect(ctx, client, nil)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		if err := session.Close(); err != nil {
			t.Error(err)
		}
	})
	return session
}

// twoLines is the repository as the version line 0.1, and a second line, 0.2, whose quickstart says something else,
// so a test sees which line answers.
func twoLines(t *testing.T) *Docs {
	t.Helper()
	later := t.TempDir()
	if err := os.MkdirAll(filepath.Join(later, "docs"), 0o755); err != nil {
		t.Fatal(err)
	}

	if err := os.WriteFile(filepath.Join(later, "docs", "quickstart.md"), []byte("# Quickstart\n\nThe 0.2 way.\n"), 0o644); err != nil {
		t.Fatal(err)
	}

	docs, err := LoadDocs(map[string]string{"0.1": "..", "0.2": later})
	if err != nil {
		t.Fatal(err)
	}

	return docs
}

func use(t *testing.T, session *mcp.ClientSession, tool string, arguments map[string]any) (string, bool) {
	t.Helper()
	result, err := session.CallTool(context.Background(), &mcp.CallToolParams{Name: tool, Arguments: arguments})
	if err != nil {
		t.Fatal(err)
	}

	return result.Content[0].(*mcp.TextContent).Text, result.IsError
}

func TestBothToolsAreReadOnly(t *testing.T) {
	session := connect(t, twoLines(t))
	found := map[string]bool{}
	for tool, err := range session.Tools(context.Background(), nil) {
		if err != nil {
			t.Fatal(err)
		}

		found[tool.Name] = tool.Annotations.ReadOnlyHint
	}

	if len(found) != 2 || !found["search_docs"] || !found["read_doc"] {
		t.Errorf("tools and their read-only hints: %v", found)
	}
}

func TestReadsTheQuickstartAsTheRepositoryHoldsIt(t *testing.T) {
	want, err := os.ReadFile(filepath.Join("..", "docs", "quickstart.md"))
	if err != nil {
		t.Fatal(err)
	}

	got, _ := use(t, connect(t, twoLines(t)), "read_doc", map[string]any{"path": "docs/quickstart.md", "version": "0.1.0"})
	if got != string(want) {
		t.Errorf("read_doc gave %d bytes, the file has %d", len(got), len(want))
	}
}

func TestASearchForTheQuickstartFindsItFirst(t *testing.T) {
	got, _ := use(t, connect(t, twoLines(t)), "search_docs", map[string]any{"query": "quickstart new app cube", "version": "^0.1.0"})
	if line := strings.Split(got, "\n")[1]; line != "- Quickstart: docs/quickstart.md" {
		t.Errorf("first match: %q", line)
	}
}

func TestAPackageReadmeIsAPageToo(t *testing.T) {
	got, _ := use(t, connect(t, twoLines(t)), "read_doc", map[string]any{"path": "packages/ent_flutter/README.md", "version": "0.1"})
	if !strings.HasPrefix(got, "# ent_flutter") {
		t.Errorf("README starts %q", got[:min(40, len(got))])
	}
}

func TestTheVersionPicksTheDocs(t *testing.T) {
	session := connect(t, twoLines(t))
	for _, version := range []string{"0.1.0", "0.1.0-dev.3", "0.1"} {
		if got, _ := use(t, session, "read_doc", map[string]any{"path": "docs/quickstart.md", "version": version}); !strings.Contains(got, "flutter create") {
			t.Errorf("%s did not read 0.1's quickstart", version)
		}
	}

	if got, _ := use(t, session, "read_doc", map[string]any{"path": "docs/quickstart.md", "version": "0.2.1"}); !strings.Contains(got, "The 0.2 way.") {
		t.Error("0.2.1 did not read 0.2's quickstart")
	}
}

func TestWithNoVersionItAnswersForTheNewestLineAndSaysSo(t *testing.T) {
	got, _ := use(t, connect(t, twoLines(t)), "search_docs", map[string]any{"query": "quickstart"})
	if !strings.HasPrefix(got, "Ent 0.2 (the newest version;") {
		t.Errorf("answer starts %q", got)
	}
}

func TestAVersionEntDoesNotHaveIsAnError(t *testing.T) {
	got, failed := use(t, connect(t, twoLines(t)), "read_doc", map[string]any{"path": "docs/quickstart.md", "version": "0.9.0"})
	if !failed {
		t.Error("not an error")
	}

	if got != "Ent has no version 0.9.0. Versions with docs: 0.1, 0.2." {
		t.Errorf("answer %q", got)
	}
}

func TestAPageTheVersionDoesNotHaveIsAnError(t *testing.T) {
	if _, failed := use(t, connect(t, twoLines(t)), "read_doc", map[string]any{"path": "docs/usage.md", "version": "0.2.0"}); !failed {
		t.Error("not an error")
	}
}

func TestVersionLinesSortByTheirNumbers(t *testing.T) {
	docs := &Docs{Lines: map[string]map[string]Page{"0.9": {}, "0.10": {}, "0.2": {}}}
	if got := strings.Join(docs.Versions(), " "); got != "0.2 0.9 0.10" {
		t.Errorf("versions %s", got)
	}

	if docs.Latest() != "0.10" {
		t.Errorf("latest %s", docs.Latest())
	}
}
