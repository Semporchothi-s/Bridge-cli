# bridge

A single-binary CLI that runs `claude` and `agy` headlessly behind one full-screen interface, with specialized agents, skills, project memory, and seamless in-session handover.

> **Auto-approve warning:** Headless mode runs with auto-approve (`bypassPermissions` / `--dangerously-skip-permissions`), allowing the AI to run commands and edit files without prompts. Use `/open` inside `bridge` for the tool's own interactive permission prompts.

## Install

### macOS & Linux

```sh
curl -fsSL https://raw.githubusercontent.com/Semporchothi-s/Bridge-cli/main/install.sh | bash
```

Pin a specific version with `BRIDGE_VERSION`:

```sh
BRIDGE_VERSION=v0.3.0 curl -fsSL https://raw.githubusercontent.com/Semporchothi-s/Bridge-cli/main/install.sh | bash
```

### Windows (PowerShell)

```powershell
irm https://raw.githubusercontent.com/Semporchothi-s/Bridge-cli/main/install.ps1 | iex
```

## Quick start

```sh
bridge
```

No git clone or token is needed. Built-in agents and skills unpack automatically on first run.

## Usage

| Command | What it does |
| :--- | :--- |
| `bridge` | Start the full-screen interface (`--plain` for the line REPL) |
| `bridge -c` / `bridge --continue` | Resume the most recent session in this project |
| `bridge -p "<prompt>"` | Run one headless turn, print the answer, and exit |
| `bridge init` | Optional setup: config, tool checks, agy MCP registration, completions (`--non-interactive`) |
| `bridge route <text>` | Dry-run routing for a prompt without launching a tool |
| `bridge reindex` | Build or update this project's code index now (`--project <dir>`) |
| `bridge stats` | Token usage per session: context, output, read-side tokens, bridge vs raw reads |
| `bridge stats --transcript <file.jsonl>` | The same report for any plain `claude` session |
| `bridge stats --json` / `--compare <a> <b>` | Save reports and compare two sets of runs |
| `bridge config ui` | Open the local settings page |
| `bridge config list` / `get` / `set` / `unset` / `edit` / `path` | Inspect or change settings from the shell |
| `bridge doctor` | Verify tools, catalog, index and MCP health |
| `bridge update` | Update `bridge` and the built-in agents (`--check`, `--binary-only`, `--rollback`) |
| `bridge catalog info` / `path` / `reset` | Inspect or re-unpack the built-in agents and skills |
| `bridge phrases list` / `add` | Inspect or add limit/error phrases used for handover |

### Inside bridge

| Command | What it does |
| :--- | :--- |
| `/<agent> <prompt>` | Send the prompt to a specific agent (e.g. `/bug-analyst-fixer the login test fails`) |
| `/agents` | List agents |
| `/route <text>` | Show which agent and tool a prompt would use |
| `/tool [claude\|agy]` | Show or switch the tool |
| `/handover <agent> [prompt]` | Switch agent with a handover brief of the conversation so far |
| `/session` | List the agents/tools in this session |
| `/new` | Start a fresh session |
| `/resume [id]` | Resume the last (or given) session |
| `/info` | Session details, live token usage and MCP savings |
| `/open [prompt]` | Open the real `claude`/`agy` interface (its own permission prompts) |
| `/mode [default\|accept-edits\|auto\|plan\|dont-ask\|bypass]` | Permission mode for `/open` |
| `/remember <note>` | Save a project fact to `.bridge/facts.md` (committed, shared with the team) |
| `/memory` | Index, facts and session statistics |
| `/reindex` | Update the code index now |
| `/help`, `/quit` | Help; leave (also `Ctrl+D`) |

## Code index and memory

`bridge` indexes your project (Dart, TypeScript, JavaScript, Go and Rust) on start and after every turn; no setup is needed. Claude and agy get these MCP tools, loaded up front, and are told to use them before `grep`, `sed` or whole-file reads:

| Tool | Use |
| :--- | :--- |
| `outline` | Folder map (`detail=files`) or a file's signatures |
| `find_symbol` / `search_code` | Where something is defined, by name or by words |
| `find_refs` | Who calls or imports a symbol (`depth: 2` for callers of callers) |
| `read_symbol` | Just the lines of one function or class |
| `get_facts` / `remember` / `get_last_session` | Team facts and recent sessions |

`find_symbol` and `find_refs` accept `names: [...]` (up to 8) and `read_symbol` accepts `symbols: [...]` (up to 5), so one call replaces several greps. Every answer is capped at `memory.max_tokens` (default 1200).

To index other languages or turn the index off: `bridge config set memory.index_languages '["go","rust"]'`, `bridge config set memory.enabled false`.

### Measure the savings

Give the same read-only prompt to a fresh `bridge` and to a plain `claude --session-id <uuid>` session in the same repository, then compare:

```sh
bridge stats --last 1
bridge stats --transcript ~/.claude/projects/<project-folder>/<uuid>.jsonl
```

`read-side` is the tokens spent reading code; `context` is the total sent across requests. agy does not record per-session token usage.

## Uninstall

Remove the binary (`~/.local/bin/bridge` on macOS/Linux, `%LOCALAPPDATA%\bridge\bin\bridge.exe` on Windows) and optionally the data directory (`~/Library/Application Support/bridge` on macOS, `~/.local/share/bridge` on Linux, `%APPDATA%\bridge` on Windows).

---

*This repository hosts only the public installer scripts and release binaries (no source code here).*
