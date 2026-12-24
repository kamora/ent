package main

import (
	"context"
	"fmt"
	"strings"

	"github.com/modelcontextprotocol/go-sdk/mcp"
)

type searchInput struct {
	Query   string `json:"query" jsonschema:"Words to look for, such as \"shader variants\"."`
	Version string `json:"version,omitempty" jsonschema:"The Ent version the app uses, as in its pubspec.lock (such as 0.1.0), or a constraint such as ^0.1.0. Leave it out for the newest version."`
}

type readInput struct {
	Path    string `json:"path" jsonschema:"The page, such as docs/quickstart.md or packages/ent_flutter/README.md."`
	Version string `json:"version,omitempty" jsonschema:"The Ent version the app uses, as in its pubspec.lock (such as 0.1.0), or a constraint such as ^0.1.0. Leave it out for the newest version."`
}

// NewMCP is an MCP server that answers from docs: it only reads them, and nothing of the caller's code reaches it.
func NewMCP(docs *Docs) *mcp.Server {
	server := mcp.NewServer(&mcp.Implementation{Name: "ent", Version: "0.1.0"}, nil)
	mcp.AddTool(server, &mcp.Tool{
		Name: "search_docs",
		Description: "Searches Ent Engine's documentation (guides and package READMEs) for the version the app " +
			"uses. Returns the best pages with their paths, to read with read_doc.",
		Annotations: &mcp.ToolAnnotations{ReadOnlyHint: true},
	}, func(_ context.Context, _ *mcp.CallToolRequest, in searchInput) (*mcp.CallToolResult, any, error) {
		line, ok := docs.Line(in.Version)
		if !ok {
			return unknown(docs, in.Version), nil, nil
		}

		pages := docs.Search(line, in.Query, 5)
		if len(pages) == 0 {
			return text(fmt.Sprintf("Nothing in the docs of Ent %s matches %q.", line, in.Query)), nil, nil
		}

		lines := []string{fmt.Sprintf("Ent %s%s, best matches first:", line, note(in.Version))}
		for _, page := range pages {
			lines = append(lines, fmt.Sprintf("- %s: %s", page.Title, page.Path))
		}

		return text(strings.Join(lines, "\n")), nil, nil
	})
	mcp.AddTool(server, &mcp.Tool{
		Name:        "read_doc",
		Description: "Reads one page of Ent Engine's documentation, by its path, for the version the app uses.",
		Annotations: &mcp.ToolAnnotations{ReadOnlyHint: true},
	}, func(_ context.Context, _ *mcp.CallToolRequest, in readInput) (*mcp.CallToolResult, any, error) {
		line, ok := docs.Line(in.Version)
		if !ok {
			return unknown(docs, in.Version), nil, nil
		}

		page, ok := docs.Lines[line][in.Path]
		if !ok {
			return failure(fmt.Sprintf("Ent %s has no page %s; search_docs lists the pages.", line, in.Path)), nil, nil
		}

		return text(page.Text), nil, nil
	})
	return server
}

func text(s string) *mcp.CallToolResult {
	return &mcp.CallToolResult{Content: []mcp.Content{&mcp.TextContent{Text: s}}}
}

func failure(s string) *mcp.CallToolResult {
	return &mcp.CallToolResult{IsError: true, Content: []mcp.Content{&mcp.TextContent{Text: s}}}
}

func unknown(docs *Docs, v string) *mcp.CallToolResult {
	return failure(fmt.Sprintf("Ent has no version %s. Versions with docs: %s.", v, strings.Join(docs.Versions(), ", ")))
}

// note says the answer is for the newest version when the caller named none.
func note(v string) string {
	if v == "" {
		return " (the newest version; pass the app's version for its own docs)"
	}

	return ""
}
