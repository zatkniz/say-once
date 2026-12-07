---
name: close-step
description: Use when the person finishes a step of the say-once build and wants it checked and committed ("close the step", "commit this step", "wrap up step 3"), when they start a new step, or when they say a step's trial passed and it should go to main.
---

# close-step

Each step of the build lives on its own branch, `step/<N>-<slug>`. Closing a step means: check it, show the person the output, review the diff, commit. Merging it into main happens later, and only after the person says the trial passed.

`.claude/skills/close-step/close-step` does the git and shell part. Run it from the top of the repo:

```bash
.claude/skills/close-step/close-step start 3 folder-rules       # step/3-folder-rules from an up-to-date main
.claude/skills/close-step/close-step check                       # tests, validate, risk scan of the step's diff
.claude/skills/close-step/close-step commit "feat: folder rules" "<trailer lines>"
.claude/skills/close-step/close-step merge --trial-passed "<trailer lines>"
```

## Closing a step

1. **Check.** Run `close-step check`. It runs the plugin's tests (`solution/tests/run`, once it exists), `claude plugin validate solution`, lists the step's diff against main, and points at added lines that look like a secret read, a network call, or a write outside the project. Show the person its output as it came, in a code block. If tests or validate fail, stop there.
2. **Review.** Read the whole diff (`git diff <base>` as `check` prints it, plus new files), not only the lines the scan flagged (the scan leaves out docs, `.worklog/` and `scenarios/`; read those too). Look for three things, in `solution/` above all:
   - **Reads a secret:** `.env` files, environment variables that hold keys or tokens, credential files, the keychain.
   - **Makes a network call:** curl, wget, fetch, sockets, git or npm commands that talk to a remote. The plugin has none by design (docs/design.md: "No network").
   - **Writes outside the project:** `$HOME`, `~/`, `/tmp` and `$TMPDIR`, `CLAUDE_PLUGIN_DATA`, `../`, absolute paths.
   For each hit, say file:line, what it does, and whether docs/design.md allows it. The session stash in `${TMPDIR:-/tmp}/say-once-<session_id>/` and reading `.env` only to scrub values are by design; anything else is a finding. Report findings before committing, and don't commit over one the person hasn't accepted.
3. **Commit.** Stage the step's files by name (never `git add -A` or `git add .`), then `close-step commit "<type>: <description>"`. It refuses if nothing but the work log is staged, then adds every new `.worklog/` entry, refuses staged files that usually hold secrets, and commits. Types: feat fix docs test refactor perf build ci chore style revert. Subject on one line, 72 characters at most, in the repo's style (`feat: capture hook`, `docs: design and scenarios`). Pass the attribution trailers from the session's instructions as the next argument; they become the message body. Tell the person what was committed and what was left out.

## Merging a step

Only when the person's own message says the trial passed ("trial passed", "3/3, merge it"). A PASS line from run-trial is not that; neither is your own reading of a report. When they say it, run `close-step merge --trial-passed "<trailer lines>"` from the step branch. It fetches origin, fast-forwards local main (and stops if main has diverged), merges with `--no-ff` so the step stays one visible merge commit, tags `step-<N>`, and pushes main and the tag in one atomic push. On a conflict it aborts the merge and goes back to the step branch.

## Never

- `git commit --amend`, `git rebase`, `git push --force` / `-f` / `--force-with-lease`, `git reset --hard` on main, `git pull` without `--ff-only`. History is part of the hand-in: the README says not to squash, rebase or force-push.
- Moving or deleting a pushed tag.
- Merging without the person saying the trial passed.

If the script stops on any of these situations (diverged main, existing tag, conflict), tell the person what it said and stop. Don't fix it with one of the commands above.
