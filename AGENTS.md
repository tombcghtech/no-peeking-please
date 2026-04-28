# AGENTS.md

Guidance for any coding agent (OpenCode, Claude Code, Cursor, etc.) working in this repository.

## What this repo is

A starter workspace for a private AI coding stack: OpenCode → Tinfoil proxy → Tinfoil enclave inference, with Basic Memory MCP as a persistent knowledge graph. The repo holds the specs, plans, project-scoped config, a launcher script, and the markdown files that form the knowledge graph.

`basic-memory` itself is intended to be installed globally. This repo is registered as a `basic-memory` project named `no-peeking-please` pointing at the **repo root** — so every markdown file in this workspace (AGENTS.md, docs/*.md, any notes you add) becomes part of the knowledge graph. Basic Memory auto-adds YAML frontmatter (`title`, `type`, `permalink`) to tracked markdown files on sync.

## Layout

```
no-peeking-please/
├── run.sh                      # single-command launcher (loads .env, starts proxy, runs opencode TUI)
├── run-web.sh                  # like run.sh but launches `opencode web` bound to the Tailscale IPv4
├── opencode.json               # project-local OpenCode config (required at repo root)
├── .env / .env.example         # secrets; .env is gitignored, both run.sh and the proxy script auto-source it
├── docs/
│   ├── setup-spec.md           # bootstrap spec (verified against official docs)
│   └── execution-plan.md       # phased host-setup plan (Phase 0 → 8)
├── scripts/
│   ├── tinfoil-proxy.sh        # idempotent proxy launcher; auto-sources .env
│   └── convert-pdfs.sh         # batch-converts new PDFs via Tinfoil docling
└── documents-from-user/
    ├── pdfs/                   # user drops PDFs here
    └── pdfs-converted/         # markdown output lands here
```

## How the pieces wire together

- **Single-command bootstrap**: `./run.sh` is the canonical way users start everything. It sources `.env`, starts the Tinfoil proxy in the background if port 9099 is free, then `exec`s `opencode`. Don't introduce alternative paths (no `~/.zshrc` exports, no `direnv`).

- **Web frontend (optional)**: `./run-web.sh` is a sibling launcher for remote use over Tailscale. Same `.env`, same proxy, same `opencode.json` sandbox — but `exec`s `opencode web --hostname <tailscale-ipv4> --port <port>` instead of the TUI. Requires `OPENCODE_SERVER_PASSWORD` in `.env` (HTTP basic auth, username defaults to `opencode`). The bind host comes from `tailscale ip -4` unless `OPENCODE_WEB_HOST` is set.

- **OpenCode config discovery**: OpenCode looks for `opencode.json` in the current directory or walks up to the nearest git dir. It **merges** with `~/.config/opencode/opencode.json`; project values win on conflicts. Launching `opencode` from the repo (or via `./run.sh`) picks up the project config.

- **Tinfoil provider**: `opencode.json` declares a custom OpenAI-compatible provider `tinfoil` pointing at `http://localhost:9099/v1`. OpenCode reads `{env:TINFOIL_API_KEY}` from the **process** environment — `.env` must be sourced before launching, which `run.sh` and `scripts/tinfoil-proxy.sh` both handle automatically.

- **basic-memory scoping**: the MCP entry in `opencode.json` sets `BASIC_MEMORY_MCP_PROJECT=no-peeking-please`, which constrains the MCP server to this project. The user registers the project on their machine via `basic-memory project add no-peeking-please "$(pwd)"`. The env var is set in the project-local config so OpenCode's MCP invocation stays explicit and doesn't depend on the global default.

- **Document conversion (PDFs → markdown)**: PDFs dropped into `documents-from-user/pdfs/` are converted by `scripts/convert-pdfs.sh`, which calls Tinfoil's docling endpoint (`POST /v1/convert/file`) through the same `localhost:9099` proxy. Output lands in `documents-from-user/pdfs-converted/` as `<name>.md` and becomes part of the Basic Memory knowledge graph on the next sync. The script is **idempotent** (skips PDFs that already have a `.md` output) and reads `TINFOIL_API_KEY` from `.env`.

## Sandboxing

`opencode.json` declares a `permission` block that scopes the agent to this repository:

- `external_directory: "deny"` — no reads, edits, or globs outside the repo root.
- `.env` / `.env.*` are read-deny and write-deny except `.env.example`.
- `bash` defaults to `ask`. A narrow allowlist covers safe verbs (`ls`, `cat`, `grep`, `find .`, `git status`/`diff`/`log`/`show`, `./run.sh`, `./run-web.sh`, `./scripts/convert-pdfs.sh`, `basic-memory *`, `tailscale ip *`, `tailscale status`). Denials cover `sudo`, destructive `rm -rf` patterns, piped curl/wget installs, and any `cd` that leaves the project (`cd ..`, `cd /...`, `cd ~...`).
- `webfetch` and `websearch` are `ask`.

**Operating posture**: the agent must respect these rules and not look for ways around them. If a task genuinely requires touching a denied path or running a blocked command, surface that to the user, explain why, and let them decide whether to amend the permission block or run the command manually. Do not chain allowlisted commands to achieve a denied effect.

This is a soft boundary, not a security boundary — a malicious or careless agent could still cause damage by combining allowlisted operations. The user has been told to monitor compliance; do not rely on the sandbox alone.

## Non-obvious execution constraints

- **Never hardcode `TINFOIL_API_KEY`**. It lives in `.env` at the repo root (gitignored) and is loaded into the process environment by `run.sh` and `scripts/tinfoil-proxy.sh`. Do not suggest exporting it in `~/.zshrc` or anywhere else.
- **The user owns their `default_project`**. Don't change it without asking; other Basic Memory clients on the machine may depend on it.
- **The markdown files in this repo are knowledge-graph content**. Treat user notes as personal data — confirm before deleting or rewriting prose authored by the user.
- **`opencode.json` must stay at repo root** (not `config/opencode.json`) — that's where OpenCode's config loader looks.
- **Show before writing host files**. The sandbox already denies external paths; if the user asks for something host-level (e.g. `~/.config/opencode/`), surface it explicitly and ask before writing.
- **Never bind `opencode web` to `0.0.0.0`**. `./run-web.sh` resolves `tailscale ip -4` deliberately so the listener stays off the local LAN/Wi-Fi — only tailnet peers can reach it. If the user wants a different interface they can set `OPENCODE_WEB_HOST` in `.env`; do not edit the launcher to default to `0.0.0.0` "for convenience".

## When the user asks to convert PDFs

If the user asks the agent to convert PDFs (e.g. "convert any new PDFs", "run docling on the new files"), the canonical action is:

```bash
./scripts/convert-pdfs.sh
```

That script handles the full loop — discovering unconverted PDFs in `documents-from-user/pdfs/`, calling `/v1/convert/file` via the proxy, and writing markdown to `documents-from-user/pdfs-converted/`. Do not roll your own curl invocation unless the script has failed in a way that requires diagnosis.

`DOCLING_MODE` env var selects the extraction mode: `text` (default), `vision`, `images`, `raw`, `vlm`. Pick `vision` or `vlm` only if the user has scanned/handwritten PDFs.

## Verification commands (after host setup)

```bash
opencode --version
opencode mcp list                  # should list `basic-memory`
basic-memory project list          # should include `no-peeking-please`
lsof -i :9099                      # should show the Tinfoil proxy
curl http://localhost:9099/v1/chat/completions \
  -H "Authorization: Bearer $TINFOIL_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"gemma4-31b","messages":[{"role":"user","content":"ping"}]}'
```
