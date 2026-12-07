# Step 9 enforcement: built in three commits

**Their words:**
Cover shell commands and edits to protected paths and show the count and level in the lesson file so a reader sees why it becomes a block. Test first, commit each piece when green. Then reset the test project so I can try it. Your shell can't push or run the trials, so leave this to me. Don't worry about that.

**What I did:**
They didn't answer my two open questions directly. I followed their earlier "don't rewrite those files" for 5.1, and changed 3.2 turn 4 the way I had proposed. Both are recorded in docs/decisions.md.
I asked for delete permission in the plugin folder so git could remove its own lock files, and removed the stale lock I had renamed earlier. The VM's git has no identity, so I committed with GIT_AUTHOR/COMMITTER set to the name and email of the earlier commits, without changing any git config.
For each piece I wrote tests first, saw them fail, implemented, ran solution/tests/run until green (323 passed, on the VM's bash 5, not 3.2), ran close-step check and reviewed the scan hits (all false positives), then committed with close-step:
- 7b22cfe: breaches counted in .say-once/state.tsv and in the lesson's frontmatter (breaches, and level: block plus escalated: at the second breach); warn reminds once, then denies with rule, reason and source; block denies from the first. Scenario 3.2 turn 4 now expects the run plus a reminder. design.md and decisions.md updated.
- b94d7d4: `path <path>` lessons, guarded on Write/Edit/MultiEdit/NotebookEdit and on shell segments that change the path (redirects, rm, mv, sed -i, tee, git checkout/restore, the last argument of cp...).
- b14c6a4: lib/adopt.sh reads CLAUDE.md, .claude/CLAUDE.md, CLAUDE.local.md, subfolder CLAUDE.md and .claude/rules at session start and takes in only clear command and path prohibitions, with source "<file> line N", and never writes to those files. Scenario 5.1 and the Adoption section of design.md rewritten to match.
`claude plugin validate` could not run in this shell (only `claude -p` is available here); hooks.json is unchanged.
I asked for access to nsit-lab/app with delete permission, and ran the README's reset there: checkout master, reset --hard origin/master, clean -fd, delete other branches. The session stashes in their Mac's TMPDIR are out of my reach. I didn't move ~/.claude/rules either.

**Files changed:** solution/lib/enforce.sh, solution/lib/adopt.sh, solution/lib/recall.sh, solution/lib/scope.sh, solution/lib/lesson.sh, solution/hooks/say-once, solution/tests/enforce.test.sh, solution/tests/adopt.test.sh, solution/tests/recall.test.sh, solution/tests/capture.test.sh, solution/tests/lib.test.sh, docs/design.md, docs/decisions.md, scenarios/3.2.trial, scenarios/5.1.trial; nsit-lab/app reset.

**Where it stands:** done on step/9-enforcement, not pushed or merged. Waiting for them to run the trials (6.1, 6.2, plus 3.2 and 5.1, which changed).
