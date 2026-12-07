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
| `.say-once/lessons/<id>.md` | Lessons scoped to a command | Native rules can't scope to a command (#5); these must stay out of context until the command runs, so only the PreToolUse hook reads them. |
| `.say-once/INDEX.md` | One line per lesson: id, scope, level, status | Printed at session start (#3). Short by design. |
| `.say-once/log.md` | Append-only: every add, replace, end, adopt, stale flag, retirement proposal | History for the reviewer. Never loaded into context. |
| `.say-once/state.tsv` | Counters: id, breaches, uses, last used; `CLAUDE.md` hash | Kept out of lesson files: editing a loaded lesson re-injects it (#7), so a counter bump must not touch it. Numbers only. |
| `CLAUDE.md` | Its own content, minus adopted rules, plus one pointer line | See Adoption. |
| `${TMPDIR:-/tmp}/say-once-<session_id>/` | Session stash: your prompts, failed commands | Needed only within a session. Outside the project and outside `CLAUDE_PLUGIN_DATA` (which persists, #1). Scrubbed on write, deleted at SessionEnd, old ones swept at SessionStart. |

The pointer line: `Project memory is kept by say-once: .say-once/INDEX.md lists every lesson.`

## Lesson format

Flat `key: value` frontmatter so bash can parse it (#4); `paths` as a one-line comma string. The body is the only part that reaches context: the rule and why.

```markdown
---
paths: examples/**
id: examples-need-acceptance-test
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

- `scope`: `always`, `folder <path>` or `command <first token> [args]`.
- `level`: `note`, `warn`, `block`. `block` denies from the start; `warn` escalates (see Enforcement).
- `source`: `chat`, `failure` (a failed command that later worked), or `CLAUDE.md line N` for adopted rules.
- `who`, `reason`: what was said. For adopted rules `who: pre-existing` and, if the line gave none, `reason: not stated`. Never filled in by a model or a hook.
- `quote`: verbatim words of the person, after scrubbing. For adopted rules, the original line.
- `refs`: paths, scripts and commands the lesson names; the stale check tests these.
- `ends`: `never`, `date <YYYY-MM-DD>`, `tag <name>`, `merged <branch>`, `exists <path>`, `gone <path>`, `script <name>`.

## Capture: the model phrases, the hook writes

The session-start briefing tells the model: when the person corrects something or an agreement is made, end the final reply with this block, after the last tool call, quoting the person's words verbatim, typos included.

```
<say-once>
rule: ...
reason: ...
who: me | <name from the message>
quote: ...
scope: always | folder <path> | command <cmd>
ends: never | date ... | merged ...
level: note | warn | block
</say-once>
```

The Stop hook takes it from `last_assistant_message`, which is complete (#9); the transcript is not read for the final reply (#9). It writes only if:
1. the quote, normalised for case, whitespace and punctuation, is found in a prompt stashed this session;
2. `who` is `me` or a name that appears in that same prompt;
3. the scrubber ran without error.

**Second net.** UserPromptSubmit matches the prompt against cheap patterns (don't, never, always, from now on, instead, until, we agreed, `<Name> agreed`, use X not Y) and adds a one-turn reminder to emit the block. The capture instruction is repeated after compaction.

**Same subject replaces.** The subject key is `scope` (kind plus folder or command token). A new lesson with an existing key overwrites that file in place, which reaches a running session as a change reminder (#7), and the log keeps the old text. Subjects that can't be keyed this way are left to the model through the block.

## Recall: three channels

1. **Session start:** the index, plus lessons written or moved since the last start, printed in SessionStart stdout (#3). That covers new unscoped lessons, which don't load until next launch (#6).
2. **Folder:** native `paths:` loading on a matching Read, Write or Edit (#5). It arrives after the tool call (#7), so for Write to a new file in that folder, PreToolUse adds the folder lesson first.
3. **Command:** PreToolUse on Bash splits the command into segments on `;`, `&&`, `||` and `|`, outside quotes. It strips leading `VAR=value`, then matches the first token, so `npm` never matches `pnpm`. The model wraps commands in pipes and redirects (#10), so matching is per segment, never on the whole string.

**Expiry** is evaluated at session start and before each guard decision:
- **date:** `date`;
- **tag, merged branch:** `git`, if present; otherwise the condition counts as unknown and the lesson stays active;
- **exists, gone:** `test -e`;
- **script:** `package.json` through jq, or grep.

An ended lesson gets `status: ended`. That edit reaches a running session (#7).

**Stale** is a separate check at session start. Every `refs` entry that no longer exists flags the lesson in the index and the log and in the briefing. It runs on its own because a `paths:` lesson whose folder is gone silently never loads (#5).

## Adoption of existing instructions

It runs at every SessionStart, with no command. It skips the run if the `CLAUDE.md` hash in `state.tsv` is unchanged.

**What it reads:** the project's `CLAUDE.md`, `.claude/CLAUDE.md`, `CLAUDE.local.md`, subfolder `CLAUDE.md` files, and existing `.claude/rules/`. Never `~/.claude/` (#8).

**What happens to each line:**
- **Rules move.** A rule line leaves `CLAUDE.md` and becomes a lesson that quotes it byte for byte, with `source: CLAUDE.md line N`. Rules in a subfolder `CLAUDE.md` get `paths: <folder>/**`.
- **Facts stay:** commands, layout, imports (`@path`) and headings.
- **Rule or fact** is decided by a deterministic keyword test: always, never, don't, do not, must, only, prefer, avoid.

**Cleanup:**
- **Duplicates:** exact or normalised duplicates are merged into one lesson.
- **Dead commands:** an `npm run x` with no script `x`, or a path or binary that doesn't exist, is flagged.
- **Contradictions** can't be found in bash. Adopted rules are listed in the briefing, and the model is asked to name any pair that conflicts, through the block. Nothing is resolved without the person.

**Pointer line.** One pointer line is added once.

**First-session safety net.** Everything moved is also printed in that session's stdout (#3). Whether `CLAUDE.md` loads before or after the hook runs is not measured.

## Enforcement

**Escalation:**
- **Absolute rules:** `level: block` denies from the first attempt.
- **Everything else:** the first breach gets a reminder with the reason. After that, the call is denied with the reason and the alternative (#10).
- **Breaches count across sessions** in `state.tsv`.

**Deny format:** JSON `permissionDecision: "deny"`. The text is cleaner for the model than exit 2 (#10).

**Failure becomes a lesson:**
- **What counts:** PostToolUseFailure stashes the command and its `error`: exit code from line 1, `npm warn` noise stripped (#11). The next successful Bash call (PostToolUse) in the same turn with the same first token, but a different command, writes a `source: failure` lesson: failed command, first meaningful error line, working command.
- **What doesn't:** the same command failing and then passing is a code fix, not a lesson.

**Retirement:** uses are counted when a native lesson loads (`InstructionsLoaded`, #5) and when a hook injects one. A lesson unused for a set number of sessions (20 to start) is proposed for retirement in the briefing, never deleted automatically.

## Hooks

| Event | Does |
|---|---|
| SessionStart | Sweeps old stashes, adopts, checks expiry and staleness, prints briefing, index and new or moved lessons. Re-prints the capture instruction after compaction. |
| UserPromptSubmit | Stashes the scrubbed prompt. Pattern net, one-turn reminder. |
| PreToolUse `Bash` | Matches command lessons per segment: reminder, escalation, deny. |
| PreToolUse `Write\|Edit` | Folder lesson before a new file. Denies for `block`-level folder lessons. |
| PostToolUseFailure `Bash` | Stashes the scrubbed failure. |
| PostToolUse `Bash` | Pairs a success with a stashed failure and writes a failure lesson. |
| InstructionsLoaded | Counts uses of native lessons in `state.tsv`. |
| Stop | Verifies the block, scrubs it, writes or replaces the lesson, updates index and log. |
| SessionEnd | Deletes the session stash. |

**Interpreter:** `/bin/bash` 3.2 with sed, awk and grep, the only set guaranteed on the judges' machine (#4). Node exists here only because Claude Code came from npm. python3 can be an install-prompt stub, and jq is missing on many Linux machines (#4). JSON input is read with a small awk string extractor that handles escaped quotes, since commands arrive with them (#11). jq is used instead when `command -v jq` finds it. No `set -e`; blocking paths trap errors to `exit 0`.

**Scrubber:**
- **Key patterns:** `./check`'s key patterns.
- **`.env` values:** any value of 8 or more characters from the project's `.env` and `.env.*` files.
- **Where it applies:** every write, including stashes, the log and state. A write goes to a temp file, then `mv`, only after the scrub succeeds.

## Open (not measured, probe before building on it)

- **PreToolUse and UserPromptSubmit context.** Whether context from these reaches the model (#3). The reminder level, the second net and the folder lesson before Write all depend on it.
- **Load order.** Whether `CLAUDE.md` loads before or after SessionStart, and whether an edit to it triggers a change reminder.
- **Compaction.** What SessionStart `source` it gives, and whether the instruction is re-delivered.
- **Denies and failures.** Deny on Write/Edit. Whether a hook-denied call fires PostToolUseFailure, which would feed the failure learner its own denies.
- **Text between tool calls.** What `last_assistant_message` holds when the model wrote text between tool calls.
- **Deleting a loaded rule file.**
- **The person's screen.** Whether anything reaches it (`systemMessage`), for stale flags and retirement proposals.
- **Interactive mode, the trust prompt, hook timeouts, and marketplace install paths.**
- **Folder layout choice.** Splitting lessons across `.claude/rules/say-once/` and `.say-once/lessons/` is this design's choice, not one the person has confirmed.
