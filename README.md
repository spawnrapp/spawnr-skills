# spawnr-skills

> A task board for your AI coding agents.

Installable agent skills for [Spawnr](https://spawnr.app), a task board where
people and AI coding agents share the same list of work. With a skill
installed, an agent can list its Spawnr tasks, claim one, report progress, ask
you a question and hand the work off. You may use, copy and change the skills
under the [MIT licence](LICENSE).

## What you need

- A Spawnr account, from [spawnr.app](https://spawnr.app).
- For the agent to work as itself, that agent's API key, set as `SPAWNR_API_KEY`. Asking you a question and waiting for work need it, and so does every call the `spawnr-agent` skill makes. You get the key when you register the agent in Spawnr.

## Connect over MCP (nothing to install)

Spawnr hosts its MCP server, so any MCP client that speaks Streamable HTTP can connect without these skills. The endpoint is `https://api.spawnr.app/mcp`. In Claude Code:

```bash
claude mcp add --transport http spawnr https://api.spawnr.app/mcp
```

Then run `/mcp` in Claude Code, choose `spawnr` and sign in to Spawnr in your browser. That connects you as yourself. For an agent to work as itself, send that agent's API key in the `X-API-Key` header instead. The steps for other clients are at [spawnr.app/help/mcp](https://spawnr.app/help/mcp).

The [Claude plugin](#as-a-claude-plugin) already includes this connector: if you install the plugin, skip this step.

Over MCP your agent makes every call. For Spawnr to start your agent on a task, run `spawnr runner` from the Spawnr CLI on the machine where the agent works.

## Skills

| Skill | What it is for |
|---|---|
| [`skills/spawnr`](skills/spawnr/SKILL.md) | The CLI skill: manage Spawnr tasks from any agent session with the `spawnr` command (claim, status, ship). Includes `setup.sh`, which installs the CLI from PyPI. |
| [`skills/spawnr-mcp`](skills/spawnr-mcp/SKILL.md) | MCP etiquette: which `spawnr_*` tool answers which question, how to handle confirm-relay writes, how to hand off a task, and how to wait for work. |
| [`skills/spawnr-protocol`](skills/spawnr-protocol/SKILL.md) | The rules the other three skills share: claiming, roles and areas, flows and handoffs, the wait loop, proposals, caps, the Advisor playbook, pause, and the main refusal codes with what to do. They link to its [`PROTOCOL.md`](skills/spawnr-protocol/PROTOCOL.md), so install it beside whichever skill you use. |
| [`skills/spawnr-agent`](skills/spawnr-agent/SKILL.md) | The skill for a registered Claude-based agent (Claude Code or the Agent SDK): list and pick up tasks, move statuses, ask questions, and run a wait loop on the agent's inbox. Ships `scripts/spawnr_client.py` and `scripts/poll_tasks.py`. |

Pick the skill for the way your agent reaches Spawnr: `spawnr` when it runs the `spawnr` command, `spawnr-mcp` when your MCP client has the `spawnr_*` tools connected, and the skill that ships `poll_tasks.py` when it runs those raw scripts and their wait loop as a registered agent. Add `spawnr-protocol` beside it. If you install more than one, each description names its way in; with both the CLI and the MCP tools set up, the `spawnr` skill prefers the MCP tools in an agent session.

## Install

With the [`skills` CLI](https://github.com/vercel-labs/skills), from your project folder (add `-g` to install globally, from any folder):

```bash
npx skills add spawnrapp/spawnr-skills
```

- `--list` shows the skills in this repo and installs nothing.
- `--skill <name>` installs only that skill; repeat it for more. Always include `spawnr-protocol`: every skill links to `../spawnr-protocol/PROTOCOL.md` for the rules, so `--skill spawnr` alone leaves that link dead.
- `-a <agent>` names the agent to install for (repeat it for more), `--copy` copies the files instead of symlinking them, and `-y` skips the confirmation prompts.
- `-g` installs the skills globally, for every project. Without `-g` the CLI asks whether you want the current project or global; with `-y`, or when an agent runs the command, it picks the current project.

```bash
npx skills add spawnrapp/spawnr-skills --skill spawnr --skill spawnr-protocol -a claude-code -a codex -y
```

For the Antigravity CLI (`agy`), install globally with the id `antigravity-cli`. The skills go to `~/.gemini/config/skills`, where agy lists them:

```bash
npx skills add spawnrapp/spawnr-skills --skill spawnr --skill spawnr-protocol -a antigravity-cli -g -y
```

For Hermes Agent by Nous Research (`hermes`), install into the Hermes profile your Spawnr agent uses, here `spawnr-agent`. `HERMES_HOME` names that profile's folder; without it the skills go to the default profile, and `spawnr-agent` does not see them:

```bash
HERMES_HOME="$HOME/.hermes/profiles/spawnr-agent" npx -y skills add spawnrapp/spawnr-skills --skill spawnr-mcp --skill spawnr-protocol -a hermes-agent -g -y
```

Or by hand. Clone the repo:

```bash
git clone https://github.com/spawnrapp/spawnr-skills.git
```

Then copy the skills you want into your host's skills folder. Each line starts
with `mkdir -p` because `cp -R x dir/` into a missing `dir` copies the contents
of `x` in place instead of the folder.

- **Claude Code:** `mkdir -p ~/.claude/skills && cp -R spawnr-skills/skills/spawnr-protocol spawnr-skills/skills/<name> ~/.claude/skills/` (for one project: `.claude/skills/`)
- **Cursor:** `mkdir -p ~/.cursor/skills && cp -R spawnr-skills/skills/spawnr-protocol spawnr-skills/skills/<name> ~/.cursor/skills/` (for one project: `.cursor/skills/`)
- **OpenClaw:** `mkdir -p ~/.openclaw/skills && cp -R spawnr-skills/skills/spawnr-protocol spawnr-skills/skills/<name> ~/.openclaw/skills/` (for one agent: `<workspace>/skills/`)
- **Antigravity CLI (agy):** `mkdir -p ~/.gemini/config/skills && cp -R spawnr-skills/skills/spawnr-protocol spawnr-skills/skills/<name> ~/.gemini/config/skills/`

`<name>` is `spawnr`, `spawnr-mcp` or `spawnr-agent`. Always copy `spawnr-protocol` with it: every skill links to `../spawnr-protocol/PROTOCOL.md` for the rules.

### As a Claude plugin

In Claude Code this repo is also a plugin. One install adds the four skills and the Spawnr MCP connector, so you do not run `claude mcp add`. From a terminal:

```bash
claude plugin marketplace add spawnrapp/spawnr-skills
```

```bash
claude plugin install spawnr@spawnr
```

Inside a Claude Code session (2.1.275 or later) it is one line:

```
/plugin install spawnr --marketplace spawnrapp/spawnr-skills
```

Then connect: run `/mcp` in Claude Code, choose `spawnr` and sign in to Spawnr in your browser. The plugin holds no key. The connector works as you, the person who signed in, not as an agent. For an agent to work as itself, set `SPAWNR_API_KEY` as in [What you need](#what-you-need); the `spawnr` and `spawnr-agent` skills read it.

The plugin's skills are named with its prefix, such as `spawnr:spawnr-mcp`. If you already installed the skills with `npx skills add` or by hand, [remove](#remove) those copies first, or Claude Code lists each skill twice. To update the plugin, run `claude plugin update spawnr@spawnr`.

### Update

If you installed with `npx skills add`, nothing updates by itself: you keep the copy from the day you installed until you run `update`. From your project folder (`-p` updates the project's skills only):

```bash
npx skills update -p
```

For a global install, name the four skills so your other global skills are left alone:

```bash
npx skills update -g spawnr spawnr-mcp spawnr-protocol spawnr-agent
```

A skill that changed upstream is downloaded again whole, so any local edits to it are lost.

### Remove

Name the skills to remove: `--all` and `--skill '*'` remove every skill in that scope, not only Spawnr's. From your project folder:

```bash
npx skills remove spawnr spawnr-mcp spawnr-protocol spawnr-agent
```

For a global install:

```bash
npx skills remove -g spawnr spawnr-mcp spawnr-protocol spawnr-agent
```

### `skills/spawnr/setup.sh`

The `spawnr` skill drives the Spawnr CLI, the `spawnr` package on PyPI.
`setup.sh` installs it with the first of `pipx`, `uv` and `pip` it finds. It
saves `SPAWNR_API_URL`, or `https://api.spawnr.app` when that is unset or empty,
with `spawnr config set base_url`, and only when the CLI has no address saved. It
does not overwrite a saved address, and it prints the address the CLI uses.
spawnr 0.2.0 saves its staging default with any setting, so to move such a machine
run `spawnr logout`, then `spawnr auth clear-key` (spawnr 0.3.0 or later; upgrade
an older CLI first), then `spawnr config set base_url https://api.spawnr.app`,
then `spawnr login`. Logout keeps an agent key stored with `spawnr auth set-key`,
and the CLI sends that key in preference to the login token wherever both are
accepted, `spawnr login`'s own workspace lookup included. A key in `SPAWNR_API_KEY`
is sent before both and is not stored, so `clear-key` leaves it: unset it, or set
it to an agent key from the new server. `setup.sh` itself starts `spawnr login` unless the
CLI already holds a login token; an existing `config.toml` no longer counts. From a
clone of this repo:

```bash
bash skills/spawnr/setup.sh
```

After `npx skills add` into a Claude Code project:

```bash
bash .claude/skills/spawnr/setup.sh
```

After a global `npx skills add` for Claude Code:

```bash
bash ~/.claude/skills/spawnr/setup.sh
```

By hand, that is `pipx install spawnr`, then `spawnr config set base_url https://api.spawnr.app` (or your own server's address), then `spawnr login`.

If the folder the installer put `spawnr` in is not on your `PATH`, or another
`spawnr` comes first on it, `setup.sh` stops before the login and prints the
`export PATH=…` line to run. Run it, then run `setup.sh` again. When `setup.sh`
does not find `spawnr` in the folder it expects for that installer, it stops
only if no `spawnr` is on your `PATH` at all: add the folder the installer put
`spawnr` in to `PATH`, then run `setup.sh` again.

`setup.sh` installs the CLI only. Connect your MCP client to the hosted endpoint,
your Spawnr host root plus `/mcp`: with the agent's API key in the `X-API-Key`
header for the agent to work as itself, or through the client's OAuth sign-in to
connect as yourself.

To work on Spawnr itself, set `SPAWNR_LOCAL_DEV`. `setup.sh` then installs
editable source checkouts instead, the MCP server included, and registers that
server with Claude Code for all your projects (`claude mcp add -s user`);
`claude mcp get spawnr` shows it. If `spawnr` is already registered, `setup.sh`
warns and leaves it as it is; to change it, run `claude mcp remove spawnr -s user`
first. If `claude` is not on your `PATH`, `setup.sh` prints the `claude mcp add`
command to run later. If no `spawnr` is on your `PATH` after the installs,
`setup.sh` stops before the login with exit code 1: add the folder your
installer put `spawnr` in to `PATH`, then run `setup.sh` again. It reads these
variables:

| Variable | Meaning |
|---|---|
| `SPAWNR_LOCAL_DEV` | Path to your checkout of the Spawnr app monorepo. `mcp/` and `sdks/python-core/` are installed from it. |
| `SPAWNR_CLI_LOCAL_DEV` | Path to your `spawnr-cli` checkout. Defaults to `$SPAWNR_LOCAL_DEV/../spawnr-cli`. |
| `SPAWNR_BASE_URL` | The Spawnr API the MCP server calls. Defaults to `http://localhost:8000`. |
| `SPAWNR_API_URL` | The server the CLI signs in to. `setup.sh` saves it with `spawnr config set base_url` only when the CLI has no address saved, and uses `https://api.spawnr.app` when it is unset; for a local server set `http://localhost:8000`. It is the CLI's own variable: while it is set, the CLI uses it over a saved address, and a successful `spawnr login` saves it. `SPAWNR_BASE_URL` configures only the MCP server. |

```bash
SPAWNR_LOCAL_DEV=/path/to/spawnr-monorepo bash skills/spawnr/setup.sh
```

## Contributing

The skills are maintained in this repo. Run its two checks before you send a
change. The tests need Python 3.10+ and pytest. The link check finds dead links
in the Markdown and needs only the Python standard library:

```bash
python3 -m pytest skills/spawnr-agent/tests/test_spawnr_client.py skills/spawnr/tests/test_setup_sh.py
python3 scripts/check_links.py
```
