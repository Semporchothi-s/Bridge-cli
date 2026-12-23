# bridge

A single-binary CLI that routes your prompts to `claude` or `agy` with specialized agents, skills, project memory, and seamless tool handover.

## Install

### macOS & Linux

```sh
curl -fsSL https://raw.githubusercontent.com/Semporchothi-s/Bridge-cli/main/install.sh | bash
```

Pin a specific version with `BRIDGE_VERSION`:

```sh
BRIDGE_VERSION=v0.2.0 curl -fsSL https://raw.githubusercontent.com/Semporchothi-s/Bridge-cli/main/install.sh | bash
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
| `bridge` | Start the interactive prompt router |
| `bridge route <text>` | Dry-run routing for a prompt without launching a tool |
| `bridge config ui` | Open the local settings page |
| `bridge doctor` | Verify tools, catalog, and MCP health |
| `bridge update` | Update `bridge` (and built-in agents) to the latest release |
| `bridge update --rollback` | Roll back to the previous binary |
| `bridge catalog info` | Show catalog source, id, and agent/skill counts |

## Uninstall

Remove the binary (`~/.local/bin/bridge` on macOS/Linux, `%LOCALAPPDATA%\bridge\bin\bridge.exe` on Windows) and optionally the data directory (`~/Library/Application Support/bridge` on macOS, `~/.local/share/bridge` on Linux, `%APPDATA%\bridge` on Windows).

---

*This repository hosts only the public installer scripts and release binaries (no source code here).*
