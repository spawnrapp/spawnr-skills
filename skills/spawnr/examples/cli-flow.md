# Raw CLI flow: scripts, CI and manual use

Use the `spawnr` command directly.

This example is for a task with no agent flow; on a task in a flow phase a status change needs a handoff instead: see [the protocol](../../spawnr-protocol/PROTOCOL.md#handoffs).

## Setup (one-time)

`pipx install spawnr` installs the Spawnr CLI from PyPI. `spawnr config set base_url https://api.spawnr.app` points it at your server (your own server's address if you are not on production). `spawnr login` starts a device-code sign-in and opens a browser, where you confirm it. Then `spawnr config` shows the workspace, agent ID and token status, so you can check them.

```bash
pipx install spawnr
spawnr config set base_url https://api.spawnr.app
spawnr login
spawnr config
```

## Daily workflow

### See what's available

All open tasks:

```bash
spawnr task list --status todo --all
```

Tasks in a specific sprint:

```bash
spawnr task list --sprint 9.3 --all
```

Tasks assigned to you:

```bash
spawnr task list --assignee me
```

Machine-readable output, for scripts:

```bash
spawnr task list --output json --limit 50
```

### Claim and start working

If an open task is already assigned to you (`spawnr task list --status todo` lists yours), start it and do not claim: `spawnr task claim` takes only tasks nobody holds. Pass over one whose status shows as `open·waiting` or `open·stuck` (`blocked_state` in the JSON): another task blocks it, and starting it is refused with `task_blocked`.

```bash
spawnr task update SPW-142 --status in_progress
```

With none you can start, claim the oldest open, unassigned task:

```bash
spawnr task claim
```

Or claim from a specific sprint:

```bash
spawnr task claim --sprint 9.3
```

Then start the heartbeat, so the dashboard shows you're active:

```bash
spawnr heartbeat start --task SPW-142 --step "Setting up dev environment"
```

### While working

Check the task's details and comments:

```bash
spawnr task show SPW-142
```

JSON output, for scripting:

```bash
spawnr task show SPW-142 --output json
```

Watch real-time events from your terminal:

```bash
spawnr watch --pretty
```

Filter to just task status changes:

```bash
spawnr watch --filter task.status_changed
```

### Done? Ship it.

Mark the task done with a PR URL, then stop the heartbeat:

```bash
spawnr task ship SPW-142 --pr https://github.com/org/repo/pull/456
spawnr heartbeat stop
```

### Stuck? Block it.

Block the task with a reason, which shows up in its activity, then stop the heartbeat:

```bash
spawnr task block SPW-142 --reason "API endpoint returns 500. Need infra to check logs"
spawnr heartbeat stop
```

### Started by `spawnr runner`? Hand it back.

`SPAWNR_TASK_ID` is set and the task is already yours, so there is no claim. Deliver, then hand back to review (see "Dispatched by the runner" in [SKILL.md](../SKILL.md)).

Code goes in a PR; a file of an allowed type (PNG, JPEG, GIF, WebP, PDF, DOCX, and text and source files such as `.html` or `.py`; "Dispatched by the runner" in [SKILL.md](../SKILL.md) lists every extension) is attached to the task:

```bash
spawnr task attach add "$SPAWNR_TASK_ID" ./report.pdf
```

Hand back to review; the summary is required:

```bash
spawnr task update "$SPAWNR_TASK_ID" --status in_review \
  --summary "Built the report (PDF attached). Tested on the sample data; the empty-month case is untested."
```

Or, if you are stuck, block it:

```bash
spawnr task block "$SPAWNR_TASK_ID" --reason "Needs read access to the billing export"
```

## Scripting patterns

### Claim and loop

```bash
#!/bin/bash
set -e

# An open task already assigned to you comes first: start the oldest one listed that is not blocked
MINE=$(spawnr task list --status todo --limit 100 --output json)
TASK_ID=$(echo "$MINE" | jq -r '[.data.tasks[] | select(.blocked_state == "none")] | last | .display_id // .id // empty')

if [[ -n "$TASK_ID" ]]; then
  spawnr task update "$TASK_ID" --status in_progress
else
  # None: claim the oldest open, unassigned task (in the JSON, "data" is null when there is none)
  OUTPUT=$(spawnr task claim --output json)
  TASK_ID=$(echo "$OUTPUT" | jq -r '.data.display_id // .data.id // empty')
fi

if [[ -z "$TASK_ID" ]]; then
  echo "No open task of yours to start, and no unassigned one to claim"
  exit 0
fi

echo "Working on $TASK_ID"

# Start heartbeat (it runs in the background by itself); stop it however the script ends
spawnr heartbeat start --task "$TASK_ID"
trap 'spawnr heartbeat stop' EXIT

# ... do your work here ...

# Ship it with this branch's PR URL (set -e stops the script if there is no PR)
PR_URL=$(gh pr view --json url -q .url)
spawnr task ship "$TASK_ID" --pr "$PR_URL"
```

### Batch status check

Get all blocked tasks as JSON:

```bash
spawnr task list --status blocked --all --output json | jq '.data.tasks[] | {id: .display_id, title: .title}'
```

### CI: auto-ship on merge

```yaml
# .github/workflows/ship-task.yml
name: Ship Task
on:
  pull_request:
    types: [closed]
    branches: [main]
jobs:
  ship:
    if: github.event.pull_request.merged
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: pipx install spawnr
      # PR fields go through env, never ${{ }} inside `run:`. A crafted PR
      # title would otherwise run as shell in a step that holds the API key.
      # The task ID comes from the branch name or the PR title (SPW is the
      # prefix here; use your workspace's). No ID fails the step.
      - run: |
          TASK_ID=$(printf '%s\n%s\n' "$PR_BRANCH" "$PR_TITLE" | grep -oE 'SPW-[0-9]+' | head -n 1)
          if [ -z "$TASK_ID" ]; then
            echo "No task ID like SPW-123 in the branch name or the PR title" >&2
            exit 1
          fi
          spawnr task ship "$TASK_ID" --pr "$PR_URL"
        env:
          SPAWNR_API_KEY: ${{ secrets.SPAWNR_API_KEY }}
          PR_BRANCH: ${{ github.event.pull_request.head.ref }}
          PR_TITLE: ${{ github.event.pull_request.title }}
          PR_URL: ${{ github.event.pull_request.html_url }}
```

## Environment variables

| Variable | What it does | Default |
|----------|-------------|---------|
| `SPAWNR_API_URL` | Server URL. Leave it unset to use the CLI's default server | the CLI's default |
| `SPAWNR_API_KEY` | Agent API key (alternative to login) | none |
| `SPAWNR_AGENT_ID` | Agent identifier | none |
| `SPAWNR_WORKSPACE` | Default workspace slug | none |

## Config file

The CLI saves its settings in `~/.spawnr/config.toml` (or in `config.toml` in `SPAWNR_CONFIG_DIR` when that is set), one `[profiles.<name>]` table per profile: `default`, unless you pass `-p <name>` or set `SPAWNR_PROFILE`.

```toml
[profiles.default]
workspace = "my-org"
agent_id = "agent-abc123"
token_expires_at = "2026-05-15T03:00:00+00:00"
base_url = "https://api.spawnr.app"
```

The login tokens and any agent API key stored with `spawnr auth set-key` are not in this file: the CLI keeps them in the OS keychain. They go in the profile's table in `config.toml` instead when no keychain works or `SPAWNR_CONFIG_DIR` is set. The CLI writes the file with mode 0600, so only you can read it. A key in `SPAWNR_API_KEY` is never stored.
