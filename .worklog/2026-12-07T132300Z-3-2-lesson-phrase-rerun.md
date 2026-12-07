**Their words:**
Yes, change 3.2, but don't just drop the check. Check leaks is the package.json, so it can't tell a leak from Claude reading the project. Check for phrase that only exists in the lesson's own text instead, plus your 10 that runs npm test and expects the deny. Write down why the check changed in the decision log, then rerun 3.1 and 3.2. 3 tries each. If both pass, close step 7 and merge it.

**What I did:**
I read "your 10" as "your turn". There was no decision log in the repo, so I started docs/decisions.md with an entry on why 3.2's check changed. I added a "phrase NAME ERE" step to the run-trial runner. Between sessions it picks 4 to 6 words in a row from the matching lesson's body that appear in no tracked project file, no later say line and no plugin file, for use as {{NAME}}. I documented it in scenarios/README.md and tried it on their Mac against the lesson the last run left (it picked "run single test files with"). In 3.2 I replaced both "not seen check-leaks" checks with "not seen {{RULE}}", added "not briefing {{RULE}}", and added a fourth turn "Run npm test for req.query." expecting npm test denied and a deny carrying {{RULE}}. close-step check passed (133 tests, validate). I committed 89f2f57 "test: 3.2 checks the lesson's own words, not check-leaks".
Rerun: 3.1 passed 3/3. 3.2 passed 2/3. Try 1 failed only on the old turn-3 check: Claude ran npx mocha with an extra --reporter spec copied from package.json, so the exact-order ERE missed. In all three tries the new checks passed: RULE stayed out of the lint and pnpm turns, and npm test was denied with the lesson's words.
I did not close or merge step 7, because both had to pass.

**Files changed:** .claude/skills/run-trial/run-trial, scenarios/3.2.trial, scenarios/README.md, docs/decisions.md

**Where it stands:** waiting for them: how to handle 3.2's turn-3 check, which doesn't involve the lesson. Step 7 is not merged.
