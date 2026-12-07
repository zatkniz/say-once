**Their words:**
What actually worries me is noise. Failing text because my code is wrong is not a lesson about the project. Think about how to tell those apart and write it into the design before implementing. Tests first, commit each piece when green, then reset the test project so I can try it. Your cell can't push or run the trials, so leave those to me.

**What I did:**
I read "cell" as my shell. I wrote the noise rules into docs/design.md (Failure becomes a lesson) and docs/decisions.md and committed them (bdf6f87). A failure is paired only when a different call of the same tool (different head: tool and subcommand, or run <script>) works in the same turn with no Write/Edit in between. Output that names a project file with a line number, a test failure or a compiler error is never paired; the same head working again drops the failure. The person explaining it in the next message is the other way in, and there their words decide.
I wrote solution/tests/failure.test.sh first and saw 29 checks fail. Then I added lib/failure.sh, the PostToolUseFailure and PostToolUse Bash hooks, the explain path in capture, and failure lessons in the asked-in-words channel. 499 passed (bash 5 in my shell; I couldn't run bash 3.2). I committed it as one piece (9f10427) because the test file covers all of it. ./check still reports 3 FAILs that this step didn't touch: plugin validate can't run here, README.md, and secrets.test.sh.
I asked for access to nsit-lab and for delete permission, which they granted. I reset nsit-lab/app with the scenarios README commands. I couldn't clear the say-once stash dirs in their Mac's TMPDIR from here.

**Files changed:** docs/design.md, docs/decisions.md, solution/lib/failure.sh (new), solution/hooks/say-once, solution/hooks/hooks.json, solution/lib/lesson.sh, solution/lib/enforce.sh, solution/tests/failure.test.sh (new); nsit-lab/app reset.

**Where it stands:** done on step/12-failure-lessons, not merged or pushed; waiting for them to run 4.1 and 4.2 and to push.
