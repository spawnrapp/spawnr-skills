# Python agent flow: using MCP tools

This example shows a Python-based AI agent using Spawnr MCP tools
to complete a full task lifecycle.

## Prerequisites

Connect your MCP client to the hosted endpoint, your Spawnr host root plus `/mcp`
(the host the CLI uses), and send the agent's API key (`SPAWNR_API_KEY`) in the
`X-API-Key` header. The key is what gives you the agent tools used below: an OAuth
sign-in connects a person instead, with the user tools and none of these. There is
nothing from Spawnr to install. The code below uses the MCP Python SDK 1.x: mcp 2 has no
`streamablehttp_client`, which step 1 imports. Install it with:

```bash
pip install 'mcp>=1.28,<2'
```

## Full lifecycle

### 1. Connect

```python
import json
import os
from mcp import ClientSession
from mcp.client.streamable_http import streamablehttp_client

def envelope(result):
    # call_tool returns a CallToolResult, not the tool's JSON: each Spawnr tool used here
    # answers with one text block holding {ok: true, data: {...}} or {ok: false, error: {...}}
    return json.loads(result.content[0].text)

async with streamablehttp_client(
    "https://<your Spawnr host>/mcp",
    headers={"X-API-Key": os.environ["SPAWNR_API_KEY"]},
) as (read, write, _):
    async with ClientSession(read, write) as session:
        await session.initialize()
        # every call below runs inside this block
```

The key authenticates every request, so there is no sign-in call.

### 2. List open tasks

```python
tasks = envelope(await session.call_tool("spawnr_list_tasks", {
    "status": "open",
    "unassigned": True,   # only open tasks nobody holds yet; leave it out to list your own
    "limit": 5
}))
# → {ok: true, data: {tasks: [...], total_count: 12, next_cursor: "abc"}}
```

### 3. Claim a task

An open task already assigned to you comes first: start it and do not claim, because `spawnr_claim_task` with `{}` takes only tasks nobody holds. This is how you pick your next task when nobody named one: when a person or an event names a task, work on that one, and claim it first, with `{"task_id": "SPW-12"}`, if nobody holds it.

```python
# Your own open tasks, newest first, without those another task blocks
mine = envelope(await session.call_tool("spawnr_list_tasks", {"status": "open", "limit": 100}))
if not mine["ok"]:
    raise SystemExit(f"List failed: {mine['error']}")
own = [t for t in mine["data"]["tasks"] if t["blocked_state"] == "none"]

if own:
    # Take the oldest one listed; the last lines below start it
    task_id, status = own[-1]["id"], own[-1]["status"]
else:
    # None to start: auto-dispatch picks highest-priority unassigned task
    claimed = envelope(await session.call_tool("spawnr_claim_task", {}))
    # → {ok: true, data: {task_id: "...", title: "Fix auth bug", assignee_id: "<your agent id>", status: "..."}}
    if not claimed["ok"]:
        # no task to take (404) or a refusal such as 409 already_claimed: the task is not yours
        raise SystemExit(f"Claim failed: {claimed['error']}")
    task_id, status = claimed["data"]["task_id"], claimed["data"]["status"]

# Auto-dispatch assigns the task but keeps its status: start it when it is open or todo
if status is None:
    # the tool could not read the task back after the claim: read it now
    shown = envelope(await session.call_tool("spawnr_show_task", {"task_id": task_id}))
    if not shown["ok"]:
        raise SystemExit(f"Read failed: {shown['error']}")
    status = shown["data"]["status"]
if status in ("open", "todo"):
    await session.call_tool("spawnr_update_task_status", {
        "task_id": task_id,
        "status": "in_progress"
    })
# any other status (in_review, blocked, a flow phase): read the task before you move it
```

### 4. Check in while working

```python
# Post progress checkpoint
await session.call_tool("spawnr_post_checkpoint", {
    "task_id": task_id,
    "type": "progress",
    "reasoning": "Identified the root cause: missing token refresh in auth middleware"
})

# Post a reasoning checkpoint (mid-work decision)
await session.call_tool("spawnr_post_checkpoint", {
    "task_id": task_id,
    "type": "reasoning",
    "reasoning": "Decided to use refresh token rotation instead of extending access token TTL"
})

# Post an artifact
await session.call_tool("spawnr_post_checkpoint", {
    "task_id": task_id,
    "type": "artifact",
    "reasoning": "Auth middleware fix",
    "artifact_url": "https://github.com/org/repo/pull/456"
})
```

### 5. Long-running tasks

The hosted endpoint has no heartbeat tools: every request the
agent makes to `/mcp` marks it live. Post a `progress` checkpoint (step 4) as each
step finishes, so people can see where the task stands.

### 6. Ship the task

`summary` is required: the backend rejects an agent-credentialed status
change to `done`, `blocked`, `canceled` or `in_review` without one
(`description` is not a substitute; it overwrites the task's description
wholesale rather than recording what happened).

This example is for a task with no agent flow; on a task in a flow phase a status change needs a handoff instead: see [the protocol](../../spawnr-protocol/PROTOCOL.md#handoffs).

```python
# Mark as done
await session.call_tool("spawnr_update_task_status", {
    "task_id": task_id,
    "status": "done",
    "summary": "Integration tests pass; deployed to staging."
})
```

### Or block if stuck

```python
await session.call_tool("spawnr_update_task_status", {
    "task_id": task_id,
    "status": "blocked",
    "summary": "Cannot proceed: need database migration access from infra team."
})

await session.call_tool("spawnr_post_checkpoint", {
    "task_id": task_id,
    "type": "error",
    "reasoning": "Cannot proceed: need database migration access from infra team"
})
```

## Error handling

```python
result = envelope(await session.call_tool("spawnr_claim_task", {}))
if not result["ok"]:
    # Handle: no task to take (404) or a refusal such as 409 already_claimed
    print(f"Claim failed: {result}")
```

Each tool used here answers with one text block holding JSON, `{ok: true, data: {...}}`
or `{ok: false, error: {...}}`; `envelope()` (step 1) decodes it, so check `ok` before
reading `data`.
