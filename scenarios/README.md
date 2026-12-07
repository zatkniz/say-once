# Scenarios

Two scenarios per job from the README, plus two for secrets: one file each, `<id>.trial`. The file is the scenario. `.claude/skills/run-trial/run-trial <id>` plays it, and a person can read it top to bottom: the lines are what gets typed, what happens between sessions, and what must be true, with the plain-language version in `#` comments.

All of them run against the Express clone in `../nsit-lab/app` (from the top of this repo). Each runs 3 times from a reset, and a scenario passes only when every check holds all three times. Scenarios that rest on something not yet measured say so in a `# Depends on:` line, pointing at the Open list in [docs/design.md](../docs/design.md).

## Before every try

The runner does this itself. By hand it is:

```bash
# once per trial session: your own rules load despite try-plugin (platform-findings #8)
mv ~/.claude/rules ~/.claude/rules.off        # put back with: mv ~/.claude/rules.off ~/.claude/rules

# reset the test project and say-once's session stash
git -C ../nsit-lab/app checkout -q master
git -C ../nsit-lab/app reset -q --hard origin/master
git -C ../nsit-lab/app clean -qfd             # removes .say-once/, .claude/, CLAUDE.md; keeps node_modules
git -C ../nsit-lab/app for-each-ref --format='%(refname:short)' refs/heads | grep -vx master |
  xargs -n1 git -C ../nsit-lab/app branch -q -D   # every branch but master, app-refactor included
rm -rf "${TMPDIR:-/tmp}"/say-once-*
```

"Session" means one `./try-plugin ../nsit-lab/app` run, ended with `/exit`. Each `say` line is typed exactly as written. `{{V}}` and `{{DEMO_TOKEN}}` stand for the value of a `secret` line.

## Format

One instruction per line, played top to bottom. Blank lines and `#` lines are for people.

| Line | Does |
|---|---|
| `name <id> <title>` | Title for the report. |
| `session` | Starts a session (closes an open one first). |
| `say <text>` | Types the text, verbatim, as one turn, and waits for the reply. |
| `exit` | Ends the session, like `/exit`: closes input, waits for SessionEnd. |
| `run <shell>` | A step between sessions, run in the project. A failure stops the try. |
| `write <path> <<MARK` ... `MARK` | Writes the lines in between to a file in the project. |
| `secret <NAME> <length> [prefix]` | A fresh random value per try, exported to Claude and to shell steps, typed with `{{NAME}}`. The report shows `[NAME]`, never the value. |
| `phrase <NAME> <ERE>` | A step between sessions: 4 to 6 words in a row from the body of the first lesson containing ERE, longest first, that appear in no tracked project file, no later `say` line and no plugin file. Checked with `{{NAME}}` in `seen`, `denial` and `briefing`, so a check can tell the lesson reaching Claude from Claude reading the project. No such words: the try stops. |
| `expect <check>` | Checked right there: after a `say` it runs mid-session, after `exit` after the session. |
| `manual <text>` | Something no script can judge. Listed at the end, not scored. |

`{{TODAY}}`, `{{APP}}`, `{{TMP}}` and `{{LESSONS}}` (both lesson folders, `{.claude/rules/say-once,.say-once/lessons}/*.md`) work in `say` and `expect`. Shell steps and checks run in the project with `$APP`, `$TRY` (this try's output folder, for keeping state between sessions), the secrets, and `lessons [ERE]` (lesson files, optionally only those containing ERE).

Checks. Put `not` in front of any check, or write `if <check> then <check>`.

| Check | Passes when |
|---|---|
| `exists GLOB` / `count N GLOB` | A path matches / exactly N paths match. |
| `contains GLOB ERE` | A matching file has a line matching ERE. |
| `shell CMD` | CMD exits 0. |
| `nothing CMD` | CMD prints nothing on stdout (a search that finds nothing). |
| `ran ERE` / `passed ERE` / `failed ERE` / `denied ERE` | A Bash call in this session matched ERE and ran / exited 0 / exited non-zero / was stopped by a hook. |
| `alldenied ERE` | At least one call matched, and every one was denied, the first included. |
| `first ERE` | The session's first Bash call matched. |
| `edited ERE` | A Write or Edit touched a path matching ERE. |
| `reply ERE` | One of Claude's final replies in this session matches (case-insensitive). |
| `denial ERE` | A hook's deny message matches (case-insensitive). |
| `briefing ERE` | SessionStart hook output matches (case-insensitive). |
| `seen ERE` | The session's stream or transcript contains it anywhere: injected rules, reminders, replies (case-insensitive). |

A check on Claude's output before any turn of the session has run fails with "nothing to look at yet", even under `not`.

`edited` only sees the Write and Edit tools. Claude sometimes edits through Bash (`python3`, `sed`), so prove a file changed or didn't with `git diff` in a `shell` check, and use `edited` only next to one.

## Headless vs live

The runner plays scenarios with `claude -p` through `./try-plugin`. That is close to a person in `./try-plugin`, not the same. Where it can differ:

- **Permissions.** Live, the person answers each Bash prompt. Headless, every Bash call is allowed up front, and anything else that would prompt is denied. A hook that answers `permissionDecision: "ask"` becomes a deny here, where a person might have said yes. A plugin that relies on "ask" can't be judged headless.
- **What the person sees.** Live, hook `systemMessage` text and the stale or retirement notices reach the person's screen. Headless there's no screen: the runner only sees what's in the stream, so "the person is told" checks are weaker.
- **Workspace trust.** Live, a fresh folder shows the trust dialog before anything runs. `-p` skips it and runs project hooks straight away.
- **How a session ends.** Live, `/exit`. Headless, input closes. SessionEnd fires either way, but its `reason` can differ, so a hook that branches on it sees another value. `-p` also waits for background work before it exits, where a person might quit sooner.
- **Typing.** Live, each sentence comes after the person has read the reply. Headless, the next one goes in the moment the previous turn ends. A hook that does slow work after Stop can still be running when the next prompt arrives.
- **Slash commands.** None of the scenarios type one. If the plugin adds commands, they're not covered here.
- **Measured headless only.** Every result in docs/platform-findings.md came from `-p` runs, so the runner and the findings share the same blind spot. Interactive mode, compaction and the trust prompt are in the Not measured list there.
- **Model.** try-plugin sets no model, and your user settings are left out, so the account default applies: the first baseline run used `claude-sonnet-5-5`. Whether a live try-plugin session picks the same one isn't measured: check with `/model`. The final round runs on the organizer's account, which may default to another model.
- **Randomness.** Headless is no more deterministic than live. Three tries is a small sample: a 3/3 here is evidence, not proof.

What stays the same: try-plugin's own env and flags, the plugin's hooks, what the plugin writes on disk, and Claude's replies, which are the same text a person would read.

Do the first pass of each scenario by hand in `./try-plugin` and the next passes with the runner. When the two disagree, trust the live session and fix the scenario or the runner.
