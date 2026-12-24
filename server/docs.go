package main

import (
	"cmp"
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// Page is one page of Ent's documentation: a file of docs/ or a package's README.
type Page struct {
	// Path is where it lives in the repository, such as docs/quickstart.md or packages/ent_flutter/README.md.
	Path  string
	Title string

	// Text is the Markdown as the file holds it.
	Text string
}

// Docs holds Ent's documentation for each version line it answers for, such as 0.1, one checkout of the repository
// each. A version line is a major and minor version: within it the API only grows, so its docs keep improving while
// it is current, and an app on 0.1.0 reads the same pages as one on 0.1.3.
type Docs struct {
	// Lines holds the pages of each version line, by path.
	Lines map[string]map[string]Page
}

var (
	frontTitle = regexp.MustCompile(`(?m)^---\n[\s\S]*?^title: (.+)$`)
	heading    = regexp.MustCompile(`(?m)^# (.+)$`)
	version    = regexp.MustCompile(`(\d+)\.(\d+)`)
	lineName   = regexp.MustCompile(`^\d+\.\d+$`)
	nonWord    = regexp.MustCompile(`\W+`)
)

// LoadDocs reads each version line's pages from its checkout of the repository: docs/*.md and packages/*/README.md.
func LoadDocs(checkouts map[string]string) (*Docs, error) {
	lines := map[string]map[string]Page{}
	for line, root := range checkouts {
		if !lineName.MatchString(line) {
			return nil, fmt.Errorf("version line %q is not a major and minor version such as 0.1", line)
		}

		pages, err := readPages(root)
		if err != nil {
			return nil, fmt.Errorf("version line %s: %w", line, err)
		}

		lines[line] = pages
	}

	return &Docs{Lines: lines}, nil
}

func readPages(root string) (map[string]Page, error) {
	guides, err := filepath.Glob(filepath.Join(root, "docs", "*.md"))
	if err != nil {
		return nil, err
	}

	readmes, err := filepath.Glob(filepath.Join(root, "packages", "*", "README.md"))
	if err != nil {
		return nil, err
	}

	pages := map[string]Page{}
	for _, file := range append(guides, readmes...) {
		data, err := os.ReadFile(file)
		if err != nil {
			return nil, err
		}

		relative, err := filepath.Rel(root, file)
		if err != nil {
			return nil, err
		}

		path := filepath.ToSlash(relative)
		pages[path] = Page{Path: path, Title: title(string(data), file), Text: string(data)}
	}

	return pages, nil
}

// title is the title in text's front matter, else its first heading, else the file's name.
func title(text, file string) string {
	if match := frontTitle.FindStringSubmatch(text); match != nil {
		return strings.TrimSpace(match[1])
	}

	if match := heading.FindStringSubmatch(text); match != nil {
		return strings.TrimSpace(match[1])
	}

	return strings.TrimSuffix(filepath.Base(file), filepath.Ext(file))
}

// Latest is the newest version line.
func (d *Docs) Latest() string {
	return slices.MaxFunc(slices.Collect(maps.Keys(d.Lines)), compareLines)
}

// Versions lists the version lines, oldest first.
func (d *Docs) Versions() []string {
	return slices.SortedFunc(maps.Keys(d.Lines), compareLines)
}

// Line is the version line of v, which may be a version (0.1.0, 0.1.0-dev.3), a constraint (^0.1.0) or a line (0.1);
// the newest line when v is empty. False when Ent has no such line.
func (d *Docs) Line(v string) (string, bool) {
	if v == "" {
		return d.Latest(), true
	}

	match := version.FindStringSubmatch(v)
	if match == nil {
		return "", false
	}

	line := match[1] + "." + match[2]
	if _, ok := d.Lines[line]; !ok {
		return "", false
	}

	return line, true
}

// Search finds the pages of line that hold the most of query's words, best first, at most limit; pages that score
// the same keep the order of their paths. A word counts up to three times in a page, so a long page does not win by
// its length, and ten times more in its title.
func (d *Docs) Search(line, query string, limit int) []Page {
	words := slices.DeleteFunc(nonWord.Split(strings.ToLower(query), -1), func(word string) bool {
		return len(word) < 2
	})
	type scored struct {
		page  Page
		score int
	}

	var found []scored
	for _, page := range d.Lines[line] {
		text := strings.ToLower(page.Text)
		name := strings.ToLower(page.Title)
		score := 0
		for _, word := range words {
			score += min(strings.Count(text, word), 3)
			if strings.Contains(name, word) {
				score += 10
			}
		}

		if score > 0 {
			found = append(found, scored{page, score})
		}
	}

	slices.SortFunc(found, func(a, b scored) int {
		return cmp.Or(cmp.Compare(b.score, a.score), cmp.Compare(a.page.Path, b.page.Path))
	})
	var pages []Page
	for _, entry := range found[:min(limit, len(found))] {
		pages = append(pages, entry.page)
	}

	return pages
}

// compareLines orders version lines such as 0.9 and 0.10 by their numbers.
func compareLines(a, b string) int {
	x := strings.SplitN(a, ".", 2)
	y := strings.SplitN(b, ".", 2)
	return cmp.Or(cmp.Compare(number(x[0]), number(y[0])), cmp.Compare(number(x[1]), number(y[1])))
}

func number(text string) int {
	n, err := strconv.Atoi(text)
	if err != nil {
		return 0
	}

	return n
}
