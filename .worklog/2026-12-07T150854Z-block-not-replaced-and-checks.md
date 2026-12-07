# A block lesson is not replaced from chat; 6.1 and 6.2 checks

**Their words:**
So I run 6.1, 6.2, 3.2, and 5.1 on my MacBook. 3 tries, it's 3.2 passes, 3 out of 3. 5.1 fails as expected. It needs the instruction check we haven't built. Leave it for now. 6.2 fails, 3 out of 3. Only on all denied git push. The commit happens and Claude never tries the push because the rule is already in front of it from the prompt. That's the behavior I want. So the check should be no push ever went through. Not every push was denied. 6.1 has 2 check problems of the same kind. In session 2, not passed. Also sees the turn 1 npm test that's supposed to pass, and in session 3 Claude sometimes refuses without trying, but it also has a real bug. In one try, session 3 had npm test denied, then the next npm test went through after the rule had already escalated the block. Fix the bug first with the test, then fix the checks, write why is the decision log and commit. I'll run the scenarios here.

**What I did:**
I asked for access to nsit-lab/trials and read their 6.1 run of 20261207T165754. Try 2 showed the cause: at the end of session 2, Claude's <say-once> block turned the rule into "a full npm test run is allowed when the person explicitly asks", its quote matched the prompt, and same-subject replace overwrote the escalated lesson, losing level: block and the count. In session 3 the first npm test was denied (shown as the note-level text) and the second passed.
I wrote a capture test that reproduces it and saw it fail. Then I made so_capture in solution/lib/lesson.sh keep any lesson at level block and log a "kept" line instead of replacing it. 344 tests pass on the VM.
In scenarios/6.2.trial, `alldenied git push` became `not passed git push`. In scenarios/6.1.trial, session 3's alldenied became `not passed npm (run )?test`, and session 2 turn 2's `not passed` became a shell check on s2/events.tsv: nothing matching npm (run )?test passes after the first deny. I ran that awk on the real events: it passes all three s2 runs and fails on try 2's s3 (the bug run).
I wrote both entries in docs/decisions.md and committed a57c455 with close-step. `claude plugin validate` still can't run in this shell. I didn't run the trials; they will.

**Files changed:** solution/lib/lesson.sh, solution/tests/capture.test.sh, scenarios/6.1.trial, scenarios/6.2.trial, docs/decisions.md.

**Where it stands:** done; waiting for them to rerun 6.1 and 6.2. 5.1 left as they asked.
