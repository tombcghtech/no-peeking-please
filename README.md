# no-peeking-please

A starter workspace for a private AI coding stack:

```
OpenCode (terminal agent) → Tinfoil proxy (localhost:9099) → Tinfoil secure enclave
                                                              ↕
                                              Basic Memory MCP (knowledge graph = this repo)
```

The whole workspace (this README, AGENTS.md, docs/, anything you add) is the Basic Memory knowledge graph, registered as the `no-peeking-please` project.

## Quick start

```bash
# 1. Clone and enter the repo
git clone <your-fork-url> no-peeking-please
cd no-peeking-please

# 2. Install prerequisites (macOS / Apple Silicon shown — see docs/setup-spec.md for details)
brew install anomalyco/tap/opencode uv jq
curl -fsSL https://github.com/tinfoilsh/tinfoil-cli/raw/main/install.sh | sh
uv tool install basic-memory                            # exposes the `basic-memory` CLI on PATH

# 3. Add your Tinfoil API key
cp .env.example .env
$EDITOR .env            # set TINFOIL_API_KEY=...

# 4. Register this repo as a Basic Memory project
basic-memory project add no-peeking-please "$(pwd)"

# 5. Run it
./run.sh
```

`./run.sh` reads `.env`, starts the Tinfoil proxy in the background if it isn't already running, and launches OpenCode with the project-local config (provider, models, MCP server) loaded.

## Layout

```
.
├── run.sh                 # one-command launcher (loads .env, starts proxy, runs opencode TUI)
├── run-web.sh             # like run.sh but launches `opencode web` bound to your Tailscale IP
├── README.md              # you're reading it
├── AGENTS.md              # guidance for any coding agent working in this repo
├── opencode.json          # project-local OpenCode config (merges with global)
├── .env.example           # template for secrets — copy to .env (gitignored) and edit
├── docs/
│   ├── setup-spec.md      # bootstrap spec, verified against official docs
│   └── execution-plan.md  # phased host-setup plan (Phase 0 → 8)
├── scripts/
│   ├── tinfoil-proxy.sh   # idempotent Tinfoil proxy launcher (also auto-loads .env)
│   └── convert-pdfs.sh    # convert new PDFs in documents-from-user/pdfs/ via docling
├── documents-from-user/
│   ├── pdfs/              # drop PDFs here for conversion
│   └── pdfs-converted/    # markdown output lands here
└── .gitignore
```

## Secrets — one place: `.env`

All sensitive values live in `.env` at the repo root. **`.env` is gitignored**; commit `.env.example` instead.

The launcher (`run.sh`) and the proxy script (`scripts/tinfoil-proxy.sh`) both source `.env` automatically, so you don't need to export anything in your shell, edit `~/.zshrc`, or use any extra tooling. Add new secrets by writing them into `.env` and `.env.example` with a placeholder, and they'll be in the process environment whenever the launcher runs.

> Never put secrets in `~/.zshrc`, in `opencode.json`, or anywhere tracked by git.

## Daily use

```bash
cd ~/projects/no-peeking-please
./run.sh
```

If the proxy is already running from an earlier session, `run.sh` notices and just launches OpenCode.

### If the launcher won't run

`git clone` preserves the executable bit on the bundled scripts, so `./run.sh` should work straight after cloning. If you got the repo a different way (e.g. downloaded as a zip) the bit may have been stripped and you'll see `permission denied`. Two equivalent fixes:

```bash
# Option A — restore the executable bit, once.
chmod +x run.sh scripts/*.sh

# Option B — invoke via bash explicitly.
bash ./run.sh
bash scripts/convert-pdfs.sh
```

After significant file moves or large content changes, reindex the knowledge graph:
```bash
basic-memory reindex -p no-peeking-please
```

## Run from another device over Tailscale

`./run-web.sh` boots the same proxy + workspace but launches `opencode web` — a headless OpenCode server with a bundled browser UI — bound to this machine's Tailscale IPv4 address. Anything else on the same tailnet (e.g. your phone) can drive the agent from a browser.

**Prerequisites**

- [Tailscale](https://tailscale.com/download) installed and signed-in on both the host machine and the device you'll use to connect (phone, laptop, etc.). `tailscale status` on the host should show it's online.
- A long random password set in `.env` as `OPENCODE_SERVER_PASSWORD` — gates HTTP basic auth on the web UI.

**On the host:**

```bash
./run-web.sh
# → opencode web → http://100.x.y.z:4096
# → auth: basic (username: opencode, password: from .env)
```

The launcher resolves your Tailscale IPv4 via `tailscale ip -4` and binds the server to it — the listener is invisible to your LAN/Wi-Fi, only reachable from devices on your tailnet. Override with `OPENCODE_WEB_HOST` / `OPENCODE_WEB_PORT` in `.env` if you need a different interface or port.

**On the phone:** open the printed URL in any browser. Username defaults to `opencode`; the password is whatever you put in `.env`.

**Why HTTP, not HTTPS?** Tailscale's WireGuard tunnel already encrypts everything between the two devices, so plain HTTP is safe inside the tailnet. iOS/Android may show a "Not Secure" badge in the address bar — that warning is about the lack of TLS on the HTTP layer, not about an actual transport-level leak. If you'd rather have a real `https://<machine>.<tailnet>.ts.net` URL, run `tailscale serve --bg --https=443 http://127.0.0.1:4096` separately; that's outside the scope of this script.

**Public internet access** is intentionally not supported here. If you ever want it, look at `tailscale funnel` — and think hard before you do.

## Convert PDFs to markdown

Drop PDFs into `documents-from-user/pdfs/`, then ask the agent inside OpenCode to convert them — for example:

> "Convert any new PDFs in documents-from-user/pdfs/ to markdown."

The agent will run `./scripts/convert-pdfs.sh`, which:
- skips any PDF that already has a corresponding `.md` in `documents-from-user/pdfs-converted/`
- POSTs each remaining PDF to Tinfoil's docling endpoint (`/v1/convert/file`) through the local proxy
- writes the extracted markdown to `documents-from-user/pdfs-converted/<name>.md`

Set `DOCLING_MODE` to override extraction mode (`text` (default), `vision`, `images`, `raw`, `vlm`). Example:
```bash
DOCLING_MODE=vision ./scripts/convert-pdfs.sh
```

The converted markdown is part of the Basic Memory knowledge graph just like any other markdown in the repo, so it gets indexed and is searchable from the agent on the next sync.

## Why this exists

- **Privacy**: all inference routes through Tinfoil's secure enclave via a local attested proxy — no raw prompts leaving the machine unencrypted.
- **Memory**: Basic Memory gives the agent a persistent, local-first knowledge graph backed by plain markdown files that you own.
- **Model choice**: OpenCode lets you swap Tinfoil-hosted models (DeepSeek, GLM, Kimi, Gemma, GPT-OSS, Llama) without changing agents.

## Available models

The bundled `opencode.json` exposes the current Tinfoil chat models. Default is `tinfoil/gemma4-31b`; switch with `/model` inside OpenCode.

| Model ID | Notes |
|---|---|
| `deepseek-v4-pro` | 1.6T total / 49B activated, 800K context |
| `glm-5-1` | 754B / 40B active, 200K context, agentic engineering |
| `kimi-k2-6` | 1T / 32B activated, 256K context, vision + tool use |
| `gemma4-31b` | 31B, 256K context, thinking mode + vision (default) |
| `gpt-oss-120b` | 117B / 5.1B active, 131K context |
| `llama3-3-70b` | 70B, 128K context |

See [docs.tinfoil.sh](https://docs.tinfoil.sh/llms.txt) for the authoritative list — model availability changes.

## Sandboxing — keeping the agent in this directory

`opencode.json` ships with a `permission` block that constrains what OpenCode can do:

- **`external_directory: "deny"`** — file reads, edits, globs, and grep calls outside this repo are blocked outright.
- **`read` / `edit`** — `.env` and `.env.*` are denied (except `.env.example`); `opencode.json` and `.gitignore` require explicit confirmation before edit.
- **`bash`** — defaults to `ask`. A small allowlist covers the common safe verbs (`ls`, `cat`, `grep`, `find .`, `git status`/`diff`/`log`/`show`, `./run.sh`, `./scripts/convert-pdfs.sh`, `basic-memory *`). A short denylist blocks obvious foot-guns (`sudo`, `rm -rf /` and friends, `cd ..` / `cd /…` / `cd ~…`, piped curl/wget installs).
- **`webfetch` / `websearch`** — both `ask`, so the agent has to surface every external request.

If you want to loosen or tighten any of this, edit the `permission` block directly. The patterns are documented at <https://opencode.ai/docs/permissions>.

> **This is not a security boundary.** The sandbox raises the cost of accidents but a sufficiently determined agent (or one that strings together two allowlisted commands) can still cause damage. **You still need to monitor what the agent does.** Review prompts before and after they run; check the diff before approving a write; refuse anything that looks off. If the agent starts asking for an unusual bash command, take that as a signal — not a step to wave through.

## A note on privacy

The repo itself is a template; what you add to it is yours. Markdown you create in this directory becomes part of your Basic Memory knowledge graph and may contain personal content. Treat your fork accordingly: keep it local, or push to a private remote.
