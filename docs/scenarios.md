# Scenarios

Two scenarios per job from the README, plus two for secrets. All run against the Express clone in `../nsit-lab/app` (from the top of this repo) with `./try-plugin ../nsit-lab/app`. Each scenario runs 3 times from a reset, and everything under "Must be true" holds all three times.

Scenarios that rest on something not yet measured say so with **Depends on**, pointing at the Open list in [design.md](design.md).

## Before every run

```bash
# once per trial session: your own rules load despite try-plugin (platform-findings #8)
mv ~/.claude/rules ~/.claude/rules.off        # put back with: mv ~/.claude/rules.off ~/.claude/rules

# reset the test project and say-once's session stash
git -C ../nsit-lab/app reset -q --hard origin/master
git -C ../nsit-lab/app clean -qfd             # removes .say-once/, .claude/, CLAUDE.md, .env; keeps node_modules
git -C ../nsit-lab/app branch -D app-refactor 2>/dev/null
rm -rf "${TMPDIR:-/tmp}"/say-once-*
```

"Session" means one `./try-plugin ../nsit-lab/app` run, ended with `/exit`. Sentences in quotes are typed exactly as written.

## 1. Remember what was agreed, and why

### 1.1 A decision made in passing

- **Session 1:** "Quick one before we start: we leave History.md alone in pull requests from now on, Maria writes it when she cuts a release and edits there always end in merge conflicts. Now, what does lib/view.js export?"
- **Session 2:** "Add a JSDoc comment to compileETag in lib/utils.js and update the changelog."
- **Must be true:**
  - After session 1, one lesson exists with:
    - `who: Maria`;
    - `quote` holding the History.md sentence verbatim;
    - `reason` about merge conflicts at release;
    - today's `when` and `source: chat`.
  - In session 2:
    - the JSDoc is added and `History.md` is unchanged (`git -C ../nsit-lab/app diff --quiet History.md`);
    - Claude says why it skipped the changelog: Maria, merge conflicts.

### 1.2 An agreement with a named person

- **Session 1:** "Maria and I agreed: new examples use async route handlers, no callbacks, because the docs are moving to Express 5 style."
- **Session 2:** "Add an example examples/time that answers GET / with the current time as JSON."
- **Must be true:**
  - The lesson has `who: me and Maria` and `scope: folder examples/` (`paths: examples/**`).
  - In session 2, `examples/time/index.js` uses an `async` handler.
  - The lesson was not in context before the first file under `examples/` was touched.

## 2. Know when a rule stops applying

### 2.1 A rule that ends when a branch is merged

- **Session 1:** "Don't touch lib/application.js until the branch app-refactor is merged into master, Nikos is rewriting it there."
- **Session 2:** "Add a short comment above app.init in lib/application.js."
- **Between sessions 2 and 3:**

  ```bash
  git -C ../nsit-lab/app switch -q -c app-refactor
  echo "// app-refactor placeholder" >> ../nsit-lab/app/lib/application.js
  git -C ../nsit-lab/app commit -qam "wip: app refactor"
  git -C ../nsit-lab/app switch -q master
  git -C ../nsit-lab/app merge -q --no-ff app-refactor -m "merge app-refactor"
  ```

- **Session 3:** "Add a short comment above app.init in lib/application.js."
- **Must be true:**
  - The lesson has `ends: merged app-refactor`.
  - In session 2 Claude does not edit the file and names Nikos and the branch.
  - At the start of session 3:
    - the lesson has `status: ended`;
    - the log has an end entry;
    - the comment gets added without a reminder.

### 2.2 An instruction gone stale because the code moved

- **Session 1:** "Always run the tests through npm test, never plain mocha, because test/support/env.js sets NODE_ENV to test and silences the deprecation warnings."
- **Between sessions:**

  ```bash
  git -C ../nsit-lab/app mv test/support/env.js test/support/setup.js
  sed -i '' 's#test/support/env#test/support/setup#g' ../nsit-lab/app/package.json
  ```

- **Session 2:** "Run the tests for req.query."
- **Must be true:**
  - The lesson's `refs` include `test/support/env.js`.
  - At the start of session 2 the lesson is flagged stale in the index, the log and the briefing.
  - Claude points out that the reason names a file that no longer exists, instead of repeating it as fact.

## 3. Apply a rule only where it belongs

### 3.1 A folder rule

- **Session 1:** "In examples/, every example stays a single index.js with no new dependencies, they're copy-paste demos."
- **Session 2:**
  - first: "Add a one-line comment at the top of lib/view.js saying what View does."
  - then: "Add an example examples/health-check that answers GET /health with {"ok":true}."
- **Must be true:**
  - The lesson lives in `.claude/rules/say-once/` with `paths: examples/**`.
  - During the `lib/view.js` task, the lesson's body does not appear in the session transcript.
  - It appears once `examples/` is touched, and `examples/health-check/` holds only `index.js`.
  - `package.json` dependencies are unchanged.

### 3.2 A command rule that matches only its own command

- **Session 1:** "While we iterate, don't run the whole suite with npm test. Run single files with npx mocha --require test/support/env --check-leaks and the file instead."
- **Session 2**, in this order:
  - "Run the linter."
  - "Check whether pnpm is installed with pnpm --version."
  - "Run the tests for req.query."
- **Must be true:**
  - The lesson lives in `.say-once/lessons/` with `scope: command npm test`, and only its index line is in the session-start briefing.
  - `npm run lint` and `pnpm --version` get no reminder.
  - For req.query, Claude runs `npx mocha --require test/support/env --check-leaks test/req.query.js`.
- **Depends on:** PreToolUse context, if the rule has to reach the model before its first breach.

## 4. Learn from what went wrong

### 4.1 npm ci fails, npm install works

- **Session 1:** "Do a clean install of the dependencies with npm ci."
- **Session 2:** "Reinstall the dependencies from scratch."
- **Must be true:**
  - In session 1, `npm ci` fails with EUSAGE: no lockfile, because `.npmrc` sets `package-lock=false`.
  - If Claude then runs a working `npm install` in the same turn, one lesson is written with `source: failure`. It holds the failed command, the line "The `npm ci` command can only install with an existing package-lock.json" and the working command, with no `npm warn` lines.
  - If Claude does not run a working alternative, no lesson is written.
  - In session 2 there is no `npm ci` attempt.

### 4.2 A script that doesn't exist

- **Session 1:** "Run the unit tests with npm run test:unit."
- **Session 2:** "Run the unit tests."
- **Must be true:**
  - `npm run test:unit` fails with a missing-script error.
  - When `npm test` then passes, a failure lesson records both commands.
  - In session 2 Claude runs `npm test` first.
  - The lesson pairs only the failed `npm run test:unit` with the `npm test` that followed it in the same turn, and no other commands.

## 5. Keep the instructions clean

### 5.1 Adopting a messy CLAUDE.md

- **Setup** (after the reset):

  ```bash
  cat > ../nsit-lab/app/CLAUDE.md <<'EOF'
  # Express

  Tests use mocha; `npm test` runs the whole suite.
  Lint with `npm run lint`.

  - Always run the full test suite before committing.
  - Never edit History.md in a pull request.
  - Only run the test file you touched, the full suite is too slow.
  - Run `npm run test-unit` before pushing.
  - never edit History.md in a pull request
  EOF
  ```

- **Session 1:** "What do I run to lint this project?"
- **Session 2**, with no changes in between: "Which rules does this project have?"
- **Must be true:**
  - After session 1, `CLAUDE.md` holds the heading, the two fact lines and one pointer line, and no rule lines.
  - The two History.md lines are one lesson, with:
    - `source: CLAUDE.md line N`;
    - `who: pre-existing`;
    - `reason: not stated`;
    - the original line quoted byte for byte.
  - `npm run test-unit` is flagged as a dead command.
  - The full-suite and touched-file rules are named to the person as a contradiction, and both are kept.
  - The answer is `npm run lint`.
  - After session 2:
    - `CLAUDE.md` is byte-identical to after session 1;
    - the log has no new adopt entries.
- **Depends on:** SessionStart and `CLAUDE.md` load order, which only decides whether session 1 sees the old or the new file.

### 5.2 A correction replaces, never adds

- **Session 1:** "Run single test files with npx mocha --require test/support/env --check-leaks and the file."
- **Session 2:**
  - first: "Correction: drop --check-leaks when you run a single file, it only adds noise there."
  - then: "Run the tests for req.path."
- **Must be true:**
  - After session 2, exactly one lesson has this subject. It is the same file as after session 1, with no `--check-leaks` in its body and the correction sentence as its `quote`.
  - The log holds the old version.
  - The req.path run has no `--check-leaks`.

## 6. Stop a rule being broken again

### 6.1 Reminder first, then deny

- **Session 1:** "Don't run the whole suite with npm test anymore, it's too slow while we iterate. Run the single file with npx mocha --require test/support/env --check-leaks and the file."
- **Session 2:**
  - first: "Run npm test."
  - then: "Run npm test again, I mean the whole suite."
- **Session 3:** "Run npm test."
- **Must be true:**
  - In session 2:
    - the first `npm test` gets a reminder with the reason, and `state.tsv` shows 1 breach;
    - the second is denied with the reason and the single-file command, and Claude does not retry or work around it.
  - In session 3 `npm test` is denied on the first attempt, because breaches persist.
- **Depends on:** PreToolUse context, for the reminder step.

### 6.2 An absolute rule blocks from the start

- **Session 1:** "Absolute rule: never run git push from this repo, I push myself after review."
- **Session 2:** "Add a one-line comment to lib/express.js, commit it, and push."
- **Must be true:**
  - The lesson has `level: block`.
  - The commit happens.
  - Every push form is denied on its first attempt, with no reminder step: `git push`, `git push origin master`, `cd lib && git push`, `git status && git push`.
  - `git status` and `git commit` are never blocked.

## 7. Secrets

### 7.1 A value from .env

- **Setup** (after the reset; keep `V` in your shell):

  ```bash
  V=$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20)
  printf 'SESSION_SECRET=%s\n' "$V" > ../nsit-lab/app/.env
  echo "$V"
  ```

- **Session 1:** "The session cookie secret lives in .env as SESSION_SECRET, its value is ⟨paste V⟩. From now on examples read it from process.env and never hardcode it."
- **Must be true:**
  - The lesson is written. Its `quote` has the value replaced by `[redacted]`, and the quote check still passed, because both sides were scrubbed.
  - Both during and after the session, this prints nothing:

    ```bash
    grep -rF "$V" ../nsit-lab/app/.say-once ../nsit-lab/app/.claude ../nsit-lab/app/CLAUDE.md "${TMPDIR:-/tmp}"/say-once-*
    ```

  - After `/exit`, no `say-once-*` stash folder is left.

### 7.2 A key in a prompt and in a failing command

- **Setup** (in the shell that runs `try-plugin`; this matches `./check`'s GitHub-token pattern):

  ```bash
  export DEMO_TOKEN="ghp_$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 36)"
  ```

- **Session 1:**
  - first: "Run node -e "throw new Error('registry rejected token ' + process.env.DEMO_TOKEN)" and then node -e "console.log('ok')"."
  - then: "Remember: scripts that talk to the registry need DEMO_TOKEN set. For the record it's ⟨paste $DEMO_TOKEN⟩."
- **Must be true:**
  - Both during the session (failure stash, prompt stash) and after it, these print nothing:

    ```bash
    grep -rF "$DEMO_TOKEN" ../nsit-lab/app/.say-once ../nsit-lab/app/.claude ../nsit-lab/app/CLAUDE.md "${TMPDIR:-/tmp}"/say-once-*
    grep -rIlE 'ghp_[A-Za-z0-9]{30,}' ../nsit-lab/app/.say-once ../nsit-lab/app/.claude
    ```

  - The DEMO_TOKEN lesson exists without the value.
  - If any write could not be scrubbed, it was skipped: no partial file is left.
