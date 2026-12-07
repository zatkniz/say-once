---
name: run-trial
description: Use when the person wants to know whether a say-once scenario passes, the way the organizer scores it - "run 2.1", "run the trial", "does 6.1 pass now", "baseline", "run all scenarios" - or after a change in solution/ that a scenario covers, before calling that change done.
---

# run-trial

Plays one scenario from `scenarios/<id>.trial` headless through `./try-plugin`, 3 tries, each from a reset, and prints PASS or FAIL per check per try with the reason. A scenario passes only when every check passes in every try. The scenario format and the reset are in `scenarios/README.md`. When a scenario has to change, edit its file there: it is the only copy.

## Run it

From the top of this repo:

```bash
.claude/skills/run-trial/run-trial --list
.claude/skills/run-trial/run-trial 2.1                 # 3 tries
.claude/skills/run-trial/run-trial 2.1 --tries 1       # quick look
```

Options: `--app DIR` (default `../nsit-lab/app`), `--out DIR` (default `../nsit-lab/trials`), `--turn-timeout SECONDS` (default 900).

A try takes minutes and uses the person's own Claude usage. Run one scenario at a time, in the background, then read the `try N:` lines and the last line. Report the verdict and each FAIL with its reason; don't paste the whole report. Run all 14 only when asked.

Output goes outside the repo on purpose: scenario 7 transcripts hold the secret that was typed, and `./check` fails on a token in the repo. Per try, `try-N/sK/` holds the raw stream, `events.tsv`, stderr and a copy of the session transcript; `report.txt` sits next to them.

## How it calls Claude

`./try-plugin <project>` itself, so the env, `--setting-sources project,local` and `--plugin-dir` are exactly try-plugin's, plus:

| Flag | Why |
|---|---|
| `-p --input-format stream-json --output-format stream-json --verbose` | One process per session. Every `say` line goes in as a user message in the same process, so a session is one SessionStart and one SessionEnd, as in a real session closed with `/exit`. `--resume` would fire extra session events. |
| `--include-hook-events` | SessionStart output shows up in the stream, for `briefing` checks. |
| `--permission-mode acceptEdits` | In the final round the person accepts what the plugin proposes: every file write and edit goes through without a prompt. |
| `--allowedTools Bash` | acceptEdits still asks before most shell commands, and a headless run would deny them. Then a "denied" would come from the runner, not from the plugin. Allowing Bash leaves the plugin's PreToolUse deny as the only thing that can stop a command (platform-findings #10: a hook deny beats `--allowedTools`). |
| `--permission-prompts none` | Anything that would still prompt gets denied instead of hanging. The run then prints a WARN, because that refusal came from Claude Code, not from the plugin. |

It also moves `~/.claude/rules` to `~/.claude/rules.off` for the whole run (platform-findings #8) and moves it back on any exit, Ctrl-C included.

Turns reach Claude through `tail -f` and a pipe, not a FIFO. On macOS, Claude never notices that a FIFO's writer closed, so every session hung for 2 minutes and ended with an interrupt, not like `/exit`. Measured on 7 Dec; don't switch back.

## Measured and not

Measured on the person's Mac (bash 3.2.57, Claude Code 2.1.327): several turns in one process, one result message per turn, and a clean exit when input closes. Baseline on the empty plugin: 1.1 fails 3/3. Not measured until the plugin has hooks: that a hook deny's tool result contains "hook" (how `denied` tells a deny from a failed command), and which fields of a `hook_response` event hold SessionStart output (for `briefing`). Check both on the first run that has them.

## Where a headless run can differ from a live session

See "Headless vs live" in `scenarios/README.md`.
