# say-once design

say-once learns a project while you work and brings a rule back where it belongs. Hooks do all the reading and writing; the model only phrases. Every claim tagged `(#n)` points at a measured result in [platform-findings.md](platform-findings.md). Anything that rests on something not measured is listed under Open.

## Principles

- **The unit is a lesson:** something the person corrected or agreed, or a failure that later worked. One small markdown file per lesson, readable without any tool, because a model reviews what we kept: why, where it came from, where it applies.
- **The model phrases, the hook writes.** Same input, same files: each scenario runs 3 times and must end the same.
- **Plain bash 3.2 + sed/awk/grep.** jq and git are used only when present. No network, no dependencies.
- **Hooks fail open for blocking, closed for writing.** A broken guard allows the call; a broken scrubber writes nothing.
- **Nothing that looks like a key, and no `.env` value, is ever written.**

## Where files live

| Path (in the project) | What | Why there |
|---|---|---|
| `.claude/rules/say-once/<id>.md` | Lessons scoped to a folder, or to always | Claude Code loads them natively: `paths:` lessons on a matching read (#5), unscoped ones at launch. Only `paths` is read from frontmatter and the frontmatter is stripped, so the metadata costs no context. |
| `.say-once/lessons/<id>.md` | Lessons scoped to a command or a protected path | Native rules can't scope to a command (#5); these must stay out of context until the command runs, so only the PreToolUse hook reads them. |
| `.say-once/INDEX.md` | One line per lesson: id, scope, level, status | For the person and the reviewer. Never printed at session start: a scoped lesson reaches context only where it applies, or the index becomes one long `CLAUDE.md`. |
| `.say-once/log.md` | Append-only: every add, replace, end, adopt, stale flag, retirement proposal | History for the reviewer. Never loaded into context. |
| `.say-once/health.md` | Append-only: every write the scrubber changed or refused, with what it found (".env value (SESSION_SECRET)", "GitHub token"), never the value | So the person can see a secret was caught without the secret being kept. Never loaded into context. |
| `.say-once/stale.tsv`, `refs.tsv` | Stale flags (id, ref, suggestion, date); script commands as first named | Kept out of lesson files for the same reason as `state.tsv`. Never loaded into context. |
| `.say-once/state.tsv` | Counters: id, breaches, uses, last used; `CLAUDE.md` hash | Kept out of lesson files: editing a loaded lesson re-injects it (#7), so a counter bump must not touch it. Numbers only. |
| `CLAUDE.md` | Written only by an edit the person accepted | See Adoption and Instruction file audit. |
| `.say-once/proposals.tsv` | Proposed edits and retirements, with their answer | So a finding is raised once. Never loaded into context. |
| `.say-once/superseded/`, `retired/` | Replaced and retired lessons, for the record | Outside both lesson folders, so nothing loads them. |
| `.say-once/uses.tsv`, `sessions.tsv` | Every recall, reminder and block; every session | For retirement. Never loaded into context. |
| `${TMPDIR:-/tmp}/say-once-<session_id>/` | Session stash: your prompts, failed commands | Needed only within a session. Outside the project and outside `CLAUDE_PLUGIN_DATA` (which persists, #1). Scrubbed on write, deleted at SessionEnd, old ones swept at SessionStart. |


## Lesson format

Flat `key: value` frontmatter so bash can parse it (#4); `paths` as a one-line comma string. The body is the only part that reaches context: the rule and why.

```markdown
---
paths: examples/**
id: folder-examples
scope: folder examples/
level: warn
who: me and Maria
when: 2026-12-07
quote: Maria and I agreed, every new example gets its own acceptance test with the same name
reason: CI runs test/acceptance, an example without a test rots unnoticed
source: chat
refs: examples/, test/acceptance/
ends: never
status: active
---

Every new example in `examples/<name>/` gets a matching `test/acceptance/<name>.js`.
Why: CI runs test/acceptance, an example without a test rots unnoticed.
```

- `scope`: `always`, `folder <path>`, `command <first token> [args]` or `path <file or folder>` (must not be changed).
- `id`, the file name: built from the scope, not phrased by the model, so no rule text leaks into a file name or the index: `folder-<path>`, `command-<words>`, and `always-<first 4 words of the rule>`, small words left out, 30 characters at most, so `Release notes go in History.md` is `always-release-notes-go-history`.
- `level`: `note`, `warn`, `block`. `block` denies from the start; `warn` escalates (see Enforcement).
- `source`: `chat`, `failure` (a failed command that later worked), or `<file> line N` for a rule taken in from an instruction file.
- `who`, `reason`: what was said. For adopted rules `who: pre-existing` and, if the line gave none, `reason: not stated`. Never filled in by a model or a hook.
- `quote`: verbatim words of the person, after scrubbing. For adopted rules, the original line.
- `refs`: paths, scripts and commands the lesson names; the stale check tests these.
- `ends`: `never`, `date <YYYY-MM-DD>`, `tag <name>`, `merged <branch>`, `exists <path>`, `gone <path>`, `script <name>`, `script-gone <name>`. `merged <branch> into <target>` keeps the target in `ends_into:`.

## Capture: the model phrases, the hook writes

The session-start briefing tells the model: when the person corrects something or an agreement is made, end the final reply with this block, after the last tool call, quoting the person's words verbatim, typos included, to the end of the sentence. Where the person typed a secret, the model writes `[redacted]` in its place and keeps quoting: on 7 Dec, a model asked to keep a Bearer header stopped the quote at the token, and the rest of the sentence was lost.

```
<say-once>
rule: ...
reason: ...
who: me | <name from the message>
quote: ...
scope: always | folder <path> | command <cmd> | unsaid
ends: never | date ... | merged ...
level: note | warn | block
</say-once>
```

**Unsaid scope.** The model writes `scope:` only when the person said where the rule applies, and `unsaid` otherwise. The Stop hook then infers it from the files read or edited in that turn (PostToolUse stashes them, UserPromptSubmit clears the list): their deepest common folder. When no file was touched, a top-level folder the quote or rule names as a place ("new examples", "in test", "examples/") is the scope, if exactly one; otherwise `always`. It then returns `decision: block` with the scope it picked, so the model tells the person in one more short line (#12).

The Stop hook takes it from `last_assistant_message`, which is complete (#9); the transcript is not read for the final reply (#9). It writes only if:
1. the quote, normalised for case, whitespace and punctuation, is found in a prompt stashed this session, with `[redacted]` standing for one or more words, and at least 8 characters of real words;
2. `who` is `me`, a name, or `me and <name>`, and the name appears in that same prompt. From the person's whole message that holds the quote, and the quote: "X and I", "I and X", "me and X" or "with X", with no other person named, is `me and X`; only "we" with exactly one person named is that person. UserPromptSubmit keeps the scrubbed message as typed next to the normalised stash for this. A capital word before a number is a product (Express 5), not a person;
3. the scrubber ran without error.

**Second net.** UserPromptSubmit matches the prompt against cheap patterns (don't, never, always, from now on, instead, until, we agreed, `<Name> agreed`, use X not Y) and adds a one-turn reminder to emit the block. The capture instruction is repeated after compaction.

**Same subject replaces, never adds.** The subject key is `scope` (kind plus folder or command token). A new lesson with an existing key takes over that file, which reaches a running session as a change reminder (#7). The old version moves to `.say-once/superseded/<id>-<date>.md` (`-2`, `-3` the same day) with `status: superseded`, `superseded: <date>` and `superseded_by: <id>`; the new lesson gets `supersedes: superseded/<id>-<date>.md`; the log keeps the old text. `.say-once/superseded/` is outside both lesson folders, so nothing loads it and no hook matches it.
- **Duplicate:** the same rule again (normalised) on the same key changes nothing and is logged.
- **Same subject, other key:** before writing, Stop looks for active lessons with another id and instruction-file lines that name the same subject: a command's tool and subcommand (`npx mocha`), a protected path, for an `always` or folder rule the commands it names, and for any rule the flags (`--check-leaks`) and paths it names. If any, nothing is written: Stop blocks and lists them, and the model sends the block again with `replaces: <id>`, `replaces: <file> line N` or `replaces: none`, deciding from what the person said. In that follow-up turn (`stop_hook_active`) Stop handles only blocks that carry `replaces:`, and never asks again, so it can't loop.
- **`replaces: <id>`:** the old lesson is superseded. When both live in the same folder, or the person didn't say a scope, the new rule takes over the old file, id and scope, so a subject keeps one file. The model is asked for the rule as it now stands, not the change.
- **`replaces: <file> line N`:** say-once still never writes the instruction file. The lesson gets `supersedes: <file> line N` and its body opens with `Replaces <file> line N: "<line>"`, so the model reads the override where the rule applies; an edit replacing that line with the new rule is proposed (Instruction file audit) and put to the person in the same turn, since the file still says the opposite; with their yes the line is replaced. Adoption no longer takes the line in.

## Recall: five channels

1. **Session start:** the capture instruction and a count of scoped lessons, printed in SessionStart stdout (#3). No scoped lesson, id or index line. `always` lessons load natively at launch (#5).
2. **Folder:** native `paths:` loading on a matching Read or Write (#5, #12), which arrives after the call. Before the first Write or Edit in that folder, if `InstructionsLoaded` hasn't reported the lesson loaded yet this session, PreToolUse denies the call once with the lesson. PreToolUse context would also arrive after the call (#12), so only a deny comes before it.
3. **Command:** PreToolUse on Bash splits the command into segments on `;`, `&&`, `||`, `|`, `&` and newlines, outside quotes. It strips leading `VAR=value`, then matches the scope's words as a prefix, so `npm` never matches `pnpm` and `npm test` never matches `npm run lint`. The model wraps commands in pipes and redirects (#10), so matching is per segment, never on the whole string. A `note` match is denied once per session with the lesson, before the command runs. `warn` and `block` follow Enforcement.
4. **Protected path:** a `path` lesson is checked before every Write, Edit, MultiEdit or NotebookEdit whose file is that path or inside it, and before every shell segment that changes it: a redirect target, the file arguments of rm, rmdir, unlink, touch, truncate, shred, chmod, chown, mv, mkdir, tee, sed/perl/ruby in place, git checkout/restore/rm/mv/apply/clean, dd `of=`, and the last argument of cp, install and ln. Reads (cat, grep, git diff, a cp from it) are not breaches. A shell command that names the path (as a whole path, `./` and the project prefix dropped) and doesn't write it brings the rule up before it runs, once per session, by a deny; it is not a breach. A shell command that names the path and runs code (python, node, perl, ruby, php, deno, bun, a shell running a script or `-c`, or a script file) counts as a write, since the code can write any file it names. A Read of the file brings the rule up once per session as context, so the model sees it before it plans an edit; that is not a breach. A first breach is denied, not reminded: a reminder reaches the model after the write (#12). A write that leaves the file exactly as git has it (index, else HEAD) is always allowed and not counted: a Write of that content, an Edit whose result is that content, `git checkout [HEAD] -- <file>`, `git restore <file>`. Without git there is no such exception.
5. **Asked in words:** UserPromptSubmit adds an active `block` command rule, or a failure lesson, to that turn's context when the prompt asks for its command in words: every word of the command except the tool (`publish` in `npm publish`, `push` and `force` in `git push --force`) starts a word of the prompt, and a one-word command appears itself. Only block rules and failure lessons, and the commands they name, so context stays small. It is not a breach and counts nothing.

**Expiry** is evaluated at session start and before each guard decision (`lib/expire.sh`):
- **date:** today is that date or later;
- **tag:** `git rev-parse refs/tags/<name>`;
- **merged:** `git merge-base --is-ancestor <branch> <ends_into or HEAD>`. A branch still on the target's first-parent line counts only if it moved since the lesson was written (`ends_base:`), so a fresh, empty branch isn't "merged";
- **exists, gone:** `test -e`;
- **script, script-gone:** the `scripts` block of `package.json`, read with awk.
Without git, or outside a repository, a git condition is unknown and the lesson stays active.

An ended lesson gets `status: ended` and `ended: <date>, <cause>`, and the log an `end` line. It stays on disk. A lesson in `.claude/rules/say-once/` moves to `.say-once/lessons/` when it ends, because Claude Code ignores `status:` and would keep loading it. The model is told once: in the next briefing, or, when it ends mid-session, with the first guard decision after it. A new rule on the same subject keeps the ended file as `<id>.ended-<date>.md`.

**Saying it back.** When a captured lesson has an `ends:` condition, the Stop hook asks the model to tell the person, in one line, the condition in words ("ends when the branch app-refactor is merged into master"). When the quote says until, while or for now and no checkable condition came with it, the model tells the person it stays until they say otherwise.

**Stale** is a separate check at session start (`lib/stale.sh`), after expiry: nobody set a condition, but the code moved. It never ends a lesson.
- **Refs.** At capture, `refs:` gets what the rule, reason and quote name that exists right then: paths and project commands (a word with a `/` or an extension), and package.json scripts named as `npm test`, `npm run x`, `yarn x` as `script:<name>`. Global tools (mocha, git) are not refs. A script's command is kept in `.say-once/refs.tsv` the first time it is named.
- **Check.** Every ref of every active lesson: a path with `test -e`, a script against `package.json`.
- **Replacement,** only when obvious: a rename git saw (staged, then committed), else a single file of the same name, else a single script that runs the same command. Otherwise no suggestion.
- **Flag.** `.say-once/stale.tsv` (id, ref, suggestion, date), the index (`stale: test/support/env.js gone, maybe test/support/setup.js`) and the log, once. The briefing names it once, in the session it is found, and tells the model not to repeat the reason as fact. Later, when the lesson is used, its text carries one note line. When the ref is back the flag clears with a `fresh` log line.

It runs on its own because a `paths:` lesson whose folder is gone silently never loads (#5).

## Adoption of existing instructions

It runs at every SessionStart, with no command, and skips the run when the instruction files' hash in `state.tsv` (row `#instructions`) is unchanged. It never writes to those files: Claude Code keeps loading them as they are, and say-once only knows about their clear rules, to count and enforce them.

**What it reads:** the project's `CLAUDE.md`, `.claude/CLAUDE.md`, `CLAUDE.local.md`, subfolder `CLAUDE.md` files, and `.claude/rules/` outside say-once's own folder. Never `~/.claude/` (#8).

**What it takes in:** only a line that clearly forbids a command or protects a path, and nothing else:
- a prohibition: never, don't, do not, must not;
- a verb: run, use, execute (command) or edit, modify, change, touch, delete (path);
- a target: a command in backticks, or a short bare command that starts with a known tool and ends the line; a path that exists, relative to the folder of a subfolder `CLAUDE.md`;
- after it, nothing, or a reason set off by `,` `;` `:` or a dash. A place that only says where (from this repo, in this project, here) may come first; a condition (unless, until, except, only, when, in a pull request) keeps the line out.

A vague or conditional line stays in its file, untouched and untaken: "Never edit History.md in a pull request", "never run `npm run bench` unless asked", "Only run the test file you touched".

**The lesson:** in `.say-once/lessons/`, `scope: command <words>` or `path <path>`, `who: pre-existing`, `source: <file> line N`, the line quoted byte for byte, `reason` from the line or `not stated`. `warn`, or `block` when the line says absolute or under no circumstances. A lesson from chat with the same id is never replaced. Two lines with the same target are one lesson; the first line wins.

**Changes:** a moved line keeps its lesson and count and gets its new line number. A line that is gone ends its lesson (`status: ended`, logged); the lesson and its count stay.

**Not done here:** duplicates, contradictions and dead commands in those files. The audit below proposes edits for them; adoption only takes rules in.

## Instruction file audit

At every SessionStart say-once reads the same files as adoption (`lib/audit.sh`) and proposes edits in `.say-once/proposals.tsv` (n, file, line, kind, old, new, status, date, note). It never edits a file on its own. A finding is proposed once (same file, kind and old text), whatever the answer, and named once in the briefing; with nothing new the briefing says nothing.
- **duplicate:** a line of 4 or more words that, normalised, repeats an earlier line in any of the files. Proposed: remove the later one.
- **contradict:** two rule lines in the same file (they start with always, never, don't, only, must, run, use, prefer, avoid, keep...) that share two or more content words and point opposite ways (one says only, never, don't, not, avoid, too slow; the other doesn't). One proposal for the pair: both stay until the person says which to keep, then only the other is removed (`apply N keep <line>`). A plain yes is not a choice, so it never removes both.
- **dead:** `npm run x`, `pnpm run x`, `yarn run x`, `npm test`, `npm start` where `package.json` has no such script. When one script has the same name without `-:_.`, the edit fixes the name; otherwise it removes the line.
- **deadpath:** a path in backticks (with a `/` or an extension) that exists neither next to the file nor from the project root.
- **misplaced:** a line in a subfolder's `CLAUDE.md` that names a path outside that folder. Proposed: move it to `CLAUDE.md`.
- **long:** a file over 200 lines or 25 rule lines. A note, no edit.
- **pointer:** once say-once holds a lesson and `CLAUDE.md` doesn't mention `.say-once/`, one line saying where the memory lives. Nothing is copied in.
- **replace:** a correction of an instruction-file line (Capture, `replaces: <file> line N`): the line with the new rule.

**Accepting.** In chat, the model ends its reply with `<say-once-tidy>apply N M ...</say-once-tidy>` (or `reject N`, or `apply N keep L` for a contradiction). Stop does each number only when the person's last message names it, or is a plain yes ("yes", "apply all") for an apply or a plain no for a reject, which covers every number the model lists; a no never applies. A contradiction also needs the person's choice of line. Stop then tells the model what changed. `/say-once:tidy [list | apply N [keep L] | reject N]` is the same as a shortcut (`skills/tidy`, `hooks/say-once-tidy`). The edit finds the line where it was or, if other edits moved it, by its text when that is unique; otherwise nothing is edited and the proposal is `stale`. An edit that the scrubber would change (the file holds something that looks like a secret) is refused, so a person's file is never rewritten other than as they asked.

## Enforcement

**Escalation** applies to rules that forbid an action: command lessons, and path lessons (a file or folder not to change), at `warn` or `block`. `note` lessons and folder lessons are recalled, not counted (Recall).
- **Absolute rules:** `level: block` denies from the first attempt.
- **Everything else:** for a command, the first breach runs, with a reminder as PreToolUse context that carries the rule and where it came from; it reaches the model with the result (#12). From the second breach the call is denied with the reason, the alternative (the lesson body) and the source. For a path, the first breach is denied too (Recall, Protected path); the second escalates the same way.
- **Breaches count across sessions**, in `state.tsv` (id, breaches, uses, last) and in the lesson's own frontmatter: `breaches: N`, and at the second breach `level: block` with `escalated: <date>, broken again after a reminder`, so a reader sees why it became a block. Those lessons live in `.say-once/lessons/`, which Claude Code never loads, so the edit reaches no context (#7).

**Deny format:** JSON `permissionDecision: "deny"`. The text is cleaner for the model than exit 2 (#10).

**Failure becomes a lesson.** A failed shell command is a lesson about the project only when the way it was called was wrong: the command, the script name, the tool. When the code it ran was wrong, the failure is about this turn's work, and keeping it would be noise that comes back before every later run. say-once can't read intent, so it keeps a failure only when what happened next shows the call was the problem.
- **Stashed:** PostToolUseFailure on Bash stashes the command, its exit code and its key error line, scrubbed. Only a real exit counts: `error` must start with `Exit code N` and `is_interrupt` must not be true, so a hook's own deny or an interrupted call never feeds the learner. The stash is per turn: UserPromptSubmit clears it. The last failure is also kept as `lastfail` for the next turn (see Explained).
- **Hidden by a pipe:** a pipe exits with its last command (`npm run x 2>&1 | tail -60` exits 0 from tail), and Claude pipes most commands. So a successful call with a pipe is also read for failure lines: `npm error` / `npm ERR!`, `Missing script`, `command not found`, yarn's `error Command ... not found`, `ERR_PNPM_`, `Unknown command`. Found, it is stashed as a failure, with the output as the error. Without a pipe the exit code is the call's own, and such text is just what it printed (a grep result).
- **Key error line:** from the output after line 1, drop blank lines, `npm warn` / `npm WARN` lines, and npm's bookkeeping lines (`code X`, `errno`, `syscall`, `path`, the complete-log pointer); strip a leading `npm error ` or `npm ERR! `; keep the first line left with 3 or more words, cut at 200 characters. `npm ci` without a lockfile gives ``The `npm ci` command can only install with an existing package-lock.json...``.
- **Code noise, never kept:** the output names a file of the project (outside `node_modules`) followed by `:<line>`, or holds a stack frame into the project, or a test or compiler failure marker (`AssertionError`, `N failing`, `Tests: ... failed`, `SyntaxError`, `TypeError`, `ReferenceError`, `error TS<n>`, a Python traceback). These say the code is wrong, not the call. The failure is not stashed.
- **The call's head:** the tool and its subcommand: words from the start of the segment up to the first flag, path (a `/` or a file extension) or `=` word, at most two after the tool, three when the second is `run`, `run-script` or `exec` (so the script name is kept). `npm ci --silent` is `npm ci`; `npm run test:unit -- -g x` is `npm run test:unit`; `git push origin main` is `git push`.
- **Fixed by a different call:** the next successful Bash call in the same turn with a part that has the same tool and a different head writes the lesson. Every part of the call that does work is checked in order, skipping parts that only list or describe, so the fix can sit anywhere in a longer call (`npm install 2>&1 | tail -15; git status --short`). The lesson is paired with the most recent stashed failure of that tool only. Every stashed failure of that tool is then dropped, so one fix makes one lesson.
- **Search the fix:** when the error says the call itself was wrong (missing script, unknown command or option, a tool that isn't there, npm's usage errors), the failure hook adds context next to the error: find the call that works yourself (list the scripts, check `--help`), run the closest one and say which, and ask the person only if none fits. A piped failure gets the same from PostToolUse. If the turn ends with that failure unpaired and no edit since, Stop blocks once and asks again; the follow-up turn never asks twice. Not for calls that change things outside the project (publish, push, deploy, release, rm, delete, destroy, drop, reset, migrate): the person decides those. So the lesson is learned in the turn the failure happened, not in the next session.
- **Listing is not fixing:** a success that only lists or describes changes nothing and pairs with nothing: a head that is the start of the failed head (`npm run` after `npm run test:unit`, which lists the scripts), or `-h`, `--help`, `help`, `--version`, `-v`, `-V` among its words. Redirects (`2>&1`, `> out.txt`, `2>/dev/null`) are never part of a call's words.
- **Not a lesson:**
  - a success with the same head as a failure: the same call with other arguments (`npm test -- -g other`) or again after a fix is narrowing or a code fix. That failure is dropped.
  - any Write, Edit, MultiEdit or NotebookEdit between the failure and the success: the code changed, so the later success can't be credited to the call. Every stashed failure is dropped.
  - a different tool succeeding (`npm ci` fails, `yarn` works) is not paired: too far from "the same kind" to be sure.
- **The lesson:** `.say-once/lessons/command-<head>.md`, `scope: command <head>`, `level: note`, `source: failure`, `who: none`, `quote:` empty, `failed:` the failed segment, `error:` the key error line, `worked:` the working segment. Body: ``Don't run `<head>` here: it failed with: <error>`` then ``Run `<working segment>` instead.`` A failure lesson replaces an older failure lesson on the same head; it never replaces a lesson from chat or from an instruction file.
- **A request is not a rule:** a `<say-once>` block whose scope is a command that failed this turn (or already has a failure lesson), and whose quote has no word of a rule or a correction (don't, never, instead, only, not, no, use, works, actually...), only repeats what the person asked for. It is skipped and logged; the failure lesson stands. The briefing also says a request to run something is not a rule.
- **Explained by the person:** when `lastfail` exists and the next prompt names its tool, UserPromptSubmit adds a one-turn reminder: the last command failed with that line; if the person's message says how it really works, record it with `scope: command <head>`. Stop verifies the quote as for any chat lesson. A block with `scope: command` whose tool matches `lastfail` is written with `source: failure`, `who` and `quote` from the person, and `failed:` and `error:` from the stash. The person's words are the judgment here, so the code-noise filter doesn't apply; a failure filtered as noise is still kept as `lastfail` for this.
- **Recall:** through the command channel, but every time, not once per session: the call already failed here and would fail the same way, so a retry after the deny is denied too. A missing-script failure (`npm run <x>` with `Missing script`) gets `ends: script <x>`, so the lesson ends when the project gets that script. The asked-in-words channel (5) also brings failure lessons, so a prompt that asks for the failed command in words gets the lesson before Claude's first call.
- **Cost:** a shell write (`sed -i`, a redirect) between failure and success isn't seen as a code change; only the edit tools are. A real lesson whose fix was another tool is missed.

**Retirement:** every recall, reminder, block and asked-in-words delivery of a lesson is one row in `.say-once/uses.tsv` (date, session, id, kind), and every session one row in `.say-once/sessions.tsv` (a compaction is the same session). At session start a lesson that has gone **30 sessions and 21 days** without a use (counted from when it was written, if never used) is proposed for retirement in `.say-once/proposals.tsv`, and named once in the briefing with its history: uses, last use, sessions and days since, source, breaches. It is never removed without the person, and a proposal they reject is not made again.
- **Why 30 and 21.** A folder or command lesson only acts when that work comes up, and some work comes up every few weeks (a release, a migration). With one to three sessions a day per project, 30 sessions is two to four weeks. Sessions alone can be burned in an afternoon of restarts and trial runs, and days alone would retire a lesson in a project nobody opened for a month, so both must pass.
- **Not proposed:** `always` lessons. They load every session and a hook can't see whether they changed anything; the instruction-file audit covers them instead.

## Hooks

| Event | Does |
|---|---|
| SessionStart | Sweeps old stashes, takes in clear rules from the instruction files, checks expiry and staleness, counts the session, proposes retirements and instruction-file edits, prints the briefing with no scoped lessons in it. Re-prints the capture instruction after compaction. |
| UserPromptSubmit | Stashes the scrubbed prompt, clears the turn's file list and failures. Reminds to record an explanation of the last failure. Pattern net, one-turn reminder (#12). |
| PreToolUse `Bash` | Matches command lessons per segment and denies with the lesson: once, or every time for `block`. |
| PreToolUse `Write\|Edit` | Denies the first write in a folder once with its lesson, unless it already loaded natively. |
| PostToolUse `Read\|Write\|Edit` | Stashes the touched file for scope inference. A write also drops the turn's stashed failures. |
| PostToolUseFailure `Bash` | Stashes a real failure and its key error line, unless it is code noise; keeps the last one for the next turn. |
| PostToolUse `Bash` | Pairs a success of the same tool and a different head with the last stashed failure and writes a failure lesson. |
| InstructionsLoaded | Marks a native lesson as delivered this session. Counts uses in `state.tsv`. |
| Stop | Applies or rejects a proposal the person answered (`<say-once-tidy>`). Verifies the block, scrubs it, infers an unsaid scope, writes or replaces the lesson, updates index and log, asks the model to tell the person an inferred scope. |
| SessionEnd | Deletes the session stash. |

**Interpreter:** `/bin/bash` 3.2 with sed, awk and grep, the only set guaranteed on the judges' machine (#4). Node exists here only because Claude Code came from npm. python3 can be an install-prompt stub, and jq is missing on many Linux machines (#4). JSON input is read with a small awk string extractor that handles escaped quotes, since commands arrive with them (#11). It is used even where jq exists, so every machine takes the same path. No `set -e`; blocking paths trap errors to `exit 0`.

**Scrubber and write gate:**
- **One gate.** `so_put` in `lib/gate.sh` is the only code that writes a file: lessons, the index, the log, the health log and every stash file. It scrubs the text, refuses a file name the scrubber would change, writes a temp file next to the target and `mv`s it in place. A hook killed mid-write removes its temp file. A test fails if any other code writes to the project or the stash.
- **What it removes:** every value from the project's `.env` and `.env.*` files (8 or more characters whatever the name; 4 to 7 when the name says secret, as a whole word), private key blocks across lines, the usual key and token formats, credentials in URLs, `NAME=value` when the name says secret, and runs of 24 or more characters that look random (upper, lower and digits, high entropy; hex, UUIDs and paths stay).
- **On a hit** the secret becomes `[redacted]` and the rest is kept, so a lesson about a secret survives without it. The health log names what was found.
- **`.env` values** are read inside the scrubber's awk and never leave it: no argument, variable, output or log line holds one. An unreadable `.env` fails the scrub, so nothing is written, and the health log says so.
- **Where it applies:** every write, including stashes, the log and state. Lesson ids are built from the scrubbed rule.

## Open (not measured, probe before building on it)

- **Load order.** Whether `CLAUDE.md` loads before or after SessionStart, and whether an edit to it triggers a change reminder.
- **Compaction.** What SessionStart `source` it gives, and whether the instruction is re-delivered.
- **Denies and failures.** Deny on Write/Edit. Whether a hook-denied call fires PostToolUseFailure, which would feed the failure learner its own denies.
- **Text between tool calls.** What `last_assistant_message` holds when the model wrote text between tool calls.
- **Deleting a loaded rule file.**
- **The person's screen.** Whether anything reaches it (`systemMessage`), for stale flags and retirement proposals.
- **Interactive mode, the trust prompt, hook timeouts, and marketplace install paths.**
- **Folder layout choice.** Splitting lessons across `.claude/rules/say-once/` and `.say-once/lessons/` is this design's choice, not one the person has confirmed.
