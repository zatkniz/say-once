# Step 10: expiry and staleness built

**Their words:**
One more on capture. When I say a rule with n until or a while, pull the condition out and show it back to me so I see it was understood as something checkable. Test first, commit each piece when green, then reset the test project so I can try it. Your cell can't push or run the trials, so leave those to me.

**What I did:**
I wrote solution/tests/expire.test.sh first and saw 16 checks fail, then built lib/expire.sh and wired it into capture, Stop, SessionStart and the guards. A lesson's ends: is checked at session start and before it is used; an ended lesson gets status: ended and an ended: line with date and cause, a log entry, and moves out of .claude/rules/say-once if it was native. The model is told once. On capture, Stop asks the model to say the condition back in words, or, for until/while with nothing checkable, that the rule stays until the person says otherwise. Committed cad4bca.
I wrote solution/tests/stale.test.sh first (15 failing), then built lib/stale.sh: refs taken from the rule, reason and quote at capture; a gone path or script flags the lesson in stale.tsv, the index, the log and the briefing once, with a replacement from a git rename, a unique same-name file or a script with the same command; the lesson's text carries a note when used later. Two of my test checks were wrong (one grepped the quote line, one used npx mocha against a command mocha scope) and I fixed the tests. 407 passed. Committed 517188d.
close-step check fails only on `claude plugin validate`, which this VM can't run. git here had no identity, so I passed theirs through GIT_AUTHOR/COMMITTER env for the commits, without changing config. I asked for delete permission in the plugin folder to clear lock files git left, and in nsit-lab/app for the reset.
I reset nsit-lab/app with the README's commands: master at origin/master, cleaned, only master left. I cleared the stash in this VM's /tmp only; the one in their Mac's $TMPDIR I can't reach.

**Files changed:** solution/lib/expire.sh, solution/lib/stale.sh, solution/lib/lesson.sh, solution/lib/recall.sh, solution/lib/enforce.sh, solution/hooks/say-once, solution/tests/expire.test.sh, solution/tests/stale.test.sh, docs/design.md, docs/decisions.md; nsit-lab/app reset.

**Where it stands:** done on step/10-expiry, not pushed; waiting for them to run 2.1 and 2.2.
