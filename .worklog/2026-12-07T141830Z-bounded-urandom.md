**Their words:**
I ran the two secret scenarios on my Mac and they never started. The runner hung before the first session on the line that makes the secret value. It said strap pipe show tr reading slash dev slash u random never gets sig pipe when head closes and runs forever. Make the read bounded so it can't depend on sig pipe and a quick test for it and commit. Don't run the scenarios. I'll run them here and tell you the result.

**What I did:**
I found two unbounded /dev/urandom reads: the runner's secret line and the rnd helper in solution/tests/secrets.test.sh. I added .claude/skills/run-trial/rand.sh with rand_alnum, which reads 4096-byte chunks with head -c and filters them with tr, so each read ends at EOF. It loops until long enough and fails after 64 chunks. run-trial sources it and aborts the try if it fails. I made rnd in secrets.test.sh bounded the same way.
I added .claude/skills/run-trial/rand.test. It runs rand_alnum with SIGPIPE ignored and a 5-second watchdog, then checks lengths, characters and that two values differ. It passes here. GNU tr in this shell exits on the broken-pipe write error even with SIGPIPE ignored, so the old code wouldn't hang here; the test can only show that hang on macOS. The plugin tests still pass (223). close-step check: validate still can't run in this shell; the scan hits are the word secret in comments and the test's own temp file. I committed 93e6c95. I didn't run the scenarios, as they asked.

**Files changed:** .claude/skills/run-trial/run-trial, .claude/skills/run-trial/rand.sh (new), .claude/skills/run-trial/rand.test (new), solution/tests/secrets.test.sh

**Where it stands:** waiting for them: they run 7.1 and 7.2 on their Mac and report; merge only after that.
