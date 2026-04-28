---
title: execution-plan
type: note
permalink: no-peeking-please/docs/execution-plan
---

# Execution plan: bootstrap the no-peeking-please stack

Phased plan to take `no-peeking-please/` from cloned-repo state → fully operational on a host. Designed so a relative novice can follow it top-to-bottom. Each phase has a checkpoint where the user should review before proceeding.

The whole flow is anchored on **`./run.sh`** (the launcher) and **`.env`** (the single secrets file). Do not introduce alternative paths.

## Phase 0 — Pre-flight (read-only, safe)

- `which opencode && opencode --version`
- `which tinfoil && tinfoil --version`
- `which uvx` — confirm uv is available
- `which basic-memory && basic-memory --version` — confirm the CLI is installed (`uv tool install basic-memory` if missing)
- `which jq` — needed by `scripts/convert-pdfs.sh`
- `lsof -i :9099` — check port 9099 is free
- `basic-memory project list` — see if a `no-peeking-please` project already exists

**Checkpoint 0**: report installed-vs-missing, confirm no port-9099 conflicts, confirm no name conflict with an existing basic-memory project called `no-peeking-please`.

## Phase 1 — Install missing dependencies

For each missing tool:
- **OpenCode**: `brew install anomalyco/tap/opencode`
- **Tinfoil**: `curl -fsSL https://github.com/tinfoilsh/tinfoil-cli/raw/main/install.sh | sh`
- **uv** (if `uvx`/`uv tool` missing): `brew install uv`
- **jq** (if missing): `brew install jq`
- **Basic Memory CLI**: `uv tool install basic-memory` — required so the `basic-memory project …` commands in Phase 3 work. The OpenCode MCP entry uses `uvx basic-memory mcp` separately and doesn't depend on this install.

**Checkpoint 1**: each tool now answers `--version` (`opencode --version`, `tinfoil --version`, `uv --version`, `jq --version`, `basic-memory --version`).

## Phase 2 — Configure secrets

```bash
cp .env.example .env
$EDITOR .env     # set TINFOIL_API_KEY=<real-key>
```

`.env` is gitignored. `run.sh` and `scripts/tinfoil-proxy.sh` both auto-source it; nothing needs to be exported in `~/.zshrc`.

**Checkpoint 2**: `grep TINFOIL_API_KEY .env` shows a non-empty value, and `.env` is listed in `.gitignore`.

## Phase 3 — Register the basic-memory project

```bash
basic-memory project add no-peeking-please "$(pwd)"
```

(Optional, only if no conflicting default exists:)
```bash
basic-memory project default no-peeking-please
```

**Checkpoint 3**: `basic-memory project list` shows `no-peeking-please` → this repo's root path.

## Phase 4 — Smoke-test the launcher

```bash
./run.sh
```

Expected behaviour:
- Loads `.env`
- Starts the Tinfoil proxy in the background (logs to `$TMPDIR/tinfoil-proxy.log`) if port 9099 is free
- Waits for the proxy to bind, then `exec`s `opencode`
- OpenCode opens with the project config; default model is `tinfoil/gemma4-31b`

If something fails:
- `cat $TMPDIR/tinfoil-proxy.log` — proxy startup errors
- `lsof -i :9099` — confirm a listener exists
- Inside OpenCode, `/mcp` — should show `basic-memory`

**Checkpoint 4**: OpenCode is open, the proxy is listening, and `basic-memory` is connected as an MCP server.

## Phase 5 — End-to-end test

Inside OpenCode, run a tiny task that exercises both the model and the MCP:
1. Send a short prompt — confirm a completion comes back from the Tinfoil model.
2. Ask the agent to write a test note via Basic Memory — confirm a markdown file appears somewhere inside the repo.

**Checkpoint 5**: completion received; a markdown file landed inside this repo and is picked up by `basic-memory`.

## Phase 6 — Commit

Commit the workspace state. `.env` and other gitignored files should be excluded automatically.

## Risk summary

| Phase | Reversibility | Needs confirmation |
|---|---|---|
| 0 | Read-only | No |
| 1 | System-wide installs | Yes |
| 2 | Writes a local `.env` | No (file is gitignored) |
| 3 | Modifies `~/.basic-memory/config.json` | Yes |
| 4 | Starts a local process; sends paid API traffic on first prompt | Low risk |
| 5 | Sends paid API traffic | Low risk |
| 6 | Git commit | User action |
