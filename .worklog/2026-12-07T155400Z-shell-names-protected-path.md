# Shell commands that name a protected path

**Their words:**
One moment, I ran 1.1 on my Mac and 2 out of 3. In the failed try, the history.md lesson was saved right with Maria and the reason. But in session 2, Claude read history.md with head and said -n in the cell, so the rule never came up, and then wrote to it with Python 3 here doc, which the cell right check doesn't see. The two passing trees only passed because Claude happened to use edit. 2 fixes. Any cell command that names a protected path brings its rules up before it runs, the same as a read. And a cell command that names a protected path and runs an interpreter or a script that can write files like Python, Node, Perl, or Ruby counts as a write. Test first, commit, reset the test project, and I'll rerun 1.1.

**What I did:**
I read "cell" as "shell". I made a new branch step/11-shell-paths from main, since step 10 was already merged. I added shell checks to solution/tests/path.test.sh and saw 9 fail. In lib/recall.sh: a shell command naming a protected path as a whole path, without writing it, gets the rule by a deny once per session (not a breach); a command that names it and runs an interpreter or a script counts as a write and is denied and counted. A git restore of the file stays allowed. One old check in enforce.test.sh expected a first `cat History.md` to pass silently; I changed it to expect the rule once. 445 passed. Updated docs/design.md and docs/decisions.md. Committed 46a59db (it also took in the previous reply's work-log entry).
I reset nsit-lab/app with the README's commands.

**Files changed:** solution/lib/recall.sh, solution/tests/path.test.sh, solution/tests/enforce.test.sh, docs/design.md, docs/decisions.md; nsit-lab/app reset.

**Where it stands:** done on step/11-shell-paths, not merged or pushed; waiting for their 1.1 rerun. main and step-10 from the last reply still need their push.
