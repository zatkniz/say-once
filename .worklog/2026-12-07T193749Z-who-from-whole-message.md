**Their words:** I rerun 1.1 and it went 3 out of 3. 1.2, 2 out of 3. In the failed try, 1.2/20261207T213014 The model wrote who Maria and quoted only new examples are async route handlers, leaving out Maria, and I agreed. So your who fix, which reads the code never saw, and I work out who from my whole message that the code was found in, not from the code alone, with a test commit, and I rerun 1.2.

**What I did:** I took their description of the failed try as given and didn't open that report. I wrote a failing test: the message "Maria and I agreed: ..." with a short quote that leaves that part out and who: Maria should give who: me and Maria. Then UserPromptSubmit keeps the scrubbed message as typed in the stash (prompts.raw, line for line with prompts), and Stop reads who from the message the quote was found in, plus the quote, so a lowercase name in the message still works from the quote. I also reset the awk's per-line arrays and kept a name from counting twice. 645 tests pass under bash 5.1. I updated design.md and decisions.md and committed on step/14-who-and-phrases.

**Files changed:** solution/hooks/say-once, solution/lib/lesson.sh, solution/tests/capture.test.sh, docs/design.md, docs/decisions.md

**Where it stands:** waiting for them to rerun 1.2.
