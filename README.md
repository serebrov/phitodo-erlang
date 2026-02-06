# Experiment

This is a part Claude Code experiment, proting the https://github.com/pichichi91/phitodo into different languages:
* https://github.com/serebrov/phitodo-rust - rust
* https://github.com/serebrov/phitodo-lisp - common lisp
* https://github.com/serebrov/phitodo-go - go
* https://github.com/serebrov/phitodo-python - python
* https://github.com/serebrov/phitodo-ocaml - ocaml
* https://github.com/serebrov/phitodo-zig - zig
* https://github.com/serebrov/phitodo-erlang - erlang

Overall, it worked the best for Rust, the app was built relatively quickly and without much of issues.
Go and python are fine (had some issues, but mostly worked).
Lisp had some problems, but fixed more or less easily.
Zig and Ocaml were the hardest (lots of issues, not working properly even after rounds of fixes).
Erlang was easy, but I asked for a simplified UI (no TUI, menu-driven interactive console app).

# Phitodo Erlang

A task management console application written in Erlang, providing a command-line REPL interface for managing tasks.

## Features

- Task management with multiple views (inbox, today, upcoming, anytime, done)
- GitHub integration for importing issues and PRs
- Toggl integration for time tracking
- Standup report generation
- Export/import data as JSON
- SQLite database for persistent storage

## Requirements

- Erlang/OTP 22+
- rebar3

## Building

```bash
# Compile the project
rebar3 compile

# Build the NIF for SQLite (may need manual intervention on first build)
# The esqlite library should compile automatically
```

## Running

```bash
# Run from the project directory
./phitodo

# Or using erl directly
erl -pa _build/default/lib/*/ebin -noshell -s phitodo_cli start
```

## Usage

```
phitodo> help
Commands:
  list [inbox|today|upcoming|anytime|done]  - List tasks
  add <title>                               - Add task to inbox
  done <id>                                 - Mark task complete
  undone <id>                               - Mark task incomplete
  delete <id>                               - Delete task
  edit <id> [field] [value]                 - Edit task
    title <text>                            - Set title
    due <date>                              - Set due date (today, tomorrow, YYYY-MM-DD)
    priority <p>                            - Set priority (none, low, medium, high)
    kind <k>                                - Set kind (task, bug, feature, chore)

  github                                    - Show GitHub items
  github import                             - Import all GitHub items as tasks
  github import <id>                        - Import specific GitHub item

  toggl [today|week|7days]                  - Show time entries

  standup                                   - Generate standup report

  config                                    - Show current configuration
  config github <token>                     - Set GitHub token
  config toggl <token>                      - Set Toggl token

  export <file>                             - Export data to JSON
  import <file>                             - Import data from JSON

  help                                      - Show this help
  quit                                      - Exit application
```

## Configuration

Configuration is stored in `~/.phitodo/config.toml`:

```toml
[github]
token = "your-github-token"
allowed_repos = ["owner/repo1", "owner/repo2"]

[toggl]
token = "your-toggl-api-token"
hidden_project_names = ["Personal", "Internal"]

[ui]
show_completed_count = 50
```

## Data Storage

Data is stored in SQLite at `~/.phitodo/data.db`.

## Project Structure

```
phitodo-erl/
├── rebar.config           # Build configuration
├── src/
│   ├── phitodo.app.src    # Application descriptor
│   ├── phitodo.erl        # Entry point
│   ├── phitodo_app.erl    # Application behaviour
│   ├── phitodo_cli.erl    # Command-line interface/REPL
│   ├── phitodo_config.erl # Configuration management
│   ├── phitodo_domain.erl # Domain helpers
│   ├── phitodo_export.erl # Import/export functionality
│   ├── phitodo_github.erl # GitHub API client
│   ├── phitodo_repo.erl   # SQLite repository
│   ├── phitodo_task.erl   # Task service
│   ├── phitodo_toggl.erl  # Toggl API client
│   └── phitodo_utils.erl  # Utility functions
├── include/
│   └── phitodo.hrl        # Record definitions
└── priv/                  # SQLite database location
```

## Dependencies

- esqlite - SQLite NIF bindings
- jsx - JSON encoding/decoding
- uuid - UUID generation
- tomerl - TOML parsing

## License

MIT
