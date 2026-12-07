# Path lessons: on read, deny first write, restore allowed

**Their words:**
I tried it by hand. Session 1 was right. It said back that the rule ends when the tag lib redesign exits. Session 2 failed. I asked for a comment at the top of lib/view.js. Claude read the file, edited, then a reminder came after the edit. It tried to undo its own change and the hook blocked the undo, so the file state changed. Three things. A path lesson should come up when the file is read. Before any edit, it is planned, like folder lessons do. On an edit, a first breach of one rule should be denied with the reason, not let through with a reminder, because a reminder after a write is too late, and a write that puts the file back exactly as it is in a Git must always be allowed. Test first, commit, then reset the test project so I can try again.

**What I did:**
I wrote solution/tests/path.test.sh and changed the folder first-breach check in enforce.test.sh to expect a deny; saw 9 fail. Then: PreToolUse now also matches Read, and a Read of a protected file brings its rule up as context once per session (not a breach). A first breach of a path lesson is denied with the reason, for edit tools and for shell writes; the second escalates to block as before. A Write or Edit whose result equals git's copy (index, else HEAD), and git checkout/restore of tracked files, are always allowed and not counted. 426 passed. Updated docs/design.md and docs/decisions.md. Committed 7691a81 (my first subject was 73 characters and close-step refused it).
I applied the first-breach deny to shell writes too, though they said "on an edit"; I said so in decisions.md and in my reply.
I reset nsit-lab/app with the README's commands; no extra tags found there.

**Files changed:** solution/hooks/hooks.json, solution/lib/enforce.sh, solution/lib/recall.sh, solution/tests/enforce.test.sh, solution/tests/path.test.sh, docs/design.md, docs/decisions.md; nsit-lab/app reset.

**Where it stands:** done on step/10-expiry, not pushed; waiting for their next hand trial.
