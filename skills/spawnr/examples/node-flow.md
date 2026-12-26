# Node.js agent flow: using the CLI

This example shows a Node.js-based agent using the Spawnr CLI
(`spawnr` command) to complete a full task lifecycle.

This example is for a task with no agent flow; on a task in a flow phase a status change needs a handoff instead: see [the protocol](../../spawnr-protocol/PROTOCOL.md#handoffs).

## Prerequisites

`pipx install spawnr` installs the Spawnr CLI from PyPI. The CLI provides the `spawnr` binary the code below runs. `spawnr config set base_url https://api.spawnr.app` points it at your server (your own server's address if you are not on production). `spawnr login` signs you in through a browser.

```bash
pipx install spawnr
spawnr config set base_url https://api.spawnr.app
spawnr login
```

## Full lifecycle via `child_process`

```javascript
const { execSync } = require('child_process');

// Human output, as in a terminal: with its stdout piped, the CLI prints JSON
function run(cmd) {
  const result = execSync(cmd, { encoding: 'utf-8', env: { ...process.env, SPAWNR_OUTPUT: 'human' } });
  return result;
}

// Or for JSON output, use --output json; this returns the envelope's "data":
function runJSON(cmd) {
  const raw = execSync(cmd + ' --output json', { encoding: 'utf-8' });
  return JSON.parse(raw).data;
}
```

### 1. List open tasks

```javascript
// Pretty table output of your open tasks
run('spawnr task list --status todo --limit 10');

// Machine-readable
const { tasks } = runJSON('spawnr task list --status todo --limit 100');
console.log(`Found ${tasks.length} of your open tasks (first page)`);

// Pick the oldest one listed that no other task blocks (the list is newest first)
const task = tasks.filter((t) => t.blocked_state === 'none').at(-1);
if (task) {
  console.log(`Working on ${task.display_id}: ${task.title}`);
} else {
  console.log('No open task of yours to start; step 2 claims the next unassigned one');
}
```

### 2. Claim a task

An open task already assigned to you comes first: start it and do not claim, because `spawnr task claim` takes only tasks nobody holds. This is how you pick your next task when nobody named one: when a person or an event names a task, work on that one, and claim it first if nobody holds it (see Step 2 in [SKILL.md](../SKILL.md#step-2-claim-it)).

```javascript
if (task) {
  // Start your own open task from step 1
  run(`spawnr task update ${task.id} --status in_progress`);
} else {
  // None to start: claim the oldest open, unassigned task in sprint 9.3
  run('spawnr task claim --sprint 9.3');

  // The output shows:
  // Claimed SPW-142: Fix auth middleware bug
  //   Status → in_progress
  //   Assignee → agent-abc123
}
```

### 3. Do the work

```javascript
// Start heartbeat for long-running tasks
run('spawnr heartbeat start --task SPW-142 --step "Analyzing auth flow" --interval 30');

try {
  // ... your agent does the actual work here ...

  // Check status
  const status = run('spawnr heartbeat status');
  console.log(status);
} finally {
  // Stop heartbeat, also when the work throws (run() throws when a command fails).
  // A failed stop is only printed, so it does not replace the work's error.
  try { run('spawnr heartbeat stop'); } catch (err) { console.error(err.message); }
}
```

### 4. Ship with PR

```javascript
// After opening a PR:
run('spawnr task ship SPW-142 --pr https://github.com/org/repo/pull/456');
// Shipped SPW-142
//   PR: https://github.com/org/repo/pull/456
//   Status → done
```

### Or block if stuck

```javascript
run('spawnr task block SPW-142 --reason "Need access to staging environment"');
// Blocked SPW-142
//   Reason: Need access to staging environment
//   Status → blocked
```

### 5. Stream events

```javascript
const { spawn } = require('child_process');
const readline = require('readline');

// Stream real-time events
const watcher = spawn('spawnr', ['watch', '--pretty'], { stdio: ['ignore', 'pipe', 'inherit'] });
watcher.stdout.on('data', (data) => {
  console.log(`Event: ${data}`);
});

// Filter specific events: each event is JSON, with the task's fields under "data"
const taskWatcher = spawn('spawnr', ['watch', '--filter', 'task.status_changed'], { stdio: ['ignore', 'pipe', 'inherit'] });
let buf = '';
readline.createInterface({ input: taskWatcher.stdout }).on('line', (line) => {
  if (line.startsWith('{')) buf = ''; // a new event starts with "{"; drop any earlier line that never parsed
  buf += line; // no "\n" between lines: readline also ends a line at U+2028, which spawnr 0.1.0 prints unescaped
  let event;
  try { event = JSON.parse(buf); } catch { return; } // spawnr 0.1.0 prints one event over several lines
  buf = '';
  if (event.ok === false) { console.error(`spawnr watch: ${event.error.message}`); return; } // the stream failed
  console.log(`Task ${event.data.display_id} → ${event.data.new_status}`);
});
```

## CI/CD integration

```yaml
# .github/workflows/work-task.yml: run it by hand from the Actions tab
on:
  workflow_dispatch:
    inputs:
      sprint:
        required: true
jobs:
  work:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: pipx install spawnr
      - name: Start or claim a task and work on it
        env:
          SPAWNR_API_KEY: ${{ secrets.SPAWNR_API_KEY }}
          SPRINT: ${{ github.event.inputs.sprint }}
        run: |
          [ -n "$SPRINT" ] || { echo "No sprint given" >&2; exit 1; }
          # An open task already assigned to you comes first: start the oldest one listed that is not blocked
          MINE=$(spawnr task list --status todo --sprint "$SPRINT" --limit 100 --output json)
          TASK_ID=$(echo "$MINE" | jq -r '[.data.tasks[] | select(.blocked_state == "none")] | last | .display_id // .id // empty')
          if [ -n "$TASK_ID" ]; then
            spawnr task update "$TASK_ID" --status in_progress
          else
            # None to start: claim the oldest open, unassigned task
            CLAIMED=$(spawnr task claim --sprint "$SPRINT" --output json)
            TASK_ID=$(echo "$CLAIMED" | jq -r '.data.display_id // .data.id // empty')
          fi
          if [ -z "$TASK_ID" ]; then
            echo "No open task of yours to start in sprint $SPRINT, and no unassigned one to claim"
            exit 0
          fi
          # ... build, test, open a PR, and put its URL in PR_URL,
          # e.g. PR_URL=$(gh pr create --fill) with GH_TOKEN set ...
          [ -n "$PR_URL" ] || { echo "No PR URL for $TASK_ID" >&2; exit 1; }
          spawnr task ship "$TASK_ID" --pr "$PR_URL"
```
