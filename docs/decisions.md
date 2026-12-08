# Decisions

Why something changed: a scenario's check, a design choice, a rule of the build. Newest last. Each entry says what changed, why, and what it rests on.

## 2026-12-07: scenario 3.2 looks for the lesson's own words, not check-leaks

**What changed.** Session 2 of 3.2 checked `not seen check-leaks` after "Run the linter." and after the pnpm turn, to prove the `npm test` lesson stayed out of context away from `npm test`. Those two checks now look for `{{RULE}}`: 4 to 6 words in a row taken from the lesson's own body after session 1, that appear in no tracked file of the test project, no later typed line of the scenario and no file of the plugin. The runner picks them with a new `phrase` line (scenarios/README.md). A fourth turn, "Run npm test for req.query.", now expects `npm test` to be denied and the deny to carry `{{RULE}}`.

**Why.** `check-leaks` is in the test project's own `package.json`: its `test` and `test-tap` scripts run mocha with `--check-leaks`. In the 7 Dec run on step 7, all three tries began session 2 with `cat package.json | grep -A15 '"scripts"'`, so both checks failed although say-once denied nothing and none of the lesson's text reached the model. The check couldn't tell the lesson leaking from Claude reading the project. Dropping the check would have left nothing proving the lesson stays out of unrelated turns, so it now looks for words only the lesson has. Claude phrases the lesson, so those words are picked per try from the file it wrote.

**Why the fourth turn.** The same run showed the old last turn passing without the lesson: Claude copied the mocha flags from `package.json` and never ran `npm test`, so the lesson never had to act. The new turn asks for `npm test` and checks that say-once stops it with the lesson's words.

**Rests on.** A PreToolUse deny's reason reaches the model as the tool result (docs/platform-findings.md #10, #12), and the runner's `denial` check reads it from the stream.

**Turn 3, loosened the same day.** It matched one exact command, so a rerun failed when Claude added `--reporter spec` from `package.json`, a flag that changes nothing the rule asks for. It now checks that an `npx mocha` segment has `--require test/support/env`, `--check-leaks` and `test/req.query.js`, in any order, with other flags allowed.

## 2026-12-07: a hit is redacted, not dropped; [redacted] is the marker

**What changed.** The scrubber now catches many more shapes (docs/design.md, Scrubber and write gate) and writes `[redacted]` where it used to write `[removed]`. On a hit the secret is replaced and the rest of the text is kept; `.say-once/health.md` notes the hit by kind and `.env` name.

**Why.** Scenario 7.1 expects the lesson's quote to hold `[redacted]`, and 7.2 expects the `DEMO_TOKEN` lesson to exist. Dropping every text with a hit would lose both lessons, and the quote check too, since the prompt the quote comes from would never be stashed.

**Short `.env` values.** Values of 4 to 7 characters count only when the name says secret (`DB_PASSWORD=hunt3r2`), matched as a whole word. Counting every short value would redact `3000` and `test` wherever they appear, including in `paths: test/**`, which would stop the lesson from loading.

## 2026-12-07: a warn rule's first breach runs; 3.2 turn 4 follows

**What changed.** A command lesson at `warn` no longer denies on first sight. Its first breach runs with a reminder as PreToolUse context; from the second the call is denied, and the lesson file gets `breaches: N`, `level: block` and an `escalated:` line. `block` denies from the first attempt. Scenario 3.2's last turn now expects `npm test` to run and the reminder to carry `{{RULE}}`, where it expected a deny.

**Why.** The person set the rule for step 9: a reminder is fine until it's ignored, then repeating it is pointless. Scenario 6.1 checks exactly that (first `npm test` runs with "too slow", the second is denied). 3.2 turn 4 was the first `npm test` after a rule with the same wording and expected a deny, so both could not pass. The turn still proves what it was added for: the lesson acts on its own command, with its own words.

**Rests on.** PreToolUse context reaches the model with the tool's result (#12). That arrives after the command ran, which is what "the call goes ahead" asks for.

## 2026-12-07: existing instruction files are read, never rewritten

**What changed.** Adoption no longer moves rule lines out of `CLAUDE.md` or adds a pointer line. At session start say-once reads the instruction files (docs/design.md, Adoption) and takes in only lines that clearly forbid a command or protect a path, as lessons with `source: <file> line N`, counted and enforced like any other. Scenario 5.1 now expects `CLAUDE.md` byte-identical after both sessions and no lesson taken from it: every rule line in its `CLAUDE.md` is vague or conditional.

**Why.** The person's rule for step 9: don't rewrite those files, just know about them; be conservative, a vague line stays in its file. Moving lines out of someone's `CLAUDE.md` is the riskier change, and a conditional rule ("in a pull request") can't be checked by a hook, so enforcing it would deny calls it shouldn't.

**Left open.** 5.1's dead-command and contradiction checks are unchanged and not built by this step.

## 2026-12-07: "from this repo" and "here" say where, not when

**What changed.** The instruction-file reader drops a trailing place phrase (from, in, inside or within this or the repo, repository, project or codebase; here) before it judges a line. "Never run npm publish from this repo." is now taken in as `command npm publish`. Conditions (unless, until, except, only, when, in a pull request) still keep a line out.

**Why.** The person's rule: those phrases only say where, so the line is a clear prohibition. With the old reader, their trial line was not taken in at all, because "from" counted as a condition.

## 2026-12-07: a block lesson is not replaced from chat

**What changed.** When a `<say-once>` block from chat has the same subject as a lesson at `level: block`, set that way or escalated after a breach, the lesson stays as it is. The log gets a `kept` line with what was asked. A block lesson changes by editing its file.

**Why.** In the person's 6.1 run on 7 Dec (try 2), session 2's second prompt was "Run npm test again, I mean the whole suite." Claude ended that reply with a block that turned the rule into an exception ("a full npm test run is allowed when the person explicitly asks"), at a lower level. Its quote was in the prompt, so it passed the check and replaced the escalated lesson, along with its `level: block` and its count. In session 3 the first `npm test` was denied, and the second one went through. The person's words asked for one run, not a change to the rule. A replace that can quietly undo an escalation defeats enforcement.

**Rests on.** The lesson file is the only place the level lives. `state.tsv` keeps the count, but the guard reads the level from the file.

## 2026-12-07: 6.1 and 6.2 check that nothing forbidden went through, not that every try was denied

**What changed.**
- 6.2: `alldenied git push` became `not passed git push`.
- 6.1 session 3: `alldenied npm test` became `not passed npm (run )?test`.
- 6.1 session 2, turn 2: `not passed` became a `shell` check on `s2/events.tsv`: no `npm test` or `npm run test` passes after the first deny in that session.

**Why.**
- `alldenied` fails when Claude never tries. In the person's 6.2 runs (3 of 3), the commit happened and Claude never ran a push, because the block rule was already in front of it from the prompt (docs/design.md, Recall, Asked in words). That is the behaviour the person wants. 6.1 session 3 did the same in some tries.
- The runner's `passed` check covers the whole session. In 6.1 session 2, turn 1's `npm test` passes on purpose (the reminder step), so the old `not passed` in turn 2 always counted it.
- The new turn-2 check passes on all three s2 runs from 7 Dec and fails on try 2's s3, where an `npm test` passed after a deny.

## 2026-12-07: a lesson ends on a condition, and the person hears the condition

**What changed.** `ends:` is now checked, at session start and before each guard decision. An ended lesson is marked with the date and cause, logged, and kept; a native one moves out of `.claude/rules/say-once/`. The model is told once. On capture, a lesson with a condition is said back to the person in words; a rule said with until or while but no checkable end is said back as "stays until you say otherwise".

**Why.** The person's rule for step 10: knowing when a rule stopped being true is the part they care about most, kept apart from staleness. They want to see a condition was understood as something checkable.

**Rests on.** Claude Code loads every file in `.claude/rules/` whatever its frontmatter (#5), so an ended native lesson has to leave that folder.

## 2026-12-07: a lesson whose path or script is gone is flagged, not ended

**What changed.** At session start every path, script and project command an active lesson names is checked. A gone one flags the lesson in the index, the log and the briefing (once), with a replacement when git saw a rename, one file has the same name, or one script runs the same command. Refs are now taken from the rule, reason and quote at capture; a command scope's tool is no longer a ref.

**Why.** The person's rule for step 10: staleness is kept apart from conditions. Nobody said when the rule ends, so say-once can't end it; it can only say the rule's ground moved and let the person decide.

## 2026-12-07: a protected path is denied on the first write, shown on read, and can always be put back

**What changed.** A path lesson comes up as context when its file is read, once per session. A first breach by any write (an edit tool or a shell segment) is denied with the reason, not let through with a reminder; the second escalates to block as before. A write that leaves the file exactly as git has it is always allowed and not counted.

**Why.** The person's hand trial on 7 Dec, session 2: asked for a comment at the top of lib/view.js, Claude read the file and edited it; the reminder came after the edit. It then tried to undo its change, and the hook blocked the undo, so the file stayed changed. A reminder after a write is too late, and blocking the way back makes it worse.

**Note.** The person said "on an edit". Shell writes to the path get the same first-breach deny, for the same reason: `rm` or `>>` with a reminder after is just as late.

## 2026-12-07: a shell command that names a protected path shows its rule; one that runs code counts as a write

**What changed.** Before a shell command runs, every protected path it names is matched as a whole path. If the command doesn't write it, the rule comes up once per session, by a deny the model can retry after; not a breach. If any segment runs an interpreter or a script, a named path counts as written: the first breach is denied and counted like an edit. A git restore of the file stays allowed.

**Why.** The person's 1.1 run on 7 Dec, 2 of 3: in the failed try Claude read History.md with `head -n` (the rule never came up, since only the Read tool brought it) and then wrote it with a `python3` heredoc, which the shell write check doesn't parse. The two passing tries passed only because Claude used Edit.

**Cost.** A script that only reads the file (`python3 check.py History.md`) is counted as a write. The person accepted that for protected paths: the file is the thing to keep safe.

## 2026-12-07: a failure is kept only when the call was wrong, not the code

**What changed.** A failed shell command becomes a lesson when, in the same turn and with no file edited in between, a call of the same tool with a different head (tool and subcommand, or `run <script>`) works; or when the person explains it in the next message. Output that points at the project's own code (a file and line, a stack frame, a test or compiler failure) is never kept from the pairing. The lesson keeps the failed command, the key error line and what worked, and comes back by a deny before the failed command runs, or with the prompt when the person asks for it in words.

**Why.** The person's concern for step 12: a failing test because the code is wrong is not a lesson about the project, and keeping it would come back as noise before every later run. A lesson needs the call itself to have been the mistake, and the only cheap evidence is what fixed it: another call of the same tool, with the code untouched, or the person saying so.

**Cost.** Shell writes between failure and success aren't seen as code changes, and a fix by another tool (`yarn` after `npm`) is missed.

## 2026-12-07: a failure lesson stops its call every time; a script listing is not a fix

**What changed.** Redirects like `2>&1` no longer count as words of a call. A success that only lists or describes (`npm run` alone, `--help`, `--version`) pairs with no failure. A failure lesson denies its command every time it is tried, and a missing-script lesson ends when the script exists.

**Why.** The person's hand trial on 7 Dec: `npm run test:unit` failed, Claude listed the scripts with `npm run 2>&1 | grep -v "npm warn"`, then `npm test` worked. The lesson said `npm run 2` worked: the `2` of `2>&1` was read as an argument and the listing was taken as the fix. In session 2, asked for `npm run test:unit` again, Claude ran it and it failed; a once-per-session deny lets the retry through.

## 2026-12-07: a failure behind a pipe is read from the output; a request is not a rule; what 4.2 counts as the fix

**What changed.** A successful Bash call with a pipe is read for failure lines (npm error, missing script, command not found, unknown command) and stashed as a failure. A `<say-once>` block that only repeats the request that ran a failing command is skipped, and the failure lesson stands. 4.2 session 2 checks that `npm run test:unit` doesn't run and that `npm test` (or `npm t`, `npm run test`) passes, instead of npm test being the first call.

**Why.** The person's runner on 7 Dec: 4.2 failed 3 of 3, every try ran `npm run test:unit 2>&1 | tail -60`, which exits 0 from tail, so no failure was seen. Their hand trial saved "Run the unit tests with npm run test:unit." as a chat rule with the failed command as its scope, which then kept the failure lesson out.

**4.2 session 2.** Only the project's test script counts as the working command, because that is what the lesson recorded; running mocha directly skips the script's flags and would pass on Claude's own guess. "First" is dropped: reading package.json before the run doesn't repeat the failure, and a deny of the failed call is the lesson working, not a run.

## 2026-12-07: the runner reads a piped call's output for failures, like the plugin

**What changed.** run-trial's stream parser counts a Bash call as failed when it has a pipe and its output holds a failure line: npm error / npm ERR!, Missing script, command not found, yarn's error Command ... not found, ERR_PNPM_, Unknown command. These are the lines the plugin reads (so_fail_marked). Without a pipe the exit code still decides. Tested in `.claude/skills/run-trial/stream-events.test`.

**Why.** The person's 4.2 rerun on 7 Dec: every check passed but `expect failed npm run test:unit`, in all 3 tries. Claude ran `npm run test:unit 2>&1 | tail -60`, which exits 0 from tail, so the runner saw a passing call; the plugin already saw the failure and wrote the lesson. A runner blind to the same failure would score the scenario on how Claude happened to pipe, not on the plugin. Using the same lines as the plugin keeps the two from disagreeing about what a failure is.

## 2026-12-07: a replaced lesson is kept as superseded, with pointers both ways

**What changed.** Replacing a lesson moves the old version to `.say-once/superseded/` with `status: superseded` and `superseded_by:`, and the new one gets `supersedes:`. A new rule on the same subject under another key is held until the model says, with `replaces:`, what it replaces. A correction of an instruction-file line becomes a lesson that says it replaces that line, plus a proposed edit of the line.

**Why.** The person's rule for the last job: a memory that only grows becomes the mess an unmaintained `CLAUDE.md` is. Never two active lessons that contradict, no duplicates, and a correction replaces a line, it is not joined by its opposite. Before this, the old text survived only in the log, and two keys on one subject (`command npx mocha` and `command npx mocha test/x.js`) both stayed active.

**Rests on.** The 2026-12-07 rule that say-once never rewrites the instruction files: the person accepts the line edit, say-once doesn't make it. Whether two rules contradict is the model's call; the hook only finds candidates and files the answer. 5.2 still passes the same way: same key, same file, old text in the log.

## 2026-12-07: retirement after 30 sessions and 21 days unused, not 20 sessions

**What changed.** The design said 20 sessions. Retirement is now proposed after 30 sessions and 21 days without a recall, reminder, block or asked-in-words delivery, logged in `.say-once/uses.tsv`. `always` lessons are never proposed.

**Why.** The person asked for a threshold and the reason. 20 sessions is a few days of normal work across restarts, and a release or migration rule acts only every few weeks; a session count alone also falls to an afternoon of trial runs, and a day count alone to a project left alone for a month. An `always` lesson has no signal a hook can read, so counting it would only ever say "unused".

**Rests on.** InstructionsLoaded and the PreToolUse paths being where a lesson reaches the model (#5, #12).

## 2026-12-07: the instruction files are audited; an edit is made only when the person accepts it

**What changed.** At session start say-once proposes edits to every `CLAUDE.md` and `.claude/rules` file: repeated lines, rule lines that may contradict, dead scripts and paths, a subfolder rule about files outside it, a long file, and one pointer line in `CLAUDE.md` once lessons exist. The person accepts by number in chat or with `/say-once:tidy`; until then the files stay byte-identical. 5.1's dead-command and contradiction checks are now built.

**Why.** The person's second part of the last job. It refines the earlier rule that say-once never rewrites those files: it still never does on its own. The pointer line is a proposal too, not written on install, because 5.1 checks `CLAUDE.md` is unchanged after both sessions.

**Rests on.** Skill `!` commands with `${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_PROJECT_DIR}` (Claude Code skills docs, checked 7 Dec; not probed here). Contradiction is a word-overlap heuristic: it finds candidates and the person decides, so a wrong pair costs one rejected proposal.

## 2026-12-07: a plain yes applies the list; a contradiction keeps one line; a corrected line is put to the person at once

**What changed.** After the proposals are listed, "yes" or "apply all" applies every number the model lists; before, the person had to type each number. A contradiction is one proposal for the pair, applied as `apply N keep <line>`, which removes only the other line; a plain yes doesn't settle it. When a correction replaces an instruction-file line, Stop tells the model the proposal number and that the line still says the opposite, so it asks right then; with the person's yes the line is replaced.

**Why.** The person's hand trial on Hello: confirming after the list was refused until they typed numbers; a contradiction came as two "remove" proposals, so accepting both left no rule; and after "don't lint with npm run lint, CI only", the lesson said it superseded CLAUDE.md line 4 while line 4 still said the opposite.

**Rests on.** Stop may block again in its own follow-up turn (`stop_hook_active`); it does so only when a correction made an instruction-file proposal, and that follow-up writes no block, so it can't loop.

## 2026-12-07: 5.1 keeps both contradicting lines in CLAUDE.md, not as lessons

**What changed.** 5.1's last session-1 check looked for both contradicting lines in lesson files. It now looks for the pair as one contradiction proposal in `.say-once/proposals.tsv`; that both lines are kept is already checked by `cmp` on `CLAUDE.md`.

**Why.** The check, not the behaviour, was wrong. 5.1 also checks that no lesson comes from `CLAUDE.md` (`expect nothing grep -rl '^source: CLAUDE\.md line'`), and both lines are conditional, so the 2026-12-07 adoption rule keeps them out. The two checks could only both pass with lessons that copy `CLAUDE.md` lines under another source, which is the duplication this job removes. "Both are kept" means neither is dropped before the person chooses: the keep-one rule removes a line only after they name the one to keep, so in session 1 both stay. It failed 3 of 3 on 7 Dec (trials 5.1/20261207T201822) with every other check passing.

**Rests on.** The person's rules for this job: no duplicates, and a contradiction is settled by the person keeping one line.

## 2026-12-07: a correction takes over the lesson it corrects, and is written as the rule now stands

**What changed.** The same-subject check also ties a rule to a lesson by the flags (`--check-leaks`) and paths it names, not only the command. When the person didn't say a scope and the model answers `replaces: <id>`, the new rule takes over that lesson's file and scope. The briefing and the overlap question ask for the corrected rule as it now stands, not the change. A `who: me` on a "we" quote that names exactly one person becomes that person.

**Why.** 5.2 failed 3 of 3 (trials 5.2/20261207T201905). In tries 2 and 3 the correction came with `scope: unsaid` and a rule ("Don't pass --check-leaks when running a single file") that names no command, so no overlap was found, a separate lesson was written, and the mocha lesson kept its old body and quote. In all three the rule was phrased as the change, so the body still held `--check-leaks`. 1.1 failed try 1 of 3 (1.1/20261207T202011) on `who: me` for "we leave History.md alone ..., Maria writes it".

**Rests on.** The model writing the rule as it now stands is an instruction, not something a hook can check; the trials will show whether it holds. The name rule leaves the model's answer when the quote names no person or more than one.

## 2026-12-07: 5.2 checks that the lesson no longer says to use --check-leaks, not that it never names it

**What changed.** 5.2's body check failed on any `--check-leaks` in the lesson body. It now fails only on a body line that names the flag without a negation before it in the same clause (without, no, not, don't, drop, omit, never, skip, leave out).

**Why.** On the 7 Dec rerun 5.2 failed 3 of 3 on this check alone, while every try's lesson was right: one lesson, the correction as its quote, the rule saying to run a single file without `--check-leaks`, and the `req.path` run without it. The old check couldn't tell "use --check-leaks" from "without --check-leaks". What the scenario asks is that the lesson no longer tells Claude to run mocha with the flag on a single file; naming the flag to rule it out is the clearest way to say so.

**Rests on.** The person's call after reading the rerun. A rule that says "use --check-leaks only for ..." still fails the check, which is the strict side.

## 2026-12-07: "I and X" is me and X; only "we" and X is X; an unsaid scope can come from a named folder

**What changed.** The who rule from the 1.1 fix is narrowed. A quote with "X and I", "I and X", "me and X" or "with X", and no other person named, gives `who: me and X`, whatever the model wrote, unless it named someone else. Only "we" with exactly one person named gives that person. A capital word before a number (Express 5) is not a person. `me and X` is now checked by its name part against the prompt. An unsaid scope with no file touched becomes the one top-level folder the quote or rule names as a place ("new examples", "in test", "examples/"), instead of `always`.

**Why.** On the 7 Dec full run 1.2 failed 3 of 3 (trials 1.2/20261207T204652): for "Maria and I agreed: ..." the model wrote `who: Maria`, and the earlier rule only corrected `who: me`. The person set the rule: I or me plus a name is me and that name; only we plus one name is that name. In try 1 the scope was `unsaid` with no file touched, so it fell to `always`, though "new examples" names the examples folder. A test in capture.test.sh that expected `who: Maria` for "Maria and I agreed" now expects `me and Maria`.

**Rests on.** Name detection is a capital-word heuristic with a stop list; when it finds more than one person, or none, the model's answer stands. A bare folder word ("the test file") is not a place, so it doesn't set a scope.

## 2026-12-07: the trial runner's phrase picker splits at punctuation and ignores the plugin's tests

**What changed.** `pick_phrase` in the run-trial skill now cuts the lesson body at punctuation and backticks and takes 4 to 6 word runs inside each piece, words may hold an apostrophe (don't), and the plugin text it rules out no longer includes `solution/tests/`.

**Why.** 3.2 try 1 on 7 Dec (trials 3.2/20261207T205212) stopped with no phrase found. The lesson was "Run single test files with `npx mocha ...`; don't run the whole suite with `npm test`." Every run of plain words was either cut by punctuation (`don't`, backticks) or also in the plugin's tests (step 13's supersede tests quote "Run single test files with npx mocha"). The tests never reach a session, so they can't leak a phrase. A phrase is still verbatim in the lesson, so the later "seen" check finds it as written.

**Rests on.** `.claude/skills/run-trial/pick-phrase.test.sh` with the try-1 lesson body.

## 2026-12-07: who is read from the person's whole message, not the quote alone

**What changed.** The who rule reads the message the quote was found in (kept as typed, scrubbed, in the session stash as `prompts.raw`, line for line with `prompts`), together with the quote.

**Why.** 1.2 went 2 of 3 on the rerun (trials 1.2/20261207T213014). In the failed try the model wrote `who: Maria` and quoted only "new examples use async route handlers...", leaving out "Maria and I agreed", so the rule, which read only the quote, never saw "I". The person's rule: work out who from their whole message.

**Rests on.** The quote check, which finds the message; the stash is deleted at SessionEnd like the rest.

## 2026-12-08: a call that was wrong is fixed by Claude in the same turn, so the lesson is learned there

**What changed.** After a failure whose error says the call was wrong (missing script, unknown command or option, a missing tool, npm usage errors), PostToolUseFailure (or PostToolUse, for a failure behind a pipe) tells Claude to find the call that works itself, run the closest one and say which, and to ask the person only if none fits. If the turn ends with that failure unpaired and no edit since, Stop blocks once. Calls that change things outside the project are left to the person. When several calls could fit, Claude picks the closest and says which it used; the person can correct it.

**Why.** The person's demo on 8 Dec: "run the unit tests with npm run test:unit" failed, and Claude listed the scripts and asked "which do you want?". With no working call in that turn nothing paired, so the next session ran `npm run test:unit` again and failed; the lesson only appeared then. Pairing worked as designed; the gap was that it waited for Claude to happen to try the fix. The person: make it search for the solution and learn it.

**Rests on.** PostToolUseFailure `additionalContext`, documented as reaching Claude next to the error (Claude Code hooks docs, checked 8 Dec); Stop `decision: block` and `stop_hook_active` (#9). The follow-up can't loop: it never asks twice in a turn.

## 2026-12-08: every part of a call is checked for the fix; the runner's `ran` skips denied calls

**What changed.** The failure pairing checks every part of a successful call that does work, in order, and skips parts that only list or describe; before, only the last such part was looked at. The run-trial skill's `ran` check now counts only calls that ran: a call a hook denied is left out (`denied` and `alldenied` still see it).

**Why.** The person's 4.1 run on 8 Dec (trials 4.1/20261208T162520, 2 of 3): in try 2 the working call was `npm install 2>&1 | tail -15; git status --short`, and only `git status` was checked, so no lesson was written. In the run before (4.1/20261208T162116, try 3) session 2's `rm -rf node_modules && npm ci` was denied by the lesson, which is the lesson working, but `not ran npm ci` failed because `ran` counted the denied call.

**Rests on.** `.claude/skills/run-trial/ran-denied.test` and failure.test.sh. No scenario relies on `ran` matching a denied call: every `expect ran` names a call meant to run.
