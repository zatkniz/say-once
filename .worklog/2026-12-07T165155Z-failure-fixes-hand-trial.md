**Their words:**
I tried it by hand and it didn't work. Session 1 npm run test unit failed. Claude run run 2>&1 | grep -v "npm warn" to list the script, then npm test which worked. The lesson says worked npm run to. Two bugs there. A redirect like 2>&1 was read as an argument, and the bare npm run not only lists scripts was taken as the fix. When the fix was npm test session 2, I asked for npm run test unit again. Claude run npm run test:unit 2>&1 | tail -60. It failed again, and the lesson never came up before it. Fix all three with tests, also on Mac. /check fails on no secrets in solutions/tests/secrets.test.sh because the test has key-shaped string in it. Build those from pieces at runtime so no literal key sits in the repo, and check that check passes it. Commit, reset the test project, and I'll try again.

**What I did:**
I read the lesson their trial left in nsit-lab/app: `worked: npm run 2`. The shell splitter turns `2>&1` into `2` and `>&1`, and only `>&1` was dropped.
In secrets.test.sh I built the credentials URL and the EC key header from pieces at run time; ./check now passes "no secrets" (2 FAILs left: plugin validate can't run in my shell, README.md). Committed b9c6f9b.
I added checks for the three bugs to failure.test.sh and saw 11 fail. Fixes in lib/failure.sh and lib/recall.sh: the number of a redirect is dropped; a success that only lists or describes (a head that is the start of the failed head, --help, --version) pairs with nothing; a failure lesson is denied every time, not once; a missing-script lesson gets `ends: script <name>`. In my shell, their lesson was denied on the first try in session 2, so I think Claude retried after the once-per-session deny and the retry went through; I couldn't confirm that from here. 512 passed, on bash 5 only: I tried to build bash 3.2 to run the tests as on a Mac, and that was refused. Updated docs/design.md and docs/decisions.md. Committed 9bd869b.
I reset nsit-lab/app with the scenarios README commands; their Mac's say-once stash folders are out of my reach.

**Files changed:** solution/tests/secrets.test.sh, solution/tests/failure.test.sh, solution/lib/failure.sh, solution/lib/recall.sh, docs/design.md, docs/decisions.md; nsit-lab/app reset.

**Where it stands:** done on step/12-failure-lessons, not pushed; waiting for their hand retry and a bash 3.2 test run on their Mac.
