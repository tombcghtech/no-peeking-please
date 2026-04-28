---
title: setup-spec
type: note
permalink: no-peeking-please/docs/setup-spec
---

Set up a private AI coding stack on a Mac (Apple Silicon, macOS) with the following components.
Check what's already installed before installing anything.

## Goal
OpenCode terminal coding agent → Tinfoil CLI proxy (local, handles attestation) → Tinfoil secure enclave inference
With Basic Memory MCP wired in for persistent local memory, scoped to this workspace.

## Workspace layout

This repo (`no-peeking-please/`) owns:
- `run.sh` — one-command launcher (loads `.env`, starts proxy if needed, execs OpenCode)
- `opencode.json` — project-local OpenCode config (merges with `~/.config/opencode/opencode.json`, project wins on conflicts)
- `.env.example` — template for secrets; copy to `.env` (gitignored) and fill in
- `scripts/tinfoil-proxy.sh` — idempotent proxy launcher; also auto-loads `.env`
- `scripts/convert-pdfs.sh` — batch-converts PDFs in `documents-from-user/pdfs/` via Tinfoil docling
- `documents-from-user/pdfs/` and `documents-from-user/pdfs-converted/` — input/output for PDF conversion
- The whole repo is registered as a basic-memory project named `no-peeking-please` pointing at the repo root

## Single coherent setup

A novice should be able to follow these steps top-to-bottom and end up with a working stack. Do not introduce alternative paths (no `~/.zshrc` exports, no `direnv`, no manual `source`). The launcher is the single source of truth.

### 1. Install dependencies

- OpenCode: `brew install anomalyco/tap/opencode`
- Tinfoil CLI: `curl -fsSL https://github.com/tinfoilsh/tinfoil-cli/raw/main/install.sh | sh`
- uv (provides `uvx` and `uv tool`): `brew install uv`
- jq (for `scripts/convert-pdfs.sh`): `brew install jq`
- Basic Memory CLI: `uv tool install basic-memory` — installs once into an isolated venv and puts `basic-memory` on PATH. Confirm with `basic-memory --version`.

The OpenCode MCP entry in `opencode.json` invokes `uvx basic-memory mcp`, which uses uv's transient runner. That works regardless of whether you've run `uv tool install` — but the project-management commands below (`basic-memory project add`, `reindex`, `project list`) need the persistent CLI on PATH, so the `uv tool install` step is required.

### 2. Configure secrets via `.env`

```bash
cp .env.example .env
$EDITOR .env       # set TINFOIL_API_KEY=<real-key>
```

`.env` is gitignored. Both `run.sh` and `scripts/tinfoil-proxy.sh` auto-source it. Do not export `TINFOIL_API_KEY` in your shell profile — keep it in one place.

To add another secret later: add a placeholder line in `.env.example`, add the real value in `.env`, and reference it in code or config as needed.

### 3. Register the basic-memory project

```bash
basic-memory project add no-peeking-please "$(pwd)"
basic-memory project default no-peeking-please   # optional
```

After significant file moves or content changes, reindex:
```bash
basic-memory reindex -p no-peeking-please
```

### 4. Run

```bash
./run.sh
```

That command:
- sources `.env` into the process environment
- checks port 9099; starts `scripts/tinfoil-proxy.sh` in the background (logs to `$TMPDIR/tinfoil-proxy.log`) if nothing is listening
- waits up to ~5s for the proxy to bind, then `exec`s `opencode`

OpenCode auto-discovers `opencode.json` at the repo root. The config declares:
- A custom OpenAI-compatible provider `tinfoil` pointing at `http://localhost:9099/v1`
- The current Tinfoil chat models (`deepseek-v4-pro`, `glm-5-1`, `kimi-k2-6`, `gemma4-31b`, `gpt-oss-120b`, `llama3-3-70b`) with `gemma4-31b` as the default
- A local MCP server `basic-memory` invoked as `["uvx", "basic-memory", "mcp"]` with `BASIC_MEMORY_MCP_PROJECT=no-peeking-please`

### 5. Verify

- `opencode --version`
- `lsof -i :9099` — should show the Tinfoil proxy
- Smoke test the proxy directly:
  ```bash
  curl http://localhost:9099/v1/chat/completions \
    -H "Authorization: Bearer $TINFOIL_API_KEY" \
    -H "Content-Type: application/json" \
    -d '{"model":"gemma4-31b","messages":[{"role":"user","content":"ping"}]}'
  ```
  (The Tinfoil proxy does not expose `/v1/models`; only `/v1/chat/completions` is documented.)
- Inside OpenCode: `/mcp` (or `opencode mcp list` from the shell) — should show `basic-memory`
- `basic-memory project list` — should show `no-peeking-please` → this repo's root path

Do not hardcode the API key anywhere outside `.env`.
