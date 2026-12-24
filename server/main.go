// Command ent-server is Ent Engine's backend: the MCP server that answers AI assistants from Ent's docs, only to
// callers with a personal key, and the commands that manage the keys.
//
//	ent-server serve --line 0.1=<checkout> [--line 0.2=<checkout> ...] [--allow <host name> ...]
//	    [--host 127.0.0.1] [--port 8090] [--database <dsn>]
//	ent-server keys [--database <dsn>] add <name> [<calls a day>] | list | limit <id> <calls> | block <id> | unblock <id>
//
// Sign-in with GitHub needs the OAuth app's client in ENT_GITHUB_ID and ENT_GITHUB_SECRET; without them the account
// page says sign-in is not set up, and the MCP server works as before.
//
// The database is MariaDB, reached through its local socket as the system user the command runs as, so no password
// is stored anywhere; --database or ENT_DATABASE names another, in the driver's form
// (user:password@tcp(host:3306)/ent).
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"os/user"
	"strconv"
	"strings"
	"syscall"
	"text/tabwriter"
	"time"
)

// limit is the tool calls a day a new key may make, unless `keys add` names another number.
const limit = 1000

// list collects a flag given more than once.
type list []string

func (l *list) String() string {
	return strings.Join(*l, ",")
}

func (l *list) Set(value string) error {
	*l = append(*l, value)
	return nil
}

func main() {
	if len(os.Args) < 2 {
		usage()
	}

	var err error
	switch os.Args[1] {
	case "serve":
		err = serve(os.Args[2:])
	case "keys":
		err = keys(os.Args[2:])
	default:
		usage()
	}

	if err != nil {
		log.Fatal(err)
	}
}

func usage() {
	log.Print("usage: ent-server serve --line 0.1=<checkout> ... | ent-server keys <command>")
	os.Exit(64)
}

func serve(args []string) error {
	flags := flag.NewFlagSet("serve", flag.ExitOnError)
	var lines, allow list
	flags.Var(&lines, "line", "a version line and its checkout of the repository, such as 0.1=/home/www/ent")
	flags.Var(&allow, "allow", "a host name the server answers to (localhost and 127.0.0.1 when none is given)")
	host := flags.String("host", "127.0.0.1", "the address to listen on")
	port := flags.Int("port", 8090, "the port to listen on")
	database := flags.String("database", os.Getenv("ENT_DATABASE"), "the database, in the driver's form")
	public := flags.String("origin", "", "the site's public address (https:// and the first --allow name by default)")
	if err := flags.Parse(args); err != nil {
		return err
	}

	checkouts := map[string]string{}
	for _, line := range lines {
		name, root, ok := strings.Cut(line, "=")
		if !ok {
			return fmt.Errorf("--line %s: give a version line and a checkout, such as 0.1=/home/www/ent", line)
		}

		checkouts[name] = root
	}

	if len(checkouts) == 0 {
		return errors.New("give at least one version line: --line 0.1=<checkout of the repository>")
	}

	if len(allow) == 0 {
		allow = list{"localhost", "127.0.0.1"}
	}

	docs, err := LoadDocs(checkouts)
	if err != nil {
		return err
	}

	store, err := open(*database)
	if err != nil {
		return err
	}

	defer func() {
		if err := store.Close(); err != nil {
			log.Printf("closing the database: %v", err)
		}
	}()
	origin := *public
	if origin == "" {
		origin = "https://" + allow[0]
	}

	var github *GitHub
	if id, secret := os.Getenv("ENT_GITHUB_ID"), os.Getenv("ENT_GITHUB_SECRET"); id != "" && secret != "" {
		github = NewGitHub(id, secret, origin+"/auth/github/callback")
	}

	web := &http.Server{
		Addr:              net.JoinHostPort(*host, strconv.Itoa(*port)),
		Handler:           NewSite(store, docs, allow, github, origin),
		ReadHeaderTimeout: 10 * time.Second,
	}

	// Ctrl-C, or systemd stopping the service.
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	go func() {
		<-ctx.Done()
		shutdown, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		if err := web.Shutdown(shutdown); err != nil {
			log.Printf("stopping: %v", err)
		}
	}()
	log.Printf("Ent MCP for %s at http://%s/mcp", strings.Join(docs.Versions(), ", "), web.Addr)
	if err := web.ListenAndServe(); !errors.Is(err, http.ErrServerClosed) {
		return err
	}

	return nil
}

func keys(args []string) error {
	flags := flag.NewFlagSet("keys", flag.ExitOnError)
	database := flags.String("database", os.Getenv("ENT_DATABASE"), "the database, in the driver's form")
	if err := flags.Parse(args); err != nil {
		return err
	}

	store, err := open(*database)
	if err != nil {
		return err
	}

	defer func() {
		if err := store.Close(); err != nil {
			log.Printf("closing the database: %v", err)
		}
	}()
	words := flags.Args()
	switch {
	case len(words) == 2 && words[0] == "add":
		return add(store, words[1], strconv.Itoa(limit))
	case len(words) == 3 && words[0] == "add":
		return add(store, words[1], words[2])
	case len(words) == 1 && words[0] == "list":
		return show(store)
	case len(words) == 3 && words[0] == "limit":
		calls, err := strconv.Atoi(words[2])
		if err != nil {
			return fmt.Errorf("limit: %s is not a number of calls", words[2])
		}

		return change(words[1], func(id int64) (bool, error) {
			return store.SetLimit(id, calls)
		})
	case len(words) == 2 && words[0] == "block":
		return change(words[1], func(id int64) (bool, error) {
			return store.SetBlocked(id, true)
		})
	case len(words) == 2 && words[0] == "unblock":
		return change(words[1], func(id int64) (bool, error) {
			return store.SetBlocked(id, false)
		})
	}

	return errors.New("commands: add <name> [<calls a day>], list, limit <id> <calls>, block <id>, unblock <id>")
}

func add(store *Store, name, calls string) error {
	n, err := strconv.Atoi(calls)
	if err != nil {
		return fmt.Errorf("add: %s is not a number of calls", calls)
	}

	token, err := store.Add(name, n)
	if err != nil {
		return err
	}

	_, err = fmt.Println(token)
	return err
}

func show(store *Store) error {
	all, err := store.List()
	if err != nil {
		return err
	}

	table := tabwriter.NewWriter(os.Stdout, 0, 0, 2, ' ', 0)
	if _, err := fmt.Fprintln(table, "id\tname\tcreated\tcalls today\tlimit\tblocked"); err != nil {
		return err
	}

	for _, key := range all {
		calls, err := store.Calls(key.ID)
		if err != nil {
			return err
		}

		line := fmt.Sprintf("%d\t%s\t%s\t%d\t%d\t%t", key.ID, key.Name, key.Created.Format(time.DateOnly), calls,
			key.Limit, key.Blocked)
		if _, err := fmt.Fprintln(table, line); err != nil {
			return err
		}
	}

	return table.Flush()
}

func change(text string, apply func(id int64) (bool, error)) error {
	id, err := strconv.ParseInt(text, 10, 64)
	if err != nil {
		return fmt.Errorf("%s is not a key's id", text)
	}

	found, err := apply(id)
	if err != nil {
		return err
	}

	if !found {
		return fmt.Errorf("there is no key %d", id)
	}

	return nil
}

// open connects to the database named by dsn, or by default to the local MariaDB's socket as the system user, to
// the database ent.
func open(dsn string) (*Store, error) {
	if dsn != "" {
		return OpenStore(dsn)
	}

	account, err := user.Current()
	if err != nil {
		return nil, err
	}

	for _, socket := range []string{"/run/mysqld/mysqld.sock", "/var/lib/mysql/mysql.sock", "/tmp/mysql.sock"} {
		if _, err := os.Stat(socket); err == nil {
			return OpenStore(fmt.Sprintf("%s@unix(%s)/ent", account.Username, socket))
		}
	}

	return nil, errors.New("no MariaDB socket found; name the database with --database or ENT_DATABASE")
}
