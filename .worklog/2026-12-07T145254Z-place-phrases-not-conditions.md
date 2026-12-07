# Place phrases don't make a rule conditional

**Their words:**
"From this repo", "in this repo" and "here", only say where, not when. So that line is a clear prohibition and should be taken in. Conditions are things like unless, until, except, only, when. Those stay out. Test first, commit, then reset the test project with the same claude.md line so I can try it.

**What I did:**
I added tests to solution/tests/adopt.test.sh: lines with "from this repo", "in this repository" (followed by a reason), "here" and "in this project" are taken in; lines with unless, until, except, only and when stay out. I saw them fail.
In solution/lib/adopt.sh the line parser now drops a trailing place phrase before judging the line, both after a bare target and right after a backticked command. My first edit of the backticked case would have eaten the separator before the reason, so I rewrote that line before running the tests. 342 passed on the VM.
I updated docs/design.md (Adoption) and docs/decisions.md and committed 5595b7e with close-step.
I reset nsit-lab/app with the README's commands and wrote CLAUDE.md there with "Never run npm publish from this repo." (untracked).
They didn't answer whether "never" lines should be adopted at block, so the line is still taken in at warn.

**Files changed:** solution/lib/adopt.sh, solution/tests/adopt.test.sh, docs/design.md, docs/decisions.md; nsit-lab/app reset, nsit-lab/app/CLAUDE.md created.

**Where it stands:** done; waiting for them to run the trial.
