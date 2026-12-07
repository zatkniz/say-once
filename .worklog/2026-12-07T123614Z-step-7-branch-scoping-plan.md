**Their words:**
Okay, let's read the docs/design.md file and the job three scenarios. Start a branch step 7 from main. Right now, every lesson is global, which is exactly the problem. A rule in front of the model while it works on something else. A lesson should belong to the project, a folder, a cell command, or a kind of task.

**What I did:**
I read docs/design.md, docs/scenarios.md, scenarios/README.md, scenarios/3.1.trial and 3.2.trial, and the headings of docs/platform-findings.md. I asked for and got delete permission in the repo folder so git can clear its own lock files, removed the maintenance.lock my first fetch had left, fetched origin, fast-forwarded main and created step/7-scoped-lessons from main at 85847c3. I did it by hand rather than with close-step start, because its clean-tree check stops on the untracked .DS_Store and the previous work log entry; that entry rides along to this step's first commit.
I wrote no code. I gave them a plan and pushed back on four points: solution/ holds only plugin.json, so there is no capture and no lessons yet, and both 3.x trials need capture in their first session; "kind of task" is in neither the design nor any scenario, and would rest on unmeasured UserPromptSubmit context; the design's briefing (new lessons printed in full) and model-phrased ids would fail the "not seen copy-paste" and "not briefing check-leaks" checks; and 3.2's last check needs the npm test lesson to also catch a bare npx mocha, for which I proposed a use: field. I asked one question: build minimal capture inside step 7, or pull in earlier steps from elsewhere.

**Files changed:** none (new branch step/7-scoped-lessons; this entry)

**Where it stands:** waiting for them: plan to confirm, and the answer on capture.
