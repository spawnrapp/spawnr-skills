#!/usr/bin/env bash
# Spawnr Skill Setup — installs the Spawnr CLI from PyPI, points it at your server and starts `spawnr login`.
# Run once: bash setup.sh
# Developers: SPAWNR_LOCAL_DEV=/path/to/AgentTaskTracker installs editable checkouts of the CLI and the MCP server instead, and registers the MCP server with Claude Code.
set -euo pipefail

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
DIM='\033[2m'
RESET='\033[0m'

log()  { echo -e "${GREEN}[spawnr]${RESET} $*"; }
warn() { echo -e "${YELLOW}[spawnr]${RESET} $*"; }
die()  { echo -e "${RED}[spawnr]${RESET} $*" >&2; exit 1; }

# ── Detect Python package manager ────────────────────────────────────────────

detect_pip() {
    if command -v uv &>/dev/null; then
        echo "uv pip"
    elif command -v pip3 &>/dev/null; then
        echo "pip3"
    elif command -v pip &>/dev/null; then
        echo "pip"
    else
        echo ""
    fi
}

# ── Install the CLI (and, for local dev, the MCP server) ───────────────────

if [[ -n "${SPAWNR_LOCAL_DEV:-}" ]]; then
    PIP_CMD=$(detect_pip)
    if [[ -z "$PIP_CMD" ]]; then
        die "No Python package manager found. Install pip or uv first."
    fi
    log "Using local editable install (SPAWNR_LOCAL_DEV=$SPAWNR_LOCAL_DEV)"
    # spawnr-cli now lives in its own repo (sibling checkout by default).
    # Override with SPAWNR_CLI_LOCAL_DEV if it's elsewhere.
    $PIP_CMD install -e "${SPAWNR_CLI_LOCAL_DEV:-$SPAWNR_LOCAL_DEV/../spawnr-cli}"
    # spawnr-mcp depends on spawnr-core: install both from the checkout.
    $PIP_CMD install -e "$SPAWNR_LOCAL_DEV/sdks/python-core" -e "$SPAWNR_LOCAL_DEV/mcp"
    log "CLI + MCP installed."
else
    # `spawnr` is the CLI's package on PyPI. Install only the CLI here:
    # the skills use the hosted /mcp.
    if command -v pipx &>/dev/null; then
        pipx install spawnr
        BIN="${PIPX_BIN_DIR:-$HOME/.local/bin}"   # pipx's bin folder (pipx 1.0 has no 'pipx environment')
    elif command -v uv &>/dev/null; then
        # uv 0.2.18 to 0.2.24 exit 1 when spawnr is already installed (spawnr-skills#104): go on when `uv tool list` has it, else exit with uv's code.
        # No grep -q: under pipefail, grep stopping early could fail the pipeline.
        uv tool install spawnr || { rc=$?; uv tool list 2>/dev/null | grep -E '^spawnr( |$)' >/dev/null || exit "$rc"; }
        BIN=$(uv tool dir --bin 2>/dev/null || true)
    elif command -v pip3 &>/dev/null || command -v pip &>/dev/null; then
        PIP=$(command -v pip3 || command -v pip)
        if [[ -n "${VIRTUAL_ENV:-}" ]]; then
            "$PIP" install spawnr   # --user is refused inside a virtualenv
            BIN="$VIRTUAL_ENV/bin"
        else
            "$PIP" install --user spawnr
            BIN="$(python3 -m site --user-base 2>/dev/null || true)/bin"
        fi
    else
        die "No installer found. Install pipx (https://pipx.pypa.io), then run this again."
    fi
    log "CLI installed. For MCP, point your MCP client at your Spawnr host root plus /mcp (agent: X-API-Key header; you: OAuth sign-in)."
    # If $BIN holds spawnr, stop before the login unless the spawnr on PATH is that copy (spawnr-skills#78).
    if [[ -x "$BIN/spawnr" && ! "$(command -v spawnr)" -ef "$BIN/spawnr" ]]; then
        die "spawnr is installed in $BIN, but that folder is not on your PATH or another spawnr comes first. Run 'export PATH=\"$BIN:\$PATH\"' (add that line to your shell profile to keep it), then run this again."
    fi
fi

# ── Register the MCP server with Claude Code (local dev only) ────────────────

if [[ -n "${SPAWNR_LOCAL_DEV:-}" ]]; then
    MCP_ADD=(claude mcp add -s user spawnr -e "SPAWNR_BASE_URL=${SPAWNR_BASE_URL:-http://localhost:8000}" -- spawnr-mcp serve)
    if command -v claude &>/dev/null; then
        "${MCP_ADD[@]}" || warn "Claude Code did not add spawnr (its message is above). If spawnr is already registered, 'claude mcp get spawnr' shows it."
    else
        warn "Claude Code not found. Register the MCP server later with: ${MCP_ADD[*]}"
    fi
fi

# ── Server address and auth check ────────────────────────────────────────────

# With either install, stop before the login when no spawnr is on PATH at all (spawnr-skills#92, #105).
command -v spawnr >/dev/null || die "spawnr is installed, but no spawnr is on your PATH. Add the folder your installer put it in to PATH, then run this again."
# Point the CLI at a server before the login, unless it has an address saved: never replace that one,
# even the staging default spawnr 0.2.0 saves with any setting, so the message names the address in use.
# SPAWNR_API_URL is the CLI's own variable (when set, the CLI uses it over the saved address on every run).
# SPAWNR_BASE_URL above is spawnr-mcp's: it only configures the local MCP server.
CONFIG_DIR="${SPAWNR_CONFIG_DIR:-$HOME/.spawnr}"
case "$CONFIG_DIR" in "~" | "~/"*) CONFIG_DIR="$HOME${CONFIG_DIR#"~"}" ;; esac   # like the CLI, expand a leading ~ or ~/ (not ~user)
CONFIG_FILE="$CONFIG_DIR/config.toml"   # the file the CLI saves to
if ! grep -Eqs '^[[:space:]]*base_url[[:space:]]*=' "$CONFIG_FILE"; then
    API_URL="${SPAWNR_API_URL:-https://api.spawnr.app}"
    log "Setting the server address to $API_URL..."
    spawnr config set base_url "$API_URL" || die "Could not save the server address $API_URL; the CLI's message is above."
else
    warn "The CLI has a server address saved, so setup.sh keeps it. The CLI uses $(spawnr config get base_url -o human 2>/dev/null). To change it, run 'spawnr logout', then 'spawnr auth clear-key' (spawnr 0.3.0 or later; upgrade an older CLI first), then 'spawnr config set base_url <address>', then 'spawnr login'. Logout keeps an agent key stored with 'spawnr auth set-key', and the CLI sends that key in preference to the login token wherever both are accepted, even in the workspace lookup 'spawnr login' makes."
fi
# Logged in means the CLI holds a login token. config.toml alone is no sign: the address step writes it.
LOGIN_STATE=$(spawnr config get token -o human 2>/dev/null || true)
if [[ -n "$LOGIN_STATE" && "$LOGIN_STATE" != *"not logged in"* ]]; then
    warn "Already logged in. Run 'spawnr logout && spawnr login' to re-auth."
else
    log "Launching login flow..."
    spawnr login || warn "Login skipped or failed. Run 'spawnr login' manually."
fi

# ── Done ─────────────────────────────────────────────────────────────────────

echo ""
log "${BOLD}Setup complete.${RESET}"
echo ""
echo -e "  ${DIM}CLI:${RESET}   spawnr task list"
if [[ -n "${SPAWNR_LOCAL_DEV:-}" ]]; then
    echo -e "  ${DIM}MCP:${RESET}   spawnr_list_tasks({\"status\": \"open\"})"
    echo -e "  ${DIM}Auth:${RESET}  spawnr login  (CLI)  |  spawnr_auth  (MCP)"
else
    echo -e "  ${DIM}MCP:${RESET}   connect your MCP client to <your Spawnr host>/mcp (agent: X-API-Key header; you: OAuth sign-in)"
    echo -e "  ${DIM}Auth:${RESET}  spawnr login  (CLI)"
fi
echo ""
