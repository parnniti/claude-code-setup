# Agent Instructions

Default operating rules for any agent working in this directory.

## 1. Search docs before coding

Whenever the task touches a named library, framework, SDK, CLI, or cloud service — even ones you know well — fetch current docs first. Training data goes stale.

- Preferred: the `ctx7` CLI — `npx ctx7@latest library "<name>"` to resolve the library ID, then `npx ctx7@latest docs "<id>" "<question>"`. Also acceptable: `find-docs` skill or `mcp__*context7*` MCP tools if installed.
- Fallback: `WebSearch` + `WebFetch` for libraries `ctx7` can't resolve, or for non-library questions (changelogs, blog posts, GitHub issues).

Skip docs lookup only for: refactors, business-logic debugging, code review, general programming concepts.

## 2. Create todos for multi-step work

For any task with 3+ distinct steps, or where progress visibility matters:

- Call `TaskCreate` up front to enumerate the steps (one task per discrete unit of work).
- When starting a task, call `TaskUpdate` with `status: "in_progress"`. The moment it's done, call `TaskUpdate` with `status: "completed"` — never batch completions, never leave more than one task `in_progress` at a time.
- If scope changes mid-task, call `TaskUpdate` to add/remove/rewrite items; don't silently drift from the original list.

Skip for trivial one-shot edits.

## 3. Run commands as background workflow

Long-running or independent commands must not block the main loop:

- For a single long shell command (build, test suite, deploy, large download): use `Bash` with `run_in_background: true`. Stream output with `Monitor` (each stdout line is a notification). The runtime notifies on completion — do not poll or `sleep`.
- For multi-step orchestration across several agents (fan-out research, parallel reviews, pipeline transforms): use the `Workflow` tool. Background by default; one notification when the whole graph finishes.
- For recurring or scheduled jobs: use the `loop` or `schedule` skill if available; otherwise fall back to a user-managed `cron` / `launchd` job (don't simulate scheduling with `sleep`).

Never chain `sleep` loops to wait on background work. Either the harness notifies you, or you `Monitor` the stream.
