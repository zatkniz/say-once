# Ended rule told to the person; stale demo on the test project

**Their words:**
Good. I tried it by hand. With a rule active, it held back on libview.js and checked the tag itself. After the tag existed, it edited the file and the lesson says ended with the date and the cause. One small thing, it didn't tell me the rule had ended. It just did the edit. One line saying so would have helped. Now the stale case. Set up a lesson that names a package script, then rename that script in the test project and tell me what the next session starts reports. Commit the small fix, reset the test project, and leave the scenario runs to me.

**What I did:**
I added two checks to solution/tests/expire.test.sh (mid-session and session-start notes ask the model to tell the person) and saw them fail, then added that line to the ended-lesson note in lib/expire.sh. 428 passed. Committed 940372d.
In nsit-lab/app I ran the hook by hand as two sessions: session 1 saved a git commit lesson whose rule names npm run lint (refs: script:lint); I renamed the lint script to lint:check in package.json; session 2's start flagged it stale with lint:check as the replacement, in the briefing, the index and the log, and a later git commit carried the note. Their own hand-trial lesson (lib/view.js, ended) was still in the project and showed in the index as ended.
I reset nsit-lab/app with the README's commands and also deleted the lad-redesign tag their trial created, since the reset keeps tags.

**Files changed:** solution/lib/expire.sh, solution/tests/expire.test.sh; nsit-lab/app reset, tag lad-redesign deleted.

**Where it stands:** done, not pushed; scenario runs left to them.
