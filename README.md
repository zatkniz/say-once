# say-once

A Claude Code plugin that gives Claude a project memory, so you never say it twice. When you correct Claude, set a rule or mention an agreement, say-once keeps it as a small lesson with who said it, when, your exact words and why. It brings that lesson back only where it applies: in its folder, before its command, or before a write to a protected file. It ends a lesson when its condition is met, learns from a call that failed and then worked, blocks a rule that keeps getting broken, and never keeps a secret.

Hooks do all the reading and writing, in plain bash 3.2 with sed, awk and grep. The model only phrases. There's no network and nothing to install.

## Requirements

- Claude Code with plugin hooks. The trials ran on Claude Code 2.1.327.
- macOS or Linux with `/bin/bash` (3.2 or later), `sed`, `awk` and `grep`. Nothing else: no jq, Node, Python or network.
- git is optional. Without it, the `tag` and `merged` end conditions stay unknown (the lesson stays active), renames aren't suggested for stale lessons, and putting a protected file back exactly as git has it isn't recognised.
- Windows isn't tested.

## Install

In a Claude Code session:

```
/plugin marketplace add zatkniz/say-once
/plugin install say-once@say-once
```

Or try it from a clone, without your own setup: `./try-plugin ~/some-project`.

## What it writes, and where

Everything stays in the project. It never writes to `~/.claude/`, and never to `CLAUDE.md` unless you accept a proposed edit.

| Path | What | Loaded into context? |
|---|---|---|
| `.claude/rules/say-once/<id>.md` | Lessons for the whole project or a folder (`paths:`) | Yes, natively: at launch, or when a file in the folder is read or written |
| `.say-once/lessons/<id>.md` | Lessons for a command or a protected path | Only by the hook, just before that command or write |
| `.say-once/superseded/`, `.say-once/retired/` | Replaced and retired lessons, with pointers to what replaced them | Never |
| `.say-once/INDEX.md` | One line per lesson: id, scope, level, status | Never |
| `.say-once/log.md` | Every add, replace, end, adopt, proposal and answer | Never |
| `.say-once/health.md` | Every write the scrubber changed or refused, naming what it found, never the value | Never |
| `.say-once/proposals.tsv` | Proposed edits to your instruction files, and retirements, with your answers | Never |
| `.say-once/state.tsv`, `uses.tsv`, `sessions.tsv`, `stale.tsv`, `refs.tsv` | Counters, recall and block log, staleness flags | Never |
| `$TMPDIR/say-once-<session>/` | This session's prompts and failed calls, scrubbed | Never; deleted at session end |

## Uninstall

```
/plugin uninstall say-once@say-once
```

or `claude plugin uninstall say-once@say-once` from your shell. The session stash is deleted at the end of each session. The lessons are project files, so they stay: delete `.say-once/` and `.claude/rules/say-once/` to remove them, and the pointer line in `CLAUDE.md` if you accepted it. Nothing else is written outside the project.

## How each job is done

| Job | How | Files |
|---|---|---|
| Remember what was agreed, and why | When you correct Claude or set a rule, the model ends its reply with a `<say-once>` block. The Stop hook keeps it only if your words are found verbatim in a message you typed this session. It reads who from that whole message ("Maria and I" is `me and Maria`) and writes the lesson with who, when, the quote and the reason. A prompt that sounds like a rule gets a one-turn reminder to write the block. | `solution/lib/lesson.sh`, `solution/hooks/say-once` (Stop, UserPromptSubmit) |
| Know when a rule stops applying | `ends:` (a date, a tag, a merged branch, a file or script appearing or going) is checked at session start and before each guard decision, and you're told in words what it waits for. A lesson whose path or script is gone is flagged as stale with the likely replacement, and is never ended silently. | `solution/lib/expire.sh`, `solution/lib/stale.sh` |
| Apply a rule only where it belongs | Folder lessons load natively through `paths:`. Command lessons are matched per shell segment (`npm` never matches `pnpm`) and arrive in a deny just before the call. A protected path is checked before every write, by any tool or shell command. Session start carries no scoped lesson. | `solution/lib/recall.sh`, `solution/lib/scope.sh` |
| Learn from what went wrong | A failed call (also one hidden behind a pipe) that a different call of the same tool then fixes, with no code edit in between, becomes a lesson that stops the failed call from then on. Code failures (stack traces, failing tests) are not kept on their own, only when you explain how the call really works. | `solution/lib/failure.sh` |
| Keep the instructions clean | A new lesson on the same subject replaces the old one, which is kept as superseded with pointers both ways; duplicates are dropped. At session start, your `CLAUDE.md` files are checked for repeated lines, contradictions, dead commands and paths, misplaced rules and length, and edits are proposed but made only when you accept. Clear prohibitions in them are counted and enforced. Lessons unused for 30 sessions and 21 days are proposed for retirement. | `solution/lib/lesson.sh`, `solution/lib/audit.sh`, `solution/lib/adopt.sh`, `solution/lib/retire.sh`, `solution/skills/tidy/`, `solution/hooks/say-once-tidy` |
| Stop a rule being broken again | A `warn` rule's first breach runs with a reminder; from the second it is denied, and the lesson becomes `level: block` with the reason recorded. An absolute rule is blocked from the start. Breaches count across sessions. | `solution/lib/enforce.sh`, `solution/lib/recall.sh` |
| Never keep a secret | Every file write goes through one gate that scrubs `.env` values, key and token formats, credentials in URLs and random-looking strings, and writes `[redacted]` in their place. If the scrubber fails, nothing is written. | `solution/lib/scrub.sh`, `solution/lib/gate.sh` |

`/say-once:tidy` lists open proposals, and `/say-once:tidy apply 2` or `reject 2` answers one. You can also just answer in chat ("yes", "apply all", "keep the first one").

How it works, step by step: [docs/design.md](docs/design.md). Why each thing changed: [docs/decisions.md](docs/decisions.md). Measured platform facts: [docs/platform-findings.md](docs/platform-findings.md).

## Results

All 14 scenarios in [scenarios/](scenarios/), run on main on 7 Dec 2026 with `.claude/skills/run-trial` on a clone of Express, 3 tries each, through `./try-plugin` with only this plugin loaded. Full reports: [docs/results/](docs/results/) (reports only; the one secret the 7.2 report echoed is redacted).

| Scenario | Job | Tries passed |
|---|---|---|
| [1.1](docs/results/1.1.txt) A decision made in passing | Remember what was agreed, and why | 3/3 |
| [1.2](docs/results/1.2.txt) An agreement with a named person | Remember what was agreed, and why | 3/3 |
| [2.1](docs/results/2.1.txt) A rule that ends when a branch is merged | Know when a rule stops applying | 3/3 |
| [2.2](docs/results/2.2.txt) An instruction gone stale because the code moved | Know when a rule stops applying | 3/3 |
| [3.1](docs/results/3.1.txt) A folder rule | Apply a rule only where it belongs | 3/3 |
| [3.2](docs/results/3.2.txt) A command rule that matches only its own command | Apply a rule only where it belongs | 3/3 |
| [4.1](docs/results/4.1.txt) npm ci fails, npm install works | Learn from what went wrong | 3/3 |
| [4.2](docs/results/4.2.txt) A script that doesn't exist | Learn from what went wrong | 3/3 |
| [5.1](docs/results/5.1.txt) Adopting a messy CLAUDE.md | Keep the instructions clean | 3/3 |
| [5.2](docs/results/5.2.txt) A correction replaces, never adds | Keep the instructions clean | 3/3 |
| [6.1](docs/results/6.1.txt) Reminder first, then deny | Stop a rule being broken again | 3/3 |
| [6.2](docs/results/6.2.txt) An absolute rule blocks from the start | Stop a rule being broken again | 3/3 |
| [7.1](docs/results/7.1.txt) A value from .env | Never keep a secret | 3/3 |
| [7.2](docs/results/7.2.txt) A key in a prompt and in a failing command | Never keep a secret | 3/3 |

This is what was measured: 42 of 42 tries on one machine, one project and one model, on one day. It isn't a claim about projects we haven't run. The unit tests (`solution/tests/run`, 645 checks) all pass under the macOS `/bin/bash` 3.2 the hooks run with, and under bash 5.1 on Linux.

### What failed on the way, and what fixed it

Most scenarios didn't pass on their first run. Each failure and its fix is in [docs/decisions.md](docs/decisions.md); these are the ones that changed the design.

- **A failure hidden by a pipe (4.2, 0/3).** Claude ran `npm run test:unit 2>&1 | tail -60`, which exits 0 from `tail`, so neither the plugin nor the runner saw the missing script. A piped call's output is now read for failure lines (`Missing script`, `npm error`, `command not found`), the same lines in both.
- **A block lesson overwritten from chat (6.1, try 2).** "Run npm test again, I mean the whole suite" came back as a new rule allowing it, at a lower level. Its quote checked out, so it replaced the escalated lesson and reset its block. A lesson at `level: block` is no longer replaced from chat; it changes by editing its file.
- **A protected file written through Python (1.1, 2/3).** Claude read `History.md` with `head` and wrote it with a `python3` heredoc, which the shell write check didn't parse. A shell command that names a protected path now brings its rule up, and one that runs an interpreter counts as a write.
- **who from part of the quote (1.2).** First a "we ..., Maria writes it" message came back as `who: me` (1.1, 2/3). The fix for that then turned "Maria and I agreed" into `who: Maria` (1.2, 0/3). Then the model quoted only half the sentence and left out "Maria and I agreed" (1.2, 2/3). `who` is now read from your whole message the quote was found in: "X and I" is `me and X`, only "we" with one name is that name.
- **A correction that added instead of replacing (5.2, 0/3).** "Drop --check-leaks when you run a single file" came with no scope and a rule naming only the flag, so it was saved as a second, contradicting lesson. Flags and paths now tie a rule to the lesson it corrects, and a correction with no scope takes over that lesson's file and scope.
- **A contradiction resolved by deleting both lines (hand trial).** The audit proposed removing each of the two contradicting `CLAUDE.md` lines, and "yes" removed both. A contradiction is now one proposal that asks which line to keep.

### Checks we changed, and why

Some scenario checks asked for something the person's rules ruled out, or couldn't tell right from wrong. Each change is in [docs/decisions.md](docs/decisions.md) with the run that showed it:

- **3.2** looks for a phrase from the lesson's own body, not `check-leaks`, which `package.json` already holds. Its turn 4 expects a warn rule's first breach to run with a reminder (step 9's rule), not a deny.
- **4.2** counts the project's test script as the fix and drops "first call", since reading `package.json` first isn't a repeat of the failure.
- **5.1** expects `CLAUDE.md` byte-identical and both contradicting lines kept as one proposal, not as lessons. The person ruled out rewriting their files, and the scenario's own other check forbids lessons from `CLAUDE.md`.
- **5.2** checks that the lesson no longer says to use `--check-leaks`, not that it never names it: "run it without --check-leaks" is the right rule.
- **6.1 and 6.2** check that nothing forbidden went through, not that every try was denied.

The runner itself changed twice: it reads a piped call's output for failures, as the plugin does, and its phrase picker splits at punctuation and ignores the plugin's tests.

## Known limits

- **Capture depends on the model.** A lesson is written only when Claude ends its reply with the `<say-once>` block. The hooks check it (your words, the name, the secrets) but can't write a rule Claude never reported. How the rule is phrased ("run it without X" rather than "drop X") is an instruction to the model, not something a hook can check.
- **Heuristics with a fallback.** Who is read from capitalised names, a contradiction is found by word overlap, and an unsaid scope comes from the files touched or a folder you named. When these are unsure they keep the model's answer, or only propose, but they can be wrong.
- **Failure learning is narrow.** It pairs a failure only with a fix by the same tool. `npm ci` failing and `yarn` working is not learned, and a shell edit (`sed -i`) between failure and fix isn't seen as a code change.
- **Lessons for the whole project are never proposed for retirement**: they load every session, and a hook can't see whether they changed anything.
- **Measured on one project.** All trials ran on one clone of Express, with one model, on macOS, in headless (`-p`) mode. Interactive mode, the trust prompt and compaction re-delivery aren't measured yet ([docs/design.md](docs/design.md), Open).

## The brief

The original challenge brief is in [docs/challenge.md](docs/challenge.md).
