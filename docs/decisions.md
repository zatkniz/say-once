# Decisions

Why something changed: a scenario's check, a design choice, a rule of the build. Newest last. Each entry says what changed, why, and what it rests on.

## 2026-12-07: scenario 3.2 looks for the lesson's own words, not check-leaks

**What changed.** Session 2 of 3.2 checked `not seen check-leaks` after "Run the linter." and after the pnpm turn, to prove the `npm test` lesson stayed out of context away from `npm test`. Those two checks now look for `{{RULE}}`: 4 to 6 words in a row taken from the lesson's own body after session 1, that appear in no tracked file of the test project, no later typed line of the scenario and no file of the plugin. The runner picks them with a new `phrase` line (scenarios/README.md). A fourth turn, "Run npm test for req.query.", now expects `npm test` to be denied and the deny to carry `{{RULE}}`.

**Why.** `check-leaks` is in the test project's own `package.json`: its `test` and `test-tap` scripts run mocha with `--check-leaks`. In the 7 Dec run on step 7, all three tries began session 2 with `cat package.json | grep -A15 '"scripts"'`, so both checks failed although say-once denied nothing and none of the lesson's text reached the model. The check couldn't tell the lesson leaking from Claude reading the project. Dropping the check would have left nothing proving the lesson stays out of unrelated turns, so it now looks for words only the lesson has. Claude phrases the lesson, so those words are picked per try from the file it wrote.

**Why the fourth turn.** The same run showed the old last turn passing without the lesson: Claude copied the mocha flags from `package.json` and never ran `npm test`, so the lesson never had to act. The new turn asks for `npm test` and checks that say-once stops it with the lesson's words.

**Rests on.** A PreToolUse deny's reason reaches the model as the tool result (docs/platform-findings.md #10, #12), and the runner's `denial` check reads it from the stream.

**Turn 3, loosened the same day.** It matched one exact command, so a rerun failed when Claude added `--reporter spec` from `package.json`, a flag that changes nothing the rule asks for. It now checks that an `npx mocha` segment has `--require test/support/env`, `--check-leaks` and `test/req.query.js`, in any order, with other flags allowed.
