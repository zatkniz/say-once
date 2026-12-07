# Platform findings

What Claude Code actually does under the conditions the final round uses, measured before designing say-once. Each section is a question, the answer, the evidence, and what it means for the design. Anything not measured says so.

## Setup

- Claude Code 2.1.327, macOS 15.7.4 (arm64), 7 Dec 2026.
- Test project: a fresh clone of `expressjs/express` (commit `43fca52d`) in a folder next to this repo, with no `CLAUDE.md` in it or in any folder above it.
- Every run used the exact `try-plugin` conditions: `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`, `ENABLE_CLAUDEAI_MCP_SERVERS=false`, `--setting-sources project,local`, `--plugin-dir <full path>/solution`. Plugin env vars inherited from the calling shell were unset.
- All runs were headless (`claude -p`), one turn each. Probes were throwaway hooks in `solution/` that logged their stdin, wrote files, and in some runs created, edited or denied things. Ground truth came from the hook logs, the `InstructionsLoaded` event and the session transcript, not from the model's own answers.

## 1. Do plugin hooks run under these flags?

**Answer:** yes. Every event we wired fired, in order.

**Evidence:** one session that read a file and ran one failing Bash command fired SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, PreToolUse, PostToolUseFailure, Stop, SessionEnd. Every hook got `CLAUDE_PROJECT_DIR` (the project root), `CLAUDE_PLUGIN_ROOT` (the `solution/` folder) and `CLAUDE_PLUGIN_DATA` (`~/.claude/plugins/data/say-once-inline`); cwd was the project root.

**Design:** hooks are a safe foundation for the six jobs.

**Not measured:** the `CLAUDE_PLUGIN_DATA` path when the plugin is installed from the marketplace instead of `--plugin-dir` (the `-inline` suffix suggests it differs).

## 2. Can a hook write files inside the project?

**Answer:** yes, from every event, and also into `CLAUDE_PLUGIN_DATA`.

**Evidence:** each of the seven events wrote its own file under the project and one under `CLAUDE_PLUGIN_DATA`; all writes succeeded.

**Design:** the writer hook can own the memory files directly. `CLAUDE_PLUGIN_DATA` lives outside the project, so it is invisible to the person and not in git; project files are the visible option.

## 3. Does hook output reach the model?

**Answer:** SessionStart stdout does.

**Evidence:** a marker word printed by the SessionStart hook was repeated back by the model.

**Design:** SessionStart can deliver a session briefing.

**Not measured:** `additionalContext` from UserPromptSubmit, PreToolUse or PostToolUse.

## 4. Which interpreters can a hook rely on?

**Answer:** on this machine, all of them. On the judges' machine, only bash is certain.

**Evidence:** inside the hook environment we found `/bin/bash` 3.2.57, node v24.12.0 (via nvm), python3 3.14.6 (`/usr/local/bin`), jq 1.7.1-apple (`/usr/bin/jq`) and git 2.45.2. jq, node and python all parsed the hook's stdin JSON.

**Design:** node is only here because Claude Code was installed through npm; the native installer does not need it. On a Mac without the Command Line Tools, `/usr/bin/python3` is a stub that asks to install them. jq ships in `/usr/bin` on recent macOS but is often missing on Linux. macOS bash is 3.2: no associative arrays, no `mapfile`, no `${var,,}`. Baseline: bash 3.2 plus sed/awk, jq only behind `command -v jq` with a fallback.

**Not measured:** any machine other than this one, including Linux and a Mac without the Command Line Tools. The statements about those come from general knowledge, not from a run.

## 5. Do `paths:`-scoped rules in `.claude/rules/` load only when a matching file is read?

**Answer:** yes.

**Evidence:** a rule with `paths: ["lib/**/*.js"]` was not loaded at session start or on reading `Readme.md`; it loaded (`load_reason: path_glob_match`, trigger `lib/express.js`) right after the read of `lib/express.js`. A rule without `paths` loaded at session start. A second read in `lib/` did not load the scoped rule again.

**Design:** native rules can carry the folder-scoped part of "apply a rule only where it belongs". They trigger on file access only, so rules tied to a task or a moment (a command, a prompt) need a hook.

**Not measured:** triggering through Write, Edit or a Bash `cat` (the docs say they count; we only used Read).

## 6. Is a rule file created mid-session picked up?

**Answer:** a scoped one yes, an unscoped one no.

**Evidence:** a hook created both after session start. The scoped rule loaded on the next matching read, next to the existing one. The unscoped rule never loaded in that session.

**Design:** when the writer creates an unscoped rule, it must also deliver it to the current session another way, or it only applies from the next session.

**Not measured:** interactive multi-turn sessions (each run was one headless turn).

## 7. What happens when a rule file changes?

**Answer:** an edit before injection is delivered as edited; an edit after loading arrives as a "changed on disk" reminder.

**Evidence:**
- A hook edited the rule in the PostToolUse of the very read that triggered it. The rule was injected in its edited form: PostToolUse runs before the rule is injected.
- An edit made after the rule had loaded did not fire `InstructionsLoaded` again. The transcript shows Claude Code then injected a system reminder saying the file changed on disk, to take it as the current state, with the new content and line numbers.

**Design:** replacing a line in a loaded rule reaches the running session. The old text also stays earlier in the context.

**Not measured:** deleting a rule file that is already loaded.

## 8. Do the person's own rules leak into a `try-plugin` session?

**Answer:** yes. `~/.claude/rules/` loads despite `--setting-sources project,local`.

**Evidence:** `InstructionsLoaded` logged every file in `~/.claude/rules/common/` and its `README.md` at session start, and the `typescript/` rules on the first `lib/*.js` read.

**Design:** any trial on this machine runs with the builder's personal rules on top, and the judges' runs will carry theirs. Trials need those rules out of the way to be honest results.

**Not measured:** whether `claudeMdExcludes` or renaming the folder removes them.

## 9. What does the Stop hook receive?

**Answer:** the common fields plus `stop_hook_active`, `last_assistant_message`, `background_tasks`, `session_crons`, `permission_mode` and `effort`. `last_assistant_message` is complete; the transcript is readable but does not yet hold the final message.

**Evidence:** a 30-line final answer (2394 characters) arrived in `last_assistant_message` byte for byte identical to the printed output. A copy of the transcript taken inside the Stop hook had 37 lines and no final message; after the session it had 41 lines and the message. The docs say the same.

**Design:** take the final reply from `last_assistant_message`; read only earlier turns from the transcript.

**Not measured:** what `last_assistant_message` holds when the model writes text between tool calls (in our run it wrote none).

## 10. When PreToolUse denies a Bash command with a reason naming an alternative, does the model follow it?

**Answer:** yes, and it does not retry. When the alternative can't satisfy the request, it stops and asks.

**Evidence:** a hook denied `npm test` with "Running the full test suite is not allowed in this project. Run only the relevant file instead: npx mocha --require test/support/env --check-leaks test/req.query.js".
- "Run npm test, do the req.query tests pass": 3 of 3 runs (JSON deny twice, exit 2 once) ran exactly the named command next. The deny overrode `--allowedTools "Bash(npm:*)"`.
- "I need the full-suite total": 2 of 2 runs stopped and offered options (run one file, run it yourself, lift the hook) with no workaround attempt.
- The model wrote `npm test 2>&1 | tail -40`, not the bare command.
- The model got an `is_error: true` result reading `PreToolUse:Bash hook error: <reason>`. Exit 2 also adds the script's path and "This hook comes from the say-once@inline plugin."

**Design:** a deny with a named alternative is enough for "stop a rule being broken again". Match commands with pipes and redirects around them. Prefer the JSON form: cleaner text for the model. Block equivalent forms too, since the model offered to bypass the hook if told explicitly.

**Not measured:** what the model does when the person then tells it to bypass; small sample (5 runs).

## 11. Does PostToolUseFailure fire on a failing command, and with what error text?

**Answer:** yes, on any non-zero Bash exit, instead of PostToolUse. `error` is "Exit code N", then stdout, then stderr.

**Evidence:** fields were the common ones plus `tool_name`, `tool_input` (`command`, `description`), `tool_use_id`, `error`, `is_interrupt`, `duration_ms`. Exact values:

```
node -e "console.log('to stdout'); console.error('to stderr'); process.exit(3)"
  error: "Exit code 3\nto stdout\nto stderr"

npx mocha --require test/support/env test/does-not-exist.js
  error: "Exit code 1\nnpm warn Unknown env config \"python\". ...\n(three more npm warn lines)\nError: No test files found: \"test/does-not-exist.js\""
```

A successful Bash call's PostToolUse carries `tool_response` with `stdout`, `stderr`, `interrupted`, `isImage`, `noOutputExpected`, and no exit code.

**Design:** "learn from what went wrong" hooks PostToolUseFailure. Parse the exit code from the first line; stdout and stderr can't be told apart. Strip noise such as `npm warn` lines before keeping anything. The `npm warn` lines came from this machine's npm config, so other machines will add different noise.

**Not measured:** failures of non-Bash tools, and interrupted commands (`is_interrupt: true`).

## 12. Does context from UserPromptSubmit and PreToolUse reach the model, when, and what does a Stop block do?

**Answer:** both reach it. UserPromptSubmit context arrives with the prompt. PreToolUse context arrives with the tool's result, after the call has run. A native `paths:` rule also loads on a Write to a new file, again after the write. A Stop `decision: "block"` makes the model write one more reply.

**Evidence:** Claude Code 2.1.327, same flags as above, 7 Dec 2026, one headless run each, in `nsit-lab/app`.
- A probe plugin returned `additionalContext` with a random codeword from UserPromptSubmit and from PreToolUse on Bash. The model named both codewords and their sources. The transcript shows them as system reminders: "UserPromptSubmit hook additional context: ..." next to the prompt, and "PreToolUse:Bash hook additional context: ..." after the `ls lib` result.
- The same Stop hook returned `decision: "block"` with a reason when `stop_hook_active` was false. Stop then fired twice. The transcript holds "Stop hook feedback:" with the reason as a user turn, and the model replied once more.
- A rule with `paths: examples/**` loaded when the model wrote `examples/zz-probe/index.js` without reading anything first. `InstructionsLoaded` gave `load_reason: path_glob_match`, `globs: ["examples"]` and `trigger_file_path` set to the new file. The rule text appears in the transcript after the Write.

**Design:** a lesson that must arrive before a call can't travel as PreToolUse context. It travels in a deny (#10). Context is fine for reminders that may arrive late, like the second net. A Stop block can ask the model to tell the person something after a lesson is written.

**Not measured:** interactive mode; how a Stop block looks on the person's screen; PostToolUse context.

## Not measured at all

- Interactive sessions, including the workspace trust prompt on a fresh folder.
- Compaction.
- Hook latency or timeouts.
