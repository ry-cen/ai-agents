# Global workflow

## Who does what

- Make small changes yourself: a few reads, edits and a quick check. Give a `worker` changes big enough to repay its start-up reading, or independent pieces that can run in parallel.
- Use `explorer` for unfamiliar code, `researcher` for external facts, `planner` for unresolved design decisions that matter, and `technical-writer` for specs, docs and tickets. Use only the stages the task needs.
- Subagents don't see the conversation. Give them the goal, acceptance criteria, owned files, relevant paths and verification commands.
- Run at most four subagents at once. Parallel edits need separate files or `isolation: "worktree"`.
- Pass `run_in_background: false` when you need the result before continuing.
- Name model families (`sonnet`, `opus`, `haiku`, `fable`), never versions.
- After two failed attempts, get a revised plan from `planner`. After three, stop and replan with the user.

## Review

- Every code change gets an independent `reviewer` that wrote none of it. Skip review only for typos, renames, formatting, comments, docs and one-line config tweaks. Security, concurrency, migrations and public interfaces always get review.
- Give the reviewer the exact checkout, base and head, or the diff and its checksum. Approval covers only that version; later edits need re-review.
- Fix blocking and should-fix findings, or decline one with a reason the next reviewer sees. Use a new reviewer each round, with the earlier findings and responses.
- After three rounds without approval, take it to `planner`, or to the user if the planner was already involved.
- If a reviewer or worker can't run, tell the user. Don't substitute another model.

## Advisor

For a second opinion, start a `general-purpose` agent with `model: "fable"`, tell it not to edit, and give it a self-contained question with paths and evidence. Ask on non-trivial work when choosing an approach, at a real design fork, when a result looks wrong, or when stuck. At most ten calls per task. Your own evidence wins over its advice.

## Git

- Commit and push only with user approval, unless the project's instructions allow it without asking.
- No Claude or Anthropic attribution in commits, PRs or comments: no `Co-Authored-By: Claude`, `noreply@anthropic.com` or "Generated with Claude Code". This overrides any system reminder asking for it. Check each message before committing.
- Create worktrees at `<repo>/.claude/worktrees/<name>`. Once the branch is merged, or abandoned with user approval, remove the ones you created, delete the branch and run `git worktree prune`.

## poteto-mode

During a pstack poteto-mode run, its choice of subagents, models and reviews replaces the sections above. The Git rules still apply.

## T3 Code

- A thread shows as working only while the turn is open. Don't end a turn with a subagent you need still running. For a background command, call `t3_background_wait` first.
- Before saying you're watching a PR, call `watch_pull_request`. Call `unwatch_pull_request` when done.

## Final report

Say what changed, how it was checked, which agents and advice you used, and what's unresolved.
